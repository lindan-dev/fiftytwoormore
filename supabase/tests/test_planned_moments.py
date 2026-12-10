"""Rules for planned moments, run against a throwaway local PostgreSQL.

Nothing here touches the real database: a temporary cluster is started, the planned
moments migrations are loaded on top of small stand-ins for the tables and functions they
depend on, and the cluster is removed afterwards.

Run: python3 -m pytest supabase/tests/test_planned_moments.py
(MOMENTS_SQL=/path/to.sql swaps the second migration for a draft.)
"""
import glob
import json
import os
import shutil
import subprocess
import tempfile
from datetime import date, timedelta

import pytest

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MIGRATIONS = os.path.join(ROOT, "drizzle", "migrations")
BASE_SQL = os.path.join(MIGRATIONS, "0009_planned_moments.sql")

A = "00000000-0000-0000-0000-00000000000a"
B = "00000000-0000-0000-0000-00000000000b"
LONER = "00000000-0000-0000-0000-00000000000c"

# Stand-ins for what the migrations expect to exist already.
STUBS = f"""
CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
CREATE SCHEMA auth;
CREATE TABLE auth.users (id uuid PRIMARY KEY);
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS
  $$ SELECT nullif(current_setting('test.uid', true), '')::uuid $$;
CREATE TABLE public.profiles (user_id uuid PRIMARY KEY, name text, timezone text);
CREATE TABLE public.couples (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), user1_id uuid, user2_id uuid);
CREATE TABLE public.feature_flags (key text PRIMARY KEY, mode text NOT NULL, updated_at timestamptz DEFAULT now());
CREATE FUNCTION public.feature_enabled(flag_key text) RETURNS boolean LANGUAGE sql STABLE AS
  $$ SELECT COALESCE((SELECT mode = 'on' FROM public.feature_flags WHERE key = flag_key), false) $$;
CREATE FUNCTION public.my_couple_id() RETURNS uuid LANGUAGE sql STABLE AS
  $$ SELECT id FROM public.couples WHERE auth.uid() IN (user1_id, user2_id) LIMIT 1 $$;
INSERT INTO auth.users VALUES ('{A}'), ('{B}'), ('{LONER}');
INSERT INTO public.profiles VALUES ('{A}', 'Alex', 'Europe/Stockholm'), ('{B}', 'Billie', 'Europe/Stockholm');
INSERT INTO public.couples (user1_id, user2_id) VALUES ('{A}', '{B}');
"""


def _as_unprivileged(cmd):
    # PostgreSQL refuses to run as root.
    if os.geteuid() == 0:
        return ["setpriv", "--reuid=1000", "--regid=1000", "--clear-groups"] + cmd
    return cmd


class Db:
    def __init__(self, sock, port):
        self.base = ["psql", "-h", sock, "-p", str(port), "-U", "postgres", "-d", "postgres",
                     "-X", "-q", "-At", "-v", "ON_ERROR_STOP=1"]
        self.env = {k: v for k, v in os.environ.items() if not k.startswith("PG")}

    def run(self, sql, uid=None):
        prefix = f"SELECT set_config('test.uid', '{uid or ''}', false);\n"
        r = subprocess.run(self.base, input=prefix + sql, capture_output=True, text=True, env=self.env)
        if r.returncode != 0:
            raise RuntimeError(r.stderr.strip())
        lines = [l for l in r.stdout.splitlines()[1:] if l != ""]
        return lines[-1] if lines else None

    def file(self, path):
        r = subprocess.run(self.base + ["-f", path], capture_output=True, text=True, env=self.env)
        assert r.returncode == 0, r.stderr


@pytest.fixture(scope="module")
def cluster():
    tmp = tempfile.mkdtemp(prefix="moments-pg-", dir="/tmp")
    os.chmod(tmp, 0o777)
    data = os.path.join(tmp, "data")
    port = 54329
    subprocess.run(_as_unprivileged(["initdb", "-D", data, "-U", "postgres", "-A", "trust"]),
                   check=True, capture_output=True)
    subprocess.run(_as_unprivileged(["pg_ctl", "-D", data, "-w", "-l", os.path.join(tmp, "log"),
                                     "-o", f"-p {port} -k {tmp} -c listen_addresses=''", "start"]),
                   check=True, capture_output=True)
    try:
        yield Db(tmp, port)
    finally:
        subprocess.run(_as_unprivileged(["pg_ctl", "-D", data, "-m", "immediate", "stop"]), capture_output=True)
        shutil.rmtree(tmp, ignore_errors=True)


@pytest.fixture(scope="module")
def schema(cluster):
    change = os.environ.get("MOMENTS_SQL") or glob.glob(
        os.path.join(MIGRATIONS, "*_planned_moments_eight_weeks.sql"))[0]
    cluster.run(STUBS)
    cluster.file(BASE_SQL)
    cluster.file(change)
    for notes in sorted(glob.glob(os.path.join(MIGRATIONS, '*_planned_moment_notes.sql'))):
        cluster.file(notes)
    open_limit = os.environ.get("OPEN_LIMIT_SQL")
    for f in ([open_limit] if open_limit else
              sorted(glob.glob(os.path.join(MIGRATIONS, '*_planned_moments_open_limit.sql')))):
        cluster.file(f)
    delete_done = os.environ.get("DELETE_DONE_SQL")
    for f in ([delete_done] if delete_done else
              sorted(glob.glob(os.path.join(MIGRATIONS, '*_planned_moments_delete_done.sql')))):
        cluster.file(f)
    return cluster


@pytest.fixture
def db(schema):
    schema.run("DELETE FROM public.planned_moments; "
               "UPDATE public.feature_flags SET mode = 'on' WHERE key = 'planned_moments';")
    return schema


@pytest.fixture
def today(db):
    return date.fromisoformat(db.run("SELECT (now() AT TIME ZONE 'Europe/Stockholm')::date"))


def monday(d):
    return d - timedelta(days=d.weekday())


def plan(db, uid, d):
    return json.loads(db.run(f"SELECT public.plan_moment('{d.isoformat()}')", uid))


def state(db, uid):
    return json.loads(db.run("SELECT public.moments_state()", uid))


def test_a_day_eight_weeks_ahead_is_allowed(db, today):
    assert plan(db, A, today + timedelta(days=56))["ok"] is True


def test_the_day_after_eight_weeks_is_refused(db, today):
    with pytest.raises(RuntimeError, match="date_not_allowed"):
        plan(db, A, today + timedelta(days=57))


def test_a_day_nine_weeks_ahead_is_refused(db, today):
    with pytest.raises(RuntimeError, match="date_not_allowed"):
        plan(db, A, today + timedelta(days=63))


def test_a_day_in_the_past_is_refused(db, today):
    with pytest.raises(RuntimeError, match="date_not_allowed"):
        plan(db, A, today - timedelta(days=1))


def test_today_is_allowed(db, today):
    assert plan(db, A, today)["ok"] is True


def test_the_same_day_cannot_be_planned_twice(db, today):
    plan(db, A, today + timedelta(days=20))
    with pytest.raises(RuntimeError, match="already_planned"):
        plan(db, A, today + timedelta(days=20))


def test_three_per_week_applies_to_every_week_in_the_window(db, today):
    # Weeks three, four and five from now: none of them is "this week" or "next week".
    for weeks in (3, 4, 5):
        start = monday(today) + timedelta(weeks=weeks)
        for offset in (0, 1, 2):
            plan(db, A, start + timedelta(days=offset))
        with pytest.raises(RuntimeError, match="limit_reached"):
            plan(db, A, start + timedelta(days=3))


def test_the_limit_is_per_person(db, today):
    start = monday(today) + timedelta(weeks=4)
    for offset in (0, 1, 2):
        plan(db, A, start + timedelta(days=offset))
    assert plan(db, B, start)["ok"] is True


def test_a_plan_can_be_moved_within_the_window_but_not_past_it(db, today):
    moment = plan(db, A, today + timedelta(days=1))["id"]
    moved = db.run(f"SELECT public.move_moment('{moment}', '{(today + timedelta(days=56)).isoformat()}')", A)
    assert json.loads(moved)["changed"] is True
    with pytest.raises(RuntimeError, match="date_not_allowed"):
        db.run(f"SELECT public.move_moment('{moment}', '{(today + timedelta(days=57)).isoformat()}')", A)


def test_state_keeps_the_old_fields_and_reports_the_new_last_day(db, today):
    s = state(db, A)
    for field in ("today", "week_start", "last_day", "next_week_open", "max_per_week",
                  "remaining_this_week", "remaining_next_week", "mine", "partner", "partner_name"):
        assert field in s, field
    assert s["enabled"] is True and s["has_couple"] is True
    assert s["today"] == today.isoformat()
    assert s["week_start"] == monday(today).isoformat()
    assert s["last_day"] == (today + timedelta(days=56)).isoformat()
    assert s["next_week_open"] is True
    assert s["max_per_week"] == 3
    assert s["partner_name"] == "Billie"


