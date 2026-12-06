import { describe, expect, test } from "bun:test";
import { isDryRun, pendingRecipients } from "./yearlyReviewLedger.ts";

const couple = [
  { userId: "a", email: "a@example.com" },
  { userId: "b", email: "b@example.com" },
];

describe("Year in Review is sent once per person and year", () => {
  test("a couple nobody has mailed yet gets one email to both", () => {
    expect(pendingRecipients(couple, []).map((r) => r.email)).toEqual(["a@example.com", "b@example.com"]);
  });
  test("a rerun after both got it mails nobody", () => {
    expect(pendingRecipients(couple, ["a", "b"])).toEqual([]);
  });
  test("only the partner without a row is mailed", () => {
    expect(pendingRecipients(couple, ["a"])).toEqual([{ userId: "b", email: "b@example.com" }]);
  });
  test("a partner without an email address is never a recipient", () => {
    expect(pendingRecipients([{ userId: "a", email: null }, couple[1]], [])).toEqual([{ userId: "b", email: "b@example.com" }]);
  });
  test("dry_run is read from the query string or the body, and is off by default", () => {
    expect(isDryRun("https://x/f?dry_run=true", {})).toBe(true);
    expect(isDryRun("https://x/f", { dry_run: true })).toBe(true);
    expect(isDryRun("https://x/f", {})).toBe(false);
    expect(isDryRun("https://x/f?dry_run=false", { dry_run: false })).toBe(false);
  });
});
