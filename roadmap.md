# Notification delivery

- [x] Read current code and diagnose today's fallback using read-only evidence.
- [x] Audit other push callers, manual controls, and email-only jobs against the same delivery rule.
- [x] Implement independent delivery, Expo ticket handling, and safe single-person email targeting.
- [x] Preserve legacy couple deduplication and add per-person outcomes.
- [x] Deploy and verify forced dry runs with no sends or log writes.
- [x] Deliver findings and dry-run instructions.

# Planned-moment notes

- [x] Add optional notes and expose them to both partners without changing other rules.
- [x] Run SQL regression tests, verify the live schema, and clean up test rows.
# Planned-moment weekly limit

- [x] Count only open plans in the weekly limit and the calendar allowance.
- [x] Run SQL tests in a temporary database; no live rows touched.

# Planned-moment deletion

- [x] Delete plans when done or past (hourly cleanup), with a one-time cleanup of old rows.
- [x] Run SQL tests in a temporary database; no live test rows.