def test_state_lists_far_plans_for_both_partners(db, today):
    far = today + timedelta(days=56)
    plan(db, A, far)
    assert [m["date"] for m in state(db, A)["mine"]] == [far.isoformat()]
    assert [m["date"] for m in state(db, B)["partner"]] == [far.isoformat()]
    assert state(db, B)["mine"] == []


def test_remaining_by_week_has_one_entry_per_monday_in_the_window(db, today):
    start = monday(today)
    plan(db, A, start + timedelta(weeks=4))
    plan(db, A, start + timedelta(weeks=4, days=1))
    plan(db, A, start + timedelta(weeks=4, days=2))
    plan(db, A, start + timedelta(weeks=5))
    s = state(db, A)

    expected = []
    d = start
    while d <= today + timedelta(days=56):
        expected.append(d.isoformat())
        d += timedelta(weeks=1)
    by_week = s["remaining_by_week"]
    assert sorted(by_week) == expected
    assert len(expected) == 9

    assert by_week[(start + timedelta(weeks=4)).isoformat()] == 0
    assert by_week[(start + timedelta(weeks=5)).isoformat()] == 2
    assert by_week[(start + timedelta(weeks=6)).isoformat()] == 3
    # The two old fields say the same as the first two weeks.
    assert by_week[expected[0]] == s["remaining_this_week"]
    assert by_week[expected[1]] == s["remaining_next_week"]
    # My partner's weeks are their own.
    assert set(state(db, B)["remaining_by_week"].values()) == {3}


def test_flag_off_blocks_planning_and_hides_the_state(db, today):
    db.run("UPDATE public.feature_flags SET mode = 'off' WHERE key = 'planned_moments'")
    with pytest.raises(RuntimeError, match="feature_disabled"):
        plan(db, A, today + timedelta(days=3))
    assert state(db, A) == {"enabled": False}


def test_someone_without_a_partner_cannot_plan(db, today):
    with pytest.raises(RuntimeError, match="no_couple"):
        plan(db, LONER, today + timedelta(days=3))


def plan_note(db, uid, d, note_sql):
    return json.loads(db.run(
        f"SELECT public.plan_moment('{d.isoformat()}', {note_sql})", uid))


def test_note_is_trimmed_and_stored(db, today):
    result = plan_note(db, A, today, "E' \\tDinner together\\n '")
    assert set(result) == {"ok", "id"}
    assert result["ok"] is True
    assert db.run(f"SELECT note FROM public.planned_moments WHERE id = '{result['id']}'") == "Dinner together"
    assert state(db, A)["mine"][0]["note"] == "Dinner together"


def test_omitted_note_is_null(db, today):
    plan(db, A, today)
    assert state(db, A)["mine"][0]["note"] is None


@pytest.mark.parametrize("note_sql", ["NULL", "''", "E' \\t\\n\\r '"])
def test_empty_or_whitespace_note_is_null(db, today, note_sql):
    plan_note(db, A, today, note_sql)
    assert state(db, A)["mine"][0]["note"] is None


def test_141_character_note_is_rejected_without_a_row(db, today):
    with pytest.raises(RuntimeError, match="note_too_long"):
        plan_note(db, A, today, "repeat('a', 141)")
    assert db.run("SELECT count(*) FROM public.planned_moments") == "0"


def test_140_unicode_characters_are_allowed(db, today):
    plan_note(db, A, today, "repeat('é', 140)")
    assert state(db, A)["mine"][0]["note"] == "é" * 140


def test_partner_sees_note(db, today):
    moment = plan_note(db, A, today, "'Dinner together'")
    partner_item = state(db, B)["partner"][0]
    assert partner_item["id"] == moment["id"]
    assert partner_item["note"] == "Dinner together"
    assert set(partner_item) == {"id", "date", "confirmed", "completed", "note"}


def test_remove_deletes_note_with_row(db, today):
    moment = plan_note(db, A, today, "'Dinner together'")
    result = json.loads(db.run(f"SELECT public.remove_moment('{moment['id']}')", A))
    assert result["ok"] is True
    assert db.run(f"SELECT count(*) FROM public.planned_moments WHERE id = '{moment['id']}'") == "0"
    assert state(db, A)["mine"] == []
    assert state(db, B)["partner"] == []


