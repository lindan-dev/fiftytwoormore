-- Weekly numbers for the admin site (and for the Monday/Friday analysis).
-- Aggregates only: counts per calendar week (Mon-Sun, Europe/Stockholm). No emails, names,
-- activity content or per-user rows leave the database. Team accounts (superuser), test users
-- and the App Review demo accounts are left out, the same way the funnel view does it.
-- Superusers only, like every other admin_* function.
--
-- Definitions (so the numbers mean the same thing every week):
--   new_users       accounts created in the week
--   new_couples     couples formed in the week (both partners are real accounts)
--   couples_total   all couples formed up to the end of the week
--   active_couples  couples where either partner logged at least one moment in the week
--   moments         moments logged in the week by real accounts
--   totals.couples_28d_plus          couples formed at least 28 days ago
--   totals.couples_28d_plus_logging  of those, couples that logged a moment in the last 14 days
--   (the retention number: share of couples still logging a month or more after connecting)
-- The newest week in the list is the current, unfinished week (partial = true).
CREATE OR REPLACE FUNCTION public.admin_weekly_metrics(p_now timestamptz DEFAULT now(), p_weeks int DEFAULT 8)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  tz constant text := 'Europe/Stockholm';
  v_week0 timestamptz;
  v_weeks int := LEAST(GREATEST(COALESCE(p_weeks, 8), 1), 26);
  v_result jsonb;
BEGIN
  IF NOT public.admin_is_superuser() THEN
    RAISE EXCEPTION 'not authorized' USING ERRCODE = '42501';
  END IF;

  -- Start of the current calendar week, in Swedish time.
  v_week0 := date_trunc('week', p_now AT TIME ZONE tz) AT TIME ZONE tz;

  WITH real_users AS (
    SELECT u.id, u.created_at
    FROM auth.users u
    WHERE NOT EXISTS (
            SELECT 1 FROM public.user_roles r
            WHERE r.user_id = u.id AND r.role IN ('superuser', 'test_user')
          )
      AND COALESCE(u.email, '') NOT IN ('demo1@fiftytwoormore.com', 'demo2@fiftytwoormore.com')
  ),
  real_couples AS (
    SELECT c.id, c.user1_id, c.user2_id, c.created_at
    FROM public.couples c
    WHERE c.user1_id IN (SELECT id FROM real_users) AND c.user2_id IN (SELECT id FROM real_users)
  ),
  real_acts AS (
    SELECT a.user_id, a.created_at
    FROM public.activities a
    WHERE a.user_id IN (SELECT id FROM real_users)
  ),
  couple_acts AS (
    SELECT c.id AS couple_id, a.created_at
    FROM real_couples c
    JOIN real_acts a ON a.user_id IN (c.user1_id, c.user2_id)
  ),
  weeks AS (
    SELECT
      g AS idx,
      (v_week0 AT TIME ZONE tz - make_interval(weeks => g)) AT TIME ZONE tz AS ws,
      (v_week0 AT TIME ZONE tz - make_interval(weeks => g - 1)) AT TIME ZONE tz AS we
    FROM generate_series(0, v_weeks - 1) AS g
  ),
  series AS (
    SELECT
      w.idx,
      w.ws,
      (SELECT count(*) FROM real_users u WHERE u.created_at >= w.ws AND u.created_at < w.we) AS new_users,
      (SELECT count(*) FROM real_couples c WHERE c.created_at >= w.ws AND c.created_at < w.we) AS new_couples,
      (SELECT count(*) FROM real_couples c WHERE c.created_at < w.we) AS couples_total,
      (SELECT count(DISTINCT ca.couple_id) FROM couple_acts ca WHERE ca.created_at >= w.ws AND ca.created_at < w.we) AS active_couples,
      (SELECT count(*) FROM real_acts a WHERE a.created_at >= w.ws AND a.created_at < w.we) AS moments
    FROM weeks w
  )
  SELECT jsonb_build_object(
    'generated_at', p_now,
    'timezone', tz,
    'totals', jsonb_build_object(
      'users', (SELECT count(*) FROM real_users),
      'couples', (SELECT count(*) FROM real_couples),
      'couples_28d_plus', (SELECT count(*) FROM real_couples c WHERE c.created_at <= p_now - interval '28 days'),
      'couples_28d_plus_logging', (
        SELECT count(*) FROM real_couples c
        WHERE c.created_at <= p_now - interval '28 days'
          AND EXISTS (
            SELECT 1 FROM couple_acts ca
            WHERE ca.couple_id = c.id AND ca.created_at > p_now - interval '14 days' AND ca.created_at <= p_now
          )
      )
    ),
    'weeks', (
      SELECT jsonb_agg(
        jsonb_build_object(
          'week_start', to_char(s.ws AT TIME ZONE tz, 'YYYY-MM-DD'),
          'partial', (s.idx = 0),
          'new_users', s.new_users,
          'new_couples', s.new_couples,
          'couples_total', s.couples_total,
          'active_couples', s.active_couples,
          'moments', s.moments
        ) ORDER BY s.ws
      ) FROM series s
    )
  ) INTO v_result;

  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_weekly_metrics(timestamptz, int) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_weekly_metrics(timestamptz, int) TO authenticated;