-- Planned moments: the weekly limit of three counts only plans that are still open.
--
-- Before, every row of the person in the calendar week counted, including completed plans
-- and uncompleted plans whose day had passed. Those are hidden or done, but still used up
-- slots, so someone with nothing left to do could get limit_reached.
--
-- Now a row counts only when completed_at IS NULL AND planned_date >= the couple's local
-- today. Unchanged: Monday to Sunday weeks, own plans only, p_ignore_id, max 3, error names.
-- No data is changed.

-- One count shared by the check and by moments_state(), so the calendar's remaining slots
-- can never drift from what plan_moment() and move_moment() accept.
CREATE OR REPLACE FUNCTION public.moment_open_count(
  p_user_id uuid,
  p_week_start date,
  p_today date,
  p_ignore_id uuid
)
RETURNS integer
LANGUAGE sql
STABLE
SET search_path = public
AS $$
  SELECT count(*)::integer FROM public.planned_moments m
  WHERE m.user_id = p_user_id
    AND date_trunc('week', m.planned_date::timestamp)::date = p_week_start
    AND m.completed_at IS NULL
    AND m.planned_date >= p_today
    AND (p_ignore_id IS NULL OR m.id <> p_ignore_id)
$$;

REVOKE EXECUTE ON FUNCTION public.moment_open_count(uuid, date, date, uuid) FROM PUBLIC, anon, authenticated;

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
  -- At most three open plans per person and calendar week, so it never becomes a to-do list.
  IF public.moment_open_count(
       p_user_id, date_trunc('week', p_date::timestamp)::date, today, p_ignore_id
     ) >= 3 THEN
    RAISE EXCEPTION 'limit_reached' USING ERRCODE = '22023';
  END IF;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.check_moment_date(uuid, uuid, date, uuid) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.moments_state()
RETURNS jsonb
LANGUAGE plpgsql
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
  by_week jsonb;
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
           'completed', m.completed_at IS NOT NULL,
           'note', m.note
         ) ORDER BY m.planned_date), '[]'::jsonb)
    INTO mine
  FROM public.planned_moments m
  WHERE m.user_id = uid AND m.planned_date >= wk AND m.planned_date <= last_day
    AND (m.completed_at IS NOT NULL OR m.planned_date >= today);

  SELECT COALESCE(jsonb_agg(jsonb_build_object(
           'id', m.id,
           'date', m.planned_date,
           'confirmed', m.confirmed_at IS NOT NULL,
           'completed', m.completed_at IS NOT NULL,
           'note', m.note
         ) ORDER BY m.planned_date), '[]'::jsonb)
    INTO theirs
  FROM public.planned_moments m
  WHERE m.user_id = partner AND m.couple_id = cid AND m.planned_date >= wk AND m.planned_date <= last_day
    AND (m.completed_at IS NOT NULL OR m.planned_date >= today);

  used_this := public.moment_open_count(uid, wk, today, NULL);
  used_next := public.moment_open_count(uid, wk + 7, today, NULL);

  -- How many I have left in each calendar week of the window, keyed by that week's Monday.
  -- Counted by the same function as the limit in check_moment_date().
  SELECT jsonb_object_agg(
           to_char(g.monday, 'YYYY-MM-DD'),
           GREATEST(0, 3 - public.moment_open_count(uid, g.monday::date, today, NULL))
         )
    INTO by_week
  FROM generate_series(wk::timestamp, last_day::timestamp, interval '7 days') AS g(monday);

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
    'remaining_by_week', by_week,
    'mine', mine,
    'partner', theirs,
    'partner_name', partner_name
  );
END;
$$;