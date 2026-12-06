-- Planned moments: any day up to eight weeks ahead (for the calendar in app version 1.1).
--
-- Before: only the current calendar week, and next week from Saturday.
-- Now: today up to and including today + 56 days.
--
-- check_moment_date() is unchanged on purpose. It already counts the limit of three per
-- person on the calendar week (Monday to Sunday) of the date being planned, refuses a second
-- plan on the same day, and refuses dates before today. It reads the new last day from
-- moment_last_day(), so the wider window applies to plan_moment() and move_moment() alike.
-- Privileges, the feature flag check and the notifications are untouched.

-- The last day that can be planned, given today: eight weeks ahead.
CREATE OR REPLACE FUNCTION public.moment_last_day(p_today date)
RETURNS date
LANGUAGE sql
IMMUTABLE
SET search_path = public
AS $$
  SELECT p_today + 56;
$$;

-- Same fields as before, so app version 1.0.4 keeps working. 'mine' and 'partner' already
-- run from this week's Monday to last_day and now follow the new last_day. New field:
-- remaining_by_week, one entry per Monday from week_start to last_day.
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