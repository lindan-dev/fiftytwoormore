-- Planned moments (BACKLOG.md Ticket 18), behind the feature flag 'planned_moments'.
--
-- A partner picks a DAY for a moment together. The partner can only confirm it. Each person
-- controls their own plans (change day, remove, "it happened"). Only the calendar week
-- (Monday to Sunday); from Saturday the whole of next week opens. No free text, no place,
-- no time of day: nothing but "who planned which day".
--
-- Design notes (same approach as 0006_three_things.sql):
--  * All writes go through the functions below. There are deliberately no INSERT/UPDATE
--    policies on planned_moments.
--  * The flag is enforced here in the database, not only in the app. Removing your own plan
--    is always allowed, even with the flag off (it is your data).
--  * Rows are removed automatically when the couple is disconnected or an account is deleted
--    (ON DELETE CASCADE), and moments_state() clears plans older than last week, so no cron
--    job is needed.
--  * "Today" and "this week" are the couple's: the timezone of user1, like couple_week_start().
--
-- Requires 0006 (feature_flags, feature_enabled, feature_enabled_for, my_couple_id,
-- couple_week_start).

-- ---------------------------------------------------------------------------
-- 1. Flag
-- ---------------------------------------------------------------------------

INSERT INTO public.feature_flags (key, mode) VALUES ('planned_moments', 'off')
ON CONFLICT (key) DO NOTHING;

-- ---------------------------------------------------------------------------
-- 2. Table
-- ---------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.planned_moments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  couple_id uuid NOT NULL REFERENCES public.couples(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  planned_date date NOT NULL,
  confirmed_at timestamptz,
  completed_at timestamptz,
  -- Set once by notify-partner-planned, so one plan (or one new day) sends one push.
  partner_notified_at timestamptz,
  -- Same, for the "your partner confirmed" push to the person who planned.
  owner_notified_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, planned_date)
);

CREATE INDEX IF NOT EXISTS planned_moments_couple_idx ON public.planned_moments (couple_id, planned_date);

-- Added on apply: this database gives new tables no Data API access by default. Only what
-- the policies below allow (read, delete own); the edge function uses the service role.
GRANT SELECT, DELETE ON public.planned_moments TO authenticated;
GRANT ALL ON public.planned_moments TO service_role;

ALTER TABLE public.planned_moments ENABLE ROW LEVEL SECURITY;

-- The couple reads its own plans while the feature is on. You can always read (and so
-- delete) your own, even with the flag off: PostgreSQL applies SELECT policies to
-- DELETE ... WHERE as well.
DROP POLICY IF EXISTS "Read own plans, and the couple's plans while the feature is on" ON public.planned_moments;
CREATE POLICY "Read own plans, and the couple's plans while the feature is on"
ON public.planned_moments
FOR SELECT
TO authenticated
USING (
  user_id = auth.uid()
  OR (public.feature_enabled('planned_moments') AND couple_id = public.my_couple_id())
);

DROP POLICY IF EXISTS "Delete own plans" ON public.planned_moments;
CREATE POLICY "Delete own plans"
ON public.planned_moments
FOR DELETE
TO authenticated
USING (user_id = auth.uid());

-- No INSERT/UPDATE policies on purpose: writes go through the functions below.

-- ---------------------------------------------------------------------------
-- 3. Date helpers (not callable from the app)
-- ---------------------------------------------------------------------------

-- Today's date in the couple's timezone (timezone of user1; Europe/Stockholm if unknown).
CREATE OR REPLACE FUNCTION public.couple_today(p_couple_id uuid)
RETURNS date
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  tz text;
  result date;
BEGIN
  SELECT p.timezone INTO tz
  FROM public.couples c
  JOIN public.profiles p ON p.user_id = c.user1_id
  WHERE c.id = p_couple_id;

  BEGIN
    result := (now() AT TIME ZONE COALESCE(tz, 'Europe/Stockholm'))::date;
  EXCEPTION WHEN OTHERS THEN
    result := (now() AT TIME ZONE 'Europe/Stockholm')::date;
  END;
  RETURN result;
