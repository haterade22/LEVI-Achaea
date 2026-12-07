#!/usr/bin/env python3
"""Every process of this repository that runs by itself, and whether it did what it should (docs/processes.md).

The maintainer, 2026-12-07: "there are processes and workflows that run, some at specific times or conditions and it should
make a note of all of them and ensure they are working as intended and keep track of that."

One row for each process of the register. Each row reads its evidence (GitHub, the Windows task scheduler, the files that the
process writes) and prints one status:
  OK          the evidence shows that it ran when it should, and did its work
  LATE        it did not run or did not finish its work in its time, or it waits for a person
  FAIL        it ran and failed, or what it wrote is wrong
  UNVERIFIED  no evidence can say (a process that leaves no trace, or a source we cannot read here)

It only reads (an issue with --issue, and the log file with --log, are the only things it writes). It changes no schedule, no file of a process, and nothing in the game.

    python -B tools/check_processes.py            the table
    python -B tools/check_processes.py --json     the same as JSON
    python -B tools/check_processes.py --write    also put each status and today's date into docs/processes.md
    python -B tools/check_processes.py --issue    also open a GitHub issue for each FAIL row that has no open issue yet
    python -B tools/check_processes.py --log F    also add the table, with the time, to the file F

The Windows task "LEVI daily health check" runs `--issue --log` each day at 07:50 (docs/processes.md, row `task-check`).

Exit code: 1 when a row is FAIL, else 0 (LATE and UNVERIFIED are for a person to read, not a broken check).
Paths: LEVI_PROFILE (the Mudlet profile folder), LEVI_WADES (the .wades folder), LEVI_REFRESH_LOG (the review refresh log).
"""
import json
import os
import re
import subprocess
import sys
import time

TOOLS = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(TOOLS)
REGISTER = os.path.join(ROOT, "docs", "processes.md")
HOME = os.path.expanduser("~")
PROFILE = os.environ.get("LEVI_PROFILE", os.path.join(HOME, ".config", "mudlet", "profiles", "Leviticus Dom Profile"))
WADES = os.environ.get("LEVI_WADES", os.path.join(os.path.dirname(ROOT), ".wades"))
REFRESH_LOG = os.environ.get("LEVI_REFRESH_LOG", "E:/LEVI-Review-Refresh/refresh.log")
HOUR, DAY = 3600, 86400
CHECK_TASK = "LEVI daily health check"
ISSUE_TITLE = "Process check FAIL: %s"
OK, LATE, FAIL, UNVERIFIED = "OK", "LATE", "FAIL", "UNVERIFIED"


def run(argv, timeout=60):
    """(exit code, stdout) of a command, or (None, why) when it cannot run. A failed command also gives its stderr (gh writes
    "not logged in" there), and the text is read as UTF-8 (an issue title can hold any character)."""
    try:
        p = subprocess.run(argv, capture_output=True, encoding="utf-8", errors="replace", timeout=timeout,
                           stdin=subprocess.DEVNULL, cwd=ROOT)
        return p.returncode, p.stdout if p.returncode == 0 else (p.stdout or "") + (p.stderr or "")
    except (OSError, subprocess.TimeoutExpired) as e:
        return None, str(e)


def mtime(path):
    try:
        return os.path.getmtime(path)
    except OSError:
        return None


def newest(folder, pattern=r".*"):
    """(path, mtime) of the newest file in `folder` whose name matches, or (None, None)."""
    try:
        names = [n for n in os.listdir(folder) if re.match(pattern, n)]
    except OSError:
        return None, None
    best = max(names, key=lambda n: mtime(os.path.join(folder, n)) or 0, default=None)
    return (os.path.join(folder, best), mtime(os.path.join(folder, best))) if best else (None, None)