def test_table_constraint_rejects_141_character_note(db, today):
    moment = plan(db, A, today)
    with pytest.raises(RuntimeError, match="planned_moments_note_length"):
        db.run(f"UPDATE public.planned_moments SET note = repeat('a', 141) WHERE id = '{moment['id']}'")


def test_only_defaulted_two_argument_plan_function_exists(db):
    assert db.run("SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'public' AND p.proname = 'plan_moment'") == "1"
    assert db.run("SELECT pronargdefaults FROM pg_proc WHERE oid = 'public.plan_moment(date,text)'::regprocedure") == "1"


# --- The weekly limit counts only open plans (not completed, not on a past day) ---

def insert_row(db, uid, d, completed=False):
    done = "now()" if completed else "NULL"
    db.run(f"INSERT INTO public.planned_moments (couple_id, user_id, planned_date, completed_at) "
           f"SELECT id, '{uid}', '{d.isoformat()}', {done} FROM public.couples")


def move(db, uid, moment, d):
    return json.loads(db.run(f"SELECT public.move_moment('{moment}', '{d.isoformat()}')", uid))


def open_in_week(items, start, today):
    days = {(start + timedelta(days=i)).isoformat() for i in range(7)}
    return [m for m in items if m["date"] in days and not m["completed"] and m["date"] >= today.isoformat()]


def test_past_and_completed_plans_this_week_do_not_use_slots(db, today):
    # One completed plan and two uncompleted plans on days that have passed, like
    # Monday (done), Tuesday and Wednesday (missed) seen from Thursday.
    start = monday(today)
    past = [start + timedelta(days=i) for i in range((today - start).days)][:3]
    if len(past) < 3:
        pytest.skip("needs three earlier days in this week")
    insert_row(db, A, past[0], completed=True)
    insert_row(db, A, past[1])
    insert_row(db, A, past[2])
    s = state(db, A)
    assert s["remaining_this_week"] == 3
    assert s["remaining_by_week"][start.isoformat()] == 3
    assert open_in_week(s["mine"], start, today) == []
    assert plan(db, A, today)["ok"] is True
    assert state(db, A)["remaining_this_week"] == 2


def test_completed_plans_do_not_count_in_any_week(db, today):
    start = monday(today) + timedelta(weeks=3)
    for offset in (0, 1, 2):
        insert_row(db, A, start + timedelta(days=offset), completed=True)
    assert state(db, A)["remaining_by_week"][start.isoformat()] == 3
    for offset in (3, 4, 5):
        plan(db, A, start + timedelta(days=offset))
    assert state(db, A)["remaining_by_week"][start.isoformat()] == 0
    with pytest.raises(RuntimeError, match="limit_reached"):
        plan(db, A, start + timedelta(days=6))


def test_a_completed_plan_today_frees_its_slot(db, today):
    moment = plan(db, A, today)["id"]
    before = state(db, A)["remaining_this_week"]
    db.run(f"SELECT public.complete_moment('{moment}')", A)
    assert state(db, A)["remaining_this_week"] == before + 1


def test_moving_within_a_full_week_works_but_moving_into_it_is_refused(db, today):
    start = monday(today) + timedelta(weeks=2)
    ids = [plan(db, A, start + timedelta(days=offset))["id"] for offset in (0, 1, 2)]
    assert move(db, A, ids[0], start + timedelta(days=5))["changed"] is True
    assert state(db, A)["remaining_by_week"][start.isoformat()] == 0
    outsider = plan(db, A, start + timedelta(days=7))["id"]
    with pytest.raises(RuntimeError, match="limit_reached"):
        move(db, A, outsider, start + timedelta(days=6))


def test_remaining_matches_the_open_plans_the_calendar_lists(db, today):
    this_week, next_week = monday(today), monday(today) + timedelta(weeks=1)
    for d in [this_week + timedelta(days=i) for i in range((today - this_week).days)]:
        insert_row(db, A, d, completed=(d == this_week))
    plan(db, A, today)
    plan(db, A, next_week)
    plan(db, A, next_week + timedelta(days=2))
    s = state(db, A)
    assert s["remaining_this_week"] == 3 - len(open_in_week(s["mine"], this_week, today)) == 2
    assert s["remaining_next_week"] == 3 - len(open_in_week(s["mine"], next_week, today)) == 1
    assert s["remaining_by_week"][this_week.isoformat()] == s["remaining_this_week"]
    assert s["remaining_by_week"][next_week.isoformat()] == s["remaining_next_week"]
    assert s["max_per_week"] == 3