END;
$$;

-- The last day that can be planned, given today: this Sunday, or from Saturday next Sunday.
CREATE OR REPLACE FUNCTION public.moment_last_day(p_today date)
RETURNS date
LANGUAGE sql
IMMUTABLE
SET search_path = public
AS $$
  SELECT date_trunc('week', p_today::timestamp)::date
         + CASE WHEN extract(isodow FROM p_today) >= 6 THEN 13 ELSE 6 END;
$$;

REVOKE EXECUTE ON FUNCTION public.couple_today(uuid) FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.moment_last_day(date) FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 4. Shared checks for plan_moment() and move_moment()
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.check_moment_date(
  p_couple_id uuid,
  p_user_id uuid,
  p_date date,
  p_ignore_id uuid
)
RETURNS void
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  today date := public.couple_today(p_couple_id);
BEGIN
  IF p_date IS NULL THEN
    RAISE EXCEPTION 'invalid_date' USING ERRCODE = '22023';
  END IF;
  IF p_date < today OR p_date > public.moment_last_day(today) THEN
    RAISE EXCEPTION 'date_not_allowed' USING ERRCODE = '22023';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.planned_moments m
    WHERE m.user_id = p_user_id AND m.planned_date = p_date
      AND (p_ignore_id IS NULL OR m.id <> p_ignore_id)
  ) THEN
    RAISE EXCEPTION 'already_planned' USING ERRCODE = '22023';
  END IF;
  -- At most three per person and calendar week, so it never becomes a to-do list.
  IF (
    SELECT count(*) FROM public.planned_moments m
    WHERE m.user_id = p_user_id
      AND date_trunc('week', m.planned_date::timestamp) = date_trunc('week', p_date::timestamp)
      AND (p_ignore_id IS NULL OR m.id <> p_ignore_id)
  ) >= 3 THEN
    RAISE EXCEPTION 'limit_reached' USING ERRCODE = '22023';
  END IF;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.check_moment_date(uuid, uuid, date, uuid) FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 5. RPCs
-- ---------------------------------------------------------------------------

-- Plans a moment on a day. One tap in the app.
CREATE OR REPLACE FUNCTION public.plan_moment(p_date date)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  uid uuid := auth.uid();
  cid uuid;
  new_id uuid;
BEGIN
  IF uid IS NULL OR NOT public.feature_enabled('planned_moments') THEN
    RAISE EXCEPTION 'feature_disabled' USING ERRCODE = '42501';
  END IF;

  SELECT c.id INTO cid FROM public.couples c WHERE c.user1_id = uid OR c.user2_id = uid LIMIT 1;
  IF cid IS NULL THEN
    RAISE EXCEPTION 'no_couple' USING ERRCODE = '42501';
  END IF;

  -- One person's plans are changed one at a time, so two taps at once cannot both pass
  -- the limit of three per week.
  PERFORM pg_advisory_xact_lock(hashtext('planned_moments:' || uid::text));

  PERFORM public.check_moment_date(cid, uid, p_date, NULL);

  INSERT INTO public.planned_moments (couple_id, user_id, planned_date)
  VALUES (cid, uid, p_date)
  RETURNING id INTO new_id;

  RETURN jsonb_build_object('ok', true, 'id', new_id);
END;
$$;

-- Moves my own plan to another day. Resets the confirmation (it was for the old day) and
-- lets the partner be told about the new day. A plan that already happened cannot move.
CREATE OR REPLACE FUNCTION public.move_moment(p_id uuid, p_date date)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  uid uuid := auth.uid();
  m public.planned_moments%ROWTYPE;
