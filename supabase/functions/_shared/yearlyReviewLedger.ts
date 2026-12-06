// Who in a couple still gets the Year in Review email for a given year.
// Kept free of imports so the rule can be tested on its own.

export interface CoupleMember {
  userId: string;
  email: string | null;
}

// A person is skipped when they already have a row for the year, so a rerun
// or a retry never mails the same person twice.
export function pendingRecipients(members: CoupleMember[], alreadySent: Iterable<string>): { userId: string; email: string }[] {
  const sent = new Set(alreadySent);
  const seen = new Set<string>();
  const out: { userId: string; email: string }[] = [];
  for (const m of members) {
    if (!m.email || sent.has(m.userId) || seen.has(m.userId)) continue;
    seen.add(m.userId);
    out.push({ userId: m.userId, email: m.email });
  }
  return out;
}

// dry_run can arrive as a query parameter or in the JSON body.
export function isDryRun(url: string, body: Record<string, unknown>): boolean {
  const q = new URL(url).searchParams.get("dry_run");
  return q === "true" || q === "1" || body.dry_run === true || body.dry_run === "true";
}
