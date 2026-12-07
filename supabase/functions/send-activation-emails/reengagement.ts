// Re-engagement rule for couples that have logged moments, kept pure so it can be tested.
// Inactivity counts from the later of the last logged moment and the day the couple connected,
// so a couple that just connected is never treated as "inactive for weeks".

export const REENGAGEMENT_DAYS = 21;

const DAY_MS = 1000 * 60 * 60 * 24;

export function getInactiveSince(lastActivityDate: string | null, coupledAt: string): Date {
  // A missing last-activity date counts as 0, so the couple's connection date decides.
  const last = lastActivityDate ? new Date(lastActivityDate).getTime() : 0;
  return new Date(Math.max(last, new Date(coupledAt).getTime()));
}

export function isDueForReengagement(
  lastActivityDate: string | null,
  coupledAt: string,
  now: number = Date.now(),
): boolean {
  const inactiveSince = getInactiveSince(lastActivityDate, coupledAt);
  return Math.floor((now - inactiveSince.getTime()) / DAY_MS) >= REENGAGEMENT_DAYS;
}