BEGIN
  IF uid IS NULL OR NOT public.feature_enabled('planned_moments') THEN
    RAISE EXCEPTION 'feature_disabled' USING ERRCODE = '42501';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtext('planned_moments:' || uid::text));

  SELECT * INTO m FROM public.planned_moments WHERE id = p_id AND user_id = uid FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'moment_not_found' USING ERRCODE = '42501';
  END IF;
  IF m.completed_at IS NOT NULL THEN
    RAISE EXCEPTION 'already_completed' USING ERRCODE = '42501';
  END IF;
  IF m.planned_date = p_date THEN
    RETURN jsonb_build_object('ok', true, 'changed', false);
  END IF;

  PERFORM public.check_moment_date(m.couple_id, uid, p_date, m.id);

  UPDATE public.planned_moments
     SET planned_date = p_date,
         confirmed_at = NULL,
         partner_notified_at = NULL,
         owner_notified_at = NULL
   WHERE id = m.id;

  RETURN jsonb_build_object('ok', true, 'changed', true);
END;
$$;

-- Removes my own plan. Allowed with the flag off too (it is my data).
CREATE OR REPLACE FUNCTION public.remove_moment(p_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  uid uuid := auth.uid();
  n integer;
BEGIN
  IF uid IS NULL THEN
    RAISE EXCEPTION 'not_signed_in' USING ERRCODE = '42501';
  END IF;
  DELETE FROM public.planned_moments WHERE id = p_id AND user_id = uid;
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n = 0 THEN
    RAISE EXCEPTION 'moment_not_found' USING ERRCODE = '42501';
  END IF;
  RETURN jsonb_build_object('ok', true);
END;
$$;

-- The partner confirms ("Sounds good"). Nothing more: no counter-proposal, no "no".
-- Confirming twice changes nothing. A plan whose day has passed cannot be confirmed.
CREATE OR REPLACE FUNCTION public.confirm_moment(p_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  uid uuid := auth.uid();
  cid uuid;
  m public.planned_moments%ROWTYPE;
BEGIN
  IF uid IS NULL OR NOT public.feature_enabled('planned_moments') THEN
    RAISE EXCEPTION 'feature_disabled' USING ERRCODE = '42501';
  END IF;

  SELECT c.id INTO cid FROM public.couples c WHERE c.user1_id = uid OR c.user2_id = uid LIMIT 1;
  IF cid IS NULL THEN
    RAISE EXCEPTION 'no_couple' USING ERRCODE = '42501';
  END IF;

  -- Only a plan made by my partner, in my couple. Never my own.
  SELECT * INTO m FROM public.planned_moments
   WHERE id = p_id AND couple_id = cid AND user_id <> uid
   FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'moment_not_found' USING ERRCODE = '42501';
  END IF;
  IF m.completed_at IS NOT NULL THEN
    RAISE EXCEPTION 'already_completed' USING ERRCODE = '42501';
  END IF;
  IF m.planned_date < public.couple_today(cid) THEN
    RAISE EXCEPTION 'moment_passed' USING ERRCODE = '42501';
  END IF;
  IF m.confirmed_at IS NOT NULL THEN
    RETURN jsonb_build_object('ok', true, 'changed', false);
  END IF;

  UPDATE public.planned_moments SET confirmed_at = now() WHERE id = m.id;
  RETURN jsonb_build_object('ok', true, 'changed', true);
END;
$$;

-- "It happened": marks my own plan as done. The app calls this after the moment has been
-- logged as an ordinary activity, so the plan is shown as done for the rest of the week.
CREATE OR REPLACE FUNCTION public.complete_moment(p_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  uid uuid := auth.uid();
  n integer;
BEGIN
  IF uid IS NULL OR NOT public.feature_enabled('planned_moments') THEN
    RAISE EXCEPTION 'feature_disabled' USING ERRCODE = '42501';
  END IF;

  UPDATE public.planned_moments
     SET completed_at = COALESCE(completed_at, now())
   WHERE id = p_id AND user_id = uid;
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n = 0 THEN
    RAISE EXCEPTION 'moment_not_found' USING ERRCODE = '42501';
  END IF;
  RETURN jsonb_build_object('ok', true);
END;
$$;

-- Everything the home card needs, as one JSON document. Also clears plans older than last
-- week for this couple, so no cron job is needed.
--
-- Shown: this week's plans (and next week's from Saturday) that are still ahead, plus plans
-- that happened this week. A plan whose day passed without it happening is not shown, and
-- nothing says "missed".
CREATE OR REPLACE FUNCTION public.moments_state()
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  uid uuid := auth.uid();
  cid uuid;
  partner uuid;
  partner_name text;
  today date;
  wk date;
  last_day date;
  mine jsonb;
  theirs jsonb;
  used_this integer;
  used_next integer;
BEGIN
  IF uid IS NULL OR NOT public.feature_enabled('planned_moments') THEN
    RETURN jsonb_build_object('enabled', false);
  END IF;

  SELECT c.id, CASE WHEN c.user1_id = uid THEN c.user2_id ELSE c.user1_id END
    INTO cid, partner
  FROM public.couples c
  WHERE c.user1_id = uid OR c.user2_id = uid
  LIMIT 1;

  IF cid IS NULL THEN
    RETURN jsonb_build_object('enabled', true, 'has_couple', false);
  END IF;

  today := public.couple_today(cid);
  wk := date_trunc('week', today::timestamp)::date;
  last_day := public.moment_last_day(today);

  DELETE FROM public.planned_moments
   WHERE couple_id = cid AND planned_date < wk - 7;

  SELECT COALESCE(jsonb_agg(jsonb_build_object(
           'id', m.id,
           'date', m.planned_date,
           'confirmed', m.confirmed_at IS NOT NULL,
           'completed', m.completed_at IS NOT NULL
         ) ORDER BY m.planned_date), '[]'::jsonb)
    INTO mine
  FROM public.planned_moments m
  WHERE m.user_id = uid AND m.planned_date >= wk AND m.planned_date <= last_day
    AND (m.completed_at IS NOT NULL OR m.planned_date >= today);

  SELECT COALESCE(jsonb_agg(jsonb_build_object(
           'id', m.id,
           'date', m.planned_date,
           'confirmed', m.confirmed_at IS NOT NULL,
           'completed', m.completed_at IS NOT NULL
         ) ORDER BY m.planned_date), '[]'::jsonb)
    INTO theirs
  FROM public.planned_moments m
  WHERE m.user_id = partner AND m.couple_id = cid AND m.planned_date >= wk AND m.planned_date <= last_day
    AND (m.completed_at IS NOT NULL OR m.planned_date >= today);

  SELECT count(*) INTO used_this FROM public.planned_moments m
   WHERE m.user_id = uid AND date_trunc('week', m.planned_date::timestamp)::date = wk;
  SELECT count(*) INTO used_next FROM public.planned_moments m
   WHERE m.user_id = uid AND date_trunc('week', m.planned_date::timestamp)::date = wk + 7;

  SELECT p.name INTO partner_name FROM public.profiles p WHERE p.user_id = partner;

  RETURN jsonb_build_object(
    'enabled', true,
    'has_couple', true,
    'today', today,
    'week_start', wk,
    'last_day', last_day,
    'next_week_open', last_day > wk + 6,
    'max_per_week', 3,
    'remaining_this_week', GREATEST(0, 3 - used_this),
    'remaining_next_week', GREATEST(0, 3 - used_next),
    'mine', mine,
    'partner', theirs,
    'partner_name', partner_name
  );
END;
$$;

REVOKE EXECUTE ON FUNCTION public.plan_moment(date) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.move_moment(uuid, date) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.remove_moment(uuid) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.confirm_moment(uuid) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.complete_moment(uuid) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.moments_state() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.plan_moment(date) TO authenticated;
GRANT EXECUTE ON FUNCTION public.move_moment(uuid, date) TO authenticated;
GRANT EXECUTE ON FUNCTION public.remove_moment(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.confirm_moment(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.complete_moment(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.moments_state() TO authenticated;