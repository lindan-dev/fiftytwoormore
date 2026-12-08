ALTER TABLE public.planned_moments ADD COLUMN note text;
ALTER TABLE public.planned_moments ADD CONSTRAINT planned_moments_note_length CHECK (char_length(note) <= 140);

DROP FUNCTION public.plan_moment(date);
CREATE OR REPLACE FUNCTION public.plan_moment(p_date date, p_note text DEFAULT NULL)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  uid uuid := auth.uid();
  cid uuid;
  new_id uuid;
  cleaned_note text;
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

  cleaned_note := NULLIF(regexp_replace(p_note, '^[[:space:]]+|[[:space:]]+$', '', 'g'), '');
  IF char_length(cleaned_note) > 140 THEN
    RAISE EXCEPTION 'note_too_long' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.planned_moments (couple_id, user_id, planned_date, note)
  VALUES (cid, uid, p_date, cleaned_note)
  RETURNING id INTO new_id;

  RETURN jsonb_build_object('ok', true, 'id', new_id);
END;
$$;
REVOKE EXECUTE ON FUNCTION public.plan_moment(date, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.plan_moment(date, text) TO authenticated, service_role;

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

  SELECT count(*) INTO used_this FROM public.planned_moments m
   WHERE m.user_id = uid AND date_trunc('week', m.planned_date::timestamp)::date = wk;
  SELECT count(*) INTO used_next FROM public.planned_moments m
   WHERE m.user_id = uid AND date_trunc('week', m.planned_date::timestamp)::date = wk + 7;

  -- How many I have left in each calendar week of the window, keyed by that week's Monday.
  -- Counted exactly like the limit in check_moment_date().
  SELECT jsonb_object_agg(
           to_char(g.monday, 'YYYY-MM-DD'),
           GREATEST(0, 3 - (
             SELECT count(*) FROM public.planned_moments m
              WHERE m.user_id = uid
                AND date_trunc('week', m.planned_date::timestamp)::date = g.monday::date
           ))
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