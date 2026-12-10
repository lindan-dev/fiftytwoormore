-- Planned moments: a plan is deleted when it is done or its day has passed, instead of kept.
--
-- 1. complete_moment() deletes the row (note included) instead of setting completed_at.
--    Same permission checks, same error names, same return value.
-- 2. delete_past_moments() removes every plan whose day is before its couple's local today
--    (couple_today(), the same "today" moments_state() uses). An hourly cron job runs it.
--    It is plain SQL inside the database, so there is no web call and no secret to protect.
-- 3. One-time cleanup of rows that are already completed or already past.
--
-- The weekly limit is untouched: moment_open_count() already requires planned_date >= the
-- couple's local today, so a past row that has not been cleaned up yet never uses a slot.
-- Notification functions, other functions, triggers and other cron jobs are unchanged.

CREATE OR REPLACE FUNCTION public.complete_moment(p_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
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

  -- Done means gone: the plan and its note are removed, not kept as completed.
  DELETE FROM public.planned_moments
   WHERE id = p_id AND user_id = uid;
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n = 0 THEN
    RAISE EXCEPTION 'moment_not_found' USING ERRCODE = '42501';
  END IF;
  RETURN jsonb_build_object('ok', true);
END;
$$;

-- Removes plans whose day has passed, per couple and in that couple's own timezone.
-- Returns only how many rows went; nothing about them is logged.
CREATE OR REPLACE FUNCTION public.delete_past_moments()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  n integer;
BEGIN
  DELETE FROM public.planned_moments m
   WHERE m.planned_date < public.couple_today(m.couple_id);
  GET DIAGNOSTICS n = ROW_COUNT;
  RETURN n;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.delete_past_moments() FROM PUBLIC, anon, authenticated;

-- One-time cleanup: everything already completed or already past.
DELETE FROM public.planned_moments m
 WHERE m.completed_at IS NOT NULL
    OR m.planned_date < public.couple_today(m.couple_id);

-- Every hour, at 34 minutes past. Skipped where the scheduler is not installed (test databases).
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_namespace WHERE nspname = 'cron') THEN
    PERFORM cron.schedule(
      'delete-past-planned-moments',
      '34 * * * *',
      'SELECT public.delete_past_moments();'
    );
  END IF;
END;
$$;