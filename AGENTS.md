# Architecture rules

- Keep push ticket processing and channel decisions in shared, independently testable modules so all sending paths agree on success and token cleanup.
- Use one shared orchestrator for digest and nudge delivery; vary only scheduling, copy, and activity gating to prevent channel-rule drift.
- Mark notification logs with couple/person scope so legacy couple-wide deliveries still suppress both partners after per-person delivery is introduced.- Test database rule functions with pytest in `supabase/tests/` against a throwaway local PostgreSQL loaded from the migration files, because the query tools cannot execute database functions on the live database.
- Year in Review sends go through the `yearly_review_sent` ledger (skip people with a row, write the row right after the send, fail closed if it is unreadable) so reruns never mail twice.
- Keep email eligibility rules (e.g. re-engagement inactivity) in pure modules beside the function with injected `now`, because scheduled send functions cannot be imported in tests without side effects.
- Keep planned-moment notes only on their plan rows and in the couple state response; excluding them from notification and telemetry paths preserves their privacy and existing row lifecycle.
- Count planned-moment weekly usage only through `moment_open_count()`, in both validation and `moments_state()`, so the calendar allowance cannot drift from what saving accepts.
- Remove past planned moments only through `delete_past_moments()` (hourly cron) and done ones in `complete_moment()`; one deletion path per cause keeps the note's lifecycle auditable.
