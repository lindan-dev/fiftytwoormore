import { assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts";
import { isDueForReengagement } from "./reengagement.ts";

const NOW = Date.parse("2026-12-07T09:00:00Z");
const MIN = 60 * 1000;
const DAY = 24 * 60 * MIN;
const ago = (ms: number) => new Date(NOW - ms).toISOString();

Deno.test("connected 1 minute ago, last moment 40 days ago: no email", () => {
  assertEquals(isDueForReengagement(ago(40 * DAY), ago(1 * MIN), NOW), false);
});

Deno.test("connected 25 days ago, last moment 40 days ago: email", () => {
  assertEquals(isDueForReengagement(ago(40 * DAY), ago(25 * DAY), NOW), true);
});

Deno.test("connected 40 days ago, last moment 10 days ago: no email", () => {
  assertEquals(isDueForReengagement(ago(10 * DAY), ago(40 * DAY), NOW), false);
});

Deno.test("connected 40 days ago, last moment 30 days ago: email", () => {
  assertEquals(isDueForReengagement(ago(30 * DAY), ago(40 * DAY), NOW), true);
});

Deno.test("threshold is 21 days: 20 days no email, 21 days email", () => {
  assertEquals(isDueForReengagement(ago(20 * DAY), ago(40 * DAY), NOW), false);
  assertEquals(isDueForReengagement(ago(21 * DAY), ago(40 * DAY), NOW), true);
});