# --- A plan is deleted when it is done or its day has passed ---

def rows(db):
    return int(db.run("SELECT count(*) FROM public.planned_moments"))


def test_completing_a_plan_deletes_the_row_and_its_note(db, today):
    moment = plan_note(db, A, today, "'Dinner together'")["id"]
    other = plan(db, A, today + timedelta(days=1))["id"]
    result = json.loads(db.run(f"SELECT public.complete_moment('{moment}')", A))
    assert result == {"ok": True}
    assert db.run(f"SELECT count(*) FROM public.planned_moments WHERE id = '{moment}'") == "0"
    assert [m["id"] for m in state(db, A)["mine"]] == [other]
    assert [m["id"] for m in state(db, B)["partner"]] == [other]


def test_completing_keeps_its_permission_and_error_checks(db, today):
    moment = plan(db, A, today)["id"]
    # Not my partner's plan, not a plan that does not exist, not with the feature off.
    with pytest.raises(RuntimeError, match="moment_not_found"):
        db.run(f"SELECT public.complete_moment('{moment}')", B)
    with pytest.raises(RuntimeError, match="moment_not_found"):
        db.run("SELECT public.complete_moment('00000000-0000-0000-0000-0000000000ff')", A)
    db.run("UPDATE public.feature_flags SET mode = 'off' WHERE key = 'planned_moments'")
    with pytest.raises(RuntimeError, match="feature_disabled"):
        db.run(f"SELECT public.complete_moment('{moment}')", A)
    assert rows(db) == 1


def test_the_day_can_be_planned_again_after_completing(db, today):
    moment = plan(db, A, today)["id"]
    db.run(f"SELECT public.complete_moment('{moment}')", A)
    assert plan(db, A, today)["ok"] is True


def test_the_hourly_cleanup_removes_past_plans_only(db, today):
    insert_row(db, A, today - timedelta(days=1))
    insert_row(db, B, today - timedelta(days=5))
    plan_note(db, A, today, "'Tonight'")
    plan(db, B, today + timedelta(days=3))
    assert db.run("SELECT public.delete_past_moments()") == "2"
    assert db.run("SELECT min(planned_date) FROM public.planned_moments") == today.isoformat()
    assert rows(db) == 2
    assert db.run("SELECT public.delete_past_moments()") == "0"


def test_the_cleanup_uses_each_couples_own_today(db, today):
    # In Kiritimati (UTC+14) "today" is at least as late as in Stockholm; in Niue (UTC-11) as early.
    for zone in ("Pacific/Kiritimati", "Pacific/Niue"):
        db.run("DELETE FROM public.planned_moments")
        db.run(f"UPDATE public.profiles SET timezone = '{zone}' WHERE user_id = '{A}'")
        try:
            local = date.fromisoformat(db.run(f"SELECT (now() AT TIME ZONE '{zone}')::date"))
            insert_row(db, A, local - timedelta(days=1))
            insert_row(db, A, local)
            assert db.run("SELECT public.delete_past_moments()") == "1"
            assert db.run("SELECT planned_date FROM public.planned_moments") == local.isoformat()
        finally:
            db.run(f"UPDATE public.profiles SET timezone = 'Europe/Stockholm' WHERE user_id = '{A}'")


def test_a_past_row_not_yet_cleaned_up_does_not_use_a_slot(db, today):
    start = monday(today)
    past = [start + timedelta(days=i) for i in range((today - start).days)]
    if not past:
        pytest.skip("needs an earlier day in this week")
    for d in past[:3]:
        insert_row(db, A, d)
    assert state(db, A)["remaining_this_week"] == 3
    assert plan(db, A, today)["ok"] is True
    assert rows(db) == len(past[:3]) + 1  # the past rows are still there, just not counted


def test_three_open_future_plans_still_reach_the_limit(db, today):
    start = monday(today) + timedelta(weeks=1)
    for offset in (0, 1, 2):
        plan(db, A, start + timedelta(days=offset))
    with pytest.raises(RuntimeError, match="limit_reached"):
        plan(db, A, start + timedelta(days=3))


def test_only_authorised_callers_can_run_the_cleanup(db):
    for role in ("anon", "authenticated"):
        assert db.run(f"SELECT has_function_privilege('{role}', 'public.delete_past_moments()', 'EXECUTE')") == "f"