def age(t, now):
    if t is None:
        return "never"
    s = now - t
    return "%d min ago" % (s // 60) if s < 2 * HOUR else "%.1f h ago" % (s / HOUR) if s < 2 * DAY else "%.1f days ago" % (s / DAY)


# ----------------------------------------------------------------------------- the decisions (pure: the tests call these)
def judge_runs(runs):
    """GitHub runs of one workflow, newest first: [{conclusion, status, createdAt}]."""
    if runs is None:
        return UNVERIFIED, "gh could not list the runs"
    # A cancelled or skipped run says nothing about the code (review 2026-12-07): only a real end counts.
    done = [r for r in runs if r.get("status") == "completed" and r.get("conclusion") not in ("cancelled", "skipped", "neutral")]
    if not done:
        return UNVERIFIED, "no finished run in the list"
    last = done[0]
    fails = sum(r.get("conclusion") in ("failure", "timed_out") for r in done)
    text = "last %s %s; %d of %d failed" % (last.get("createdAt", "?"), last.get("conclusion"), fails, len(done))
    return (FAIL if last.get("conclusion") in ("failure", "timed_out") else OK), text


def judge_task(info, every, now):
    """A Windows task: {last: epoch or None, result: int, state}. `every`: seconds between two runs."""
    if info is None:
        return UNVERIFIED, "the task scheduler could not be read"
    if not info.get("found"):
        return FAIL, "the task is not installed"
    if info.get("state") == "Disabled":
        return LATE, "the task is disabled"
    text = "last run %s, result 0x%X" % (age(info.get("last"), now), info.get("result", 0))
    if info.get("result") == 0x41303:                            # 0x41303: it has not run yet
        return LATE, text
    if info.get("result", 0) not in (0, 0x41301):               # 0x41301: it runs now
        return FAIL, text
    if info.get("last") is None or now - info["last"] > 2 * every + 10 * 60:
        return LATE, text
    return OK, text


def judge_refresh(log_text, now):
    """tools/review_refresh.py: it runs each day and makes a review every 7 days. The log has '--- <date> <time> run' blocks."""
    if log_text is None:
        return UNVERIFIED, "no refresh log"
    blocks = re.findall(r"^--- (\d{4}-\d{2}-\d{2}) (\d{2}:\d{2}) run\n(.*?)(?=^--- |\Z)", log_text, re.M | re.S)
    if not blocks:
        return UNVERIFIED, "the log has no run"
    day, hm, body = blocks[-1]
    last = time.mktime(time.strptime(day + " " + hm, "%Y-%m-%d %H:%M"))
    real = [b for b in blocks if "not due" not in b[2]]
    if re.search(r"(?i)error|traceback|failed", body):
        return FAIL, "the run of %s says: %s" % (day, body.strip().splitlines()[-1][:120])
    m = re.search(r"the last run was (\d{4}-\d{2}-\d{2})", body)
    review = m.group(1) if m else (real[-1][0] if real else None)
    text = "last run %s; last review %s" % (day, review or "never")
    if now - last > 2 * DAY:
        return LATE, text
    if review and now - time.mktime(time.strptime(review, "%Y-%m-%d")) > 8 * DAY:
        return LATE, text
    return OK, text


def judge_wade_report(state, now):
    """The daily report of wade_report.py auto (from 07:40): state.json report_at."""
    if state is None:
        return UNVERIFIED, "no .wades/state.json"
    at = state.get("report_at")
    text = "report made %s" % age(at, now)
    return (OK if at and now - at < 26 * HOUR else LATE), text


def judge_deaths(game_deaths, explained, now):
    """Each death that the game wrote (profile wades/deaths/<id>.txt) has its explanation (.wades/deaths/<id>.md) within an hour."""
    if game_deaths is None:
        return UNVERIFIED, "the profile's death folder cannot be read"
    # out_<date>: a death outside the tower. tools/wade_death.py does not explain it (OUT_LOG there); tools/denizen_deaths.py reads it.
    game_deaths = {d: t for d, t in game_deaths.items() if not d.startswith("out_")}
    missing = [d for d, t in game_deaths.items() if d not in explained and now - t > HOUR]
    text = "%d deaths written, %d explained" % (len(game_deaths), sum(d in explained for d in game_deaths))
    return (LATE, text + "; not explained: " + ", ".join(sorted(missing))) if missing else (OK, text)


def judge_fixes(log_lines):
    """The fix of a death (wade_report.py auto): the last 'fix <id>: ...' line of .wades/auto.log."""
    fix = [l for l in log_lines if re.match(r"fix \S+: ", l)]
    if not fix:
        return UNVERIFIED, "no fix line in auto.log"
    last = fix[-1].strip()
    if ": waits" in last:
        return LATE, last[:200]
    if re.search(r"(?i)error|failed", last):
        return FAIL, last[:200]
    return OK, last[:200]


def judge_review(log_lines):
    """The review by Claude (wade_report.py auto): the last 'review: ...' line of .wades/auto.log."""
    rev = [l for l in log_lines if l.startswith("review: ")]
    if not rev:
        return UNVERIFIED, "no review line in auto.log"
    last = rev[-1].strip()
    return (FAIL if re.search(r"(?i)error|failed", last) else OK), last[:200]


def judge_update(installed, latest):
    """The package in the game against the newest release. The updater only offers it: the maintainer reimports."""
    if not installed or not latest:
        return UNVERIFIED, "installed %s, latest %s" % (installed or "?", latest or "?")
    try:
        newer = [int(x) for x in installed.split(".")] >= [int(x) for x in latest.split(".")]
    except ValueError:
        return UNVERIFIED, "installed %s, latest %s: not a version number" % (installed, latest)
    if newer:
        return OK, "installed v%s = latest" % installed
    return LATE, "installed v%s, latest release v%s: waits for a reimport" % (installed, latest)


def judge_written(t, played, what, slack=DAY, home_seen=True):
    """A file that the game writes while it plays: written within `slack` of the last sign of play (the newest decision log).
    `home_seen`: the folder that holds it exists here. Without it the source cannot be read: UNVERIFIED (review 2026-12-07)."""
    if t is None:
        return (FAIL, "%s: no file" % what) if home_seen else (UNVERIFIED, "%s: its folder is not on this machine" % what)
    if played is None:
        return UNVERIFIED, "%s written %s; no sign of play to compare" % (what, time.strftime("%Y-%m-%d %H:%M", time.localtime(t)))
    text = "%s written %s, play seen %s" % (what, time.strftime("%Y-%m-%d %H:%M", time.localtime(t)),
                                             time.strftime("%Y-%m-%d %H:%M", time.localtime(played)))
    return (OK if played - t <= slack else LATE), text


# ----------------------------------------------------------------------------- the evidence
def gh_runs(workflow):
    code, out = run(["gh", "run", "list", "--workflow", workflow, "--branch", "main", "--limit", "20", "--json", "status,conclusion,createdAt"])
    try:
        return json.loads(out) if code == 0 else None
    except ValueError:
        return None


def win_task(name):
    if os.name != "nt":
        return None
    ps = ("$t = Get-ScheduledTask -TaskName '%s' -ErrorAction SilentlyContinue; if (-not $t) { '{\"found\":false}' } else { "
          "$i = $t | Get-ScheduledTaskInfo; [pscustomobject]@{found=$true; state=[string]$t.State; result=[int64]$i.LastTaskResult; "
          "last=if ($i.LastRunTime.Year -gt 2000) { ([DateTimeOffset]$i.LastRunTime).ToUnixTimeSeconds() } else { $null } } | ConvertTo-Json -Compress }") % name
    code, out = run(["powershell", "-NoProfile", "-NonInteractive", "-Command", ps])
    try:
        return json.loads(out) if code == 0 and out.strip() else None
    except ValueError:
        return None


def read(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.read()
    except OSError:
        return None


def installed_version():
    text = read(os.path.join(PROFILE, "Book_of_Leviticus", "config.lua")) or ""
    m = re.search(r"\d+\.\d+\.\d+", text)
    return m.group(0) if m else None


def latest_release():
    # The newest package release by its tag: "latest" can be another release of the repository (dmap-v*; review 2026-12-07).
    code, out = run(["gh", "release", "list", "--limit", "30", "--json", "tagName,createdAt"])
    try:
        tags = json.loads(out) if code == 0 else []
    except ValueError:
        return None
    for r in sorted(tags, key=lambda r: r.get("createdAt") or "", reverse=True):
        m = re.match(r"^v(\d+\.\d+\.\d+)$", r.get("tagName") or "")
        if m:
            return m.group(1)
    return None


def death_files(folder, ext):
    try:
        return {os.path.splitext(n)[0]: mtime(os.path.join(folder, n)) for n in os.listdir(folder) if n.endswith(ext)}
    except OSError:
        return None


def hooks_path():
    code, out = run(["git", "-C", ROOT, "config", "core.hooksPath"])
    return out.strip() if code == 0 else None


def rows(now=None):
    now = now or time.time()
    out = []

    def add(rid, status_text):
        out.append({"id": rid, "status": status_text[0], "evidence": status_text[1]})

    add("gh-build", judge_runs(gh_runs("build.yml")))
    add("gh-dmap", judge_runs(gh_runs("dmap.yml")))
    add("task-wade", judge_task(win_task("LEVI wade analysis"), 15 * 60, now))
    log = (read(os.path.join(WADES, "auto.log")) or "").splitlines()
    state_text = read(os.path.join(WADES, "state.json"))
    try:
        state = json.loads(state_text) if state_text else None
    except ValueError:  # the task writes the file every 15 min: a torn read is possible (review 2026-12-07)
        state = None
    add("wade-report", judge_wade_report(state, now))
    game = death_files(os.path.join(PROFILE, "wades", "deaths"), ".txt")
    add("wade-deaths", judge_deaths(game, set(death_files(os.path.join(WADES, "deaths"), ".md") or {}), now))
    add("wade-fixes", judge_fixes(log))
    add("wade-review", judge_review(log))
    add("task-refresh", judge_task(win_task("LEVI review refresh"), DAY, now))
    add("refresh-run", judge_refresh(read(REFRESH_LOG), now))
    add("task-check", judge_task(win_task(CHECK_TASK), DAY, now))
    hp = hooks_path()
    add("git-prepush", (OK, "core.hooksPath = .githooks") if hp == ".githooks" else (FAIL, "core.hooksPath is %r" % hp))
    add("game-update", judge_update(installed_version(), latest_release()))
    played = newest(os.path.join(PROFILE, "decisions"), r".*\.log$")[1]
    # The decision log against the other file that play writes: the saved settings (the profile saves at each change and at quit).
    add("game-decisions", judge_written(played, mtime(os.path.join(PROFILE, "ataxia")), "the decision log", home_seen=os.path.isdir(PROFILE)))
    add("game-save", judge_written(mtime(os.path.join(PROFILE, "ataxia")), played, "the saved settings (ataxia)", home_seen=os.path.isdir(PROFILE)))
    add("game-history", judge_written(mtime(os.path.join(PROFILE, "mnemosyne_history.lua")), played, "the Mnemosyne history", home_seen=os.path.isdir(PROFILE)))
    add("game-wadelog", judge_written(newest(os.path.join(PROFILE, "wades"), r".*\.jsonl$")[1], played, "the wade log", slack=7 * DAY, home_seen=os.path.isdir(PROFILE)))
    add("wade-import", judge_written(mtime(os.path.join(WADES, "wades.db")), newest(os.path.join(PROFILE, "wades"), r".*\.jsonl$")[1],
                                     "the wade database", slack=HOUR, home_seen=os.path.isdir(WADES)))
    t = newest(os.path.join(PROFILE, "fightlogs"))[1]
    add("game-fightlog", (UNVERIFIED, "it records a PvP fight; newest %s; no source says when the last fight was" % (
        time.strftime("%Y-%m-%d", time.localtime(t)) if t else "none")))
    for rid in ("timer-bard", "timer-nightmare", "timer-mapper"):
        add(rid, (UNVERIFIED, "a game timer that writes nothing: only its source can be read (docs/processes.md)"))
    return out


# ----------------------------------------------------------------------------- the register
def write_register(results, today):
    text = read(REGISTER)
    if text is None:
        raise SystemExit("check_processes: no %s" % REGISTER)
    by = {r["id"]: r for r in results}
    lines = []
    for line in text.splitlines():
        m = re.match(r"^\| `([a-z0-9-]+)` \|", line)
        if m and m.group(1) in by:
            cells = line.split(" | ")
            r = by[m.group(1)]
            cells[-2] = "%s %s" % (r["status"], today)
            cells[-1] = r["evidence"].replace("|", "/") + " |"
            line = " | ".join(cells)
        lines.append(line)
    with open(REGISTER, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")


# ----------------------------------------------------------------------------- the issues
def open_issues(results, runner=None):
    """Open one GitHub issue for each FAIL row that has no open issue with its title. Returns one line for each FAIL row."""
    runner = runner or run
    fails = [r for r in results if r["status"] == FAIL]
    if not fails:
        return []
    code, out = runner(["gh", "issue", "list", "--state", "open", "--limit", "200", "--json", "title"])
    try:
        titles = {i["title"] for i in json.loads(out)} if code == 0 else None
    except ValueError:
        titles = None
    if titles is None:  # without the list a second issue for the same row is possible: open none, say why
        return ["issue: not opened for %s: the open issues could not be read (%s)" % (r["id"], (out or "").strip()[:200]) for r in fails]
    lines = []
    for r in fails:
        title = ISSUE_TITLE % r["id"]
        if title in titles:
            lines.append("issue: %s already has an open issue" % r["id"])
            continue
        body = ("The daily process check (`tools/check_processes.py`, Windows task \"%s\") found this row FAIL on %s.\n\n"
                "Evidence: %s\n\nThe row and how to judge it: `docs/processes.md`, row `%s`. Close this issue when the row is OK again."
                % (CHECK_TASK, time.strftime("%Y-%m-%d %H:%M"), r["evidence"], r["id"]))
        code, out = runner(["gh", "issue", "create", "--title", title, "--body", body])
        lines.append("issue: %s %s" % (r["id"], (out or "").strip() if code == 0 else "NOT opened (%s)" % (out or "").strip()[:200]))
    return lines


def main(argv=None):
    argv = sys.argv[1:] if argv is None else argv
    log = None
    if "--log" in argv:
        i = argv.index("--log")
        if i + 1 >= len(argv):
            raise SystemExit("check_processes: --log needs a file")
        log = argv[i + 1]
    results = rows()
    counts = {s: sum(r["status"] == s for r in results) for s in (OK, LATE, FAIL, UNVERIFIED)}
    table = ["%-11s %-15s %s" % (r["status"], r["id"], r["evidence"]) for r in results]
    table += ["", ", ".join("%d %s" % (n, s) for s, n in counts.items())]
    if "--issue" in argv:
        table += open_issues(results)
    if "--json" in argv:
        print(json.dumps(results, indent=1))
    else:
        print("\n".join(table))
    if log:
        try:
            os.makedirs(os.path.dirname(os.path.abspath(log)), exist_ok=True)
            with open(log, "a", encoding="utf-8") as f:
                f.write("--- %s\n%s\n" % (time.strftime("%Y-%m-%d %H:%M"), "\n".join(table)))
        except OSError as e:
            print("check_processes: the log %s could not be written: %s" % (log, e))
    if "--write" in argv:
        write_register(results, time.strftime("%Y-%m-%d"))
    if "--issue" in argv:
        # The issues are the alarm of the daily task. Its own exit code must stay 0: row task-check judges that code, and an
        # exit 1 for another row's FAIL would keep task-check FAIL every day after (review 2026-12-07).
        return 0
    return 1 if any(r["status"] == FAIL for r in results) else 0


if __name__ == "__main__":
    sys.exit(main())
