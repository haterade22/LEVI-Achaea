"""Which review does this change need? Applies .claude/skills/deep-review/scope.toml to a diff and names the tier, the checklists and the reviewers.

    python -B tools/review_scope.py                     # this branch against origin/main, uncommitted and new files included
    python -B tools/review_scope.py --commit <commit>   # one commit of the past
    python -B tools/review_scope.py --files <glob> ...  # an audit of files as they are now ("src_new/scripts/**/psion/**")

It only reads. Exit 0: it could tell. Exit 2: it could not, and it says why. tools/ci_local.py prints the first line of its answer at the end
of each run: until 2026-12-03 nothing started the deep review, and in 59 sessions it never ran.
"""
import argparse
import re
import subprocess
import sys
import tempfile
import tomllib
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from review_refresh import matches  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
RULE = ".claude/skills/deep-review/scope.toml"
# parse_diff needs this form, whatever the git config of this machine says (diff.noprefix, diff.mnemonicPrefix, color.ui).
DIFF = ("diff", "--no-color", "--no-ext-diff", "--no-renames", "-U0", "--src-prefix=a/", "--dst-prefix=b/")


class CannotTell(Exception):
    pass


def git(root, *args):
    # Files and not pipes: with a pipe, the time limit waits for the real git below the wrapper of Git for Windows (ci_local.git_run).
    with tempfile.TemporaryFile() as out, tempfile.TemporaryFile() as err:
        try:
            done = subprocess.run(["git", "-c", "core.quotepath=off", *args], cwd=root, stdin=subprocess.DEVNULL, stdout=out, stderr=err, timeout=120)
        except (OSError, subprocess.TimeoutExpired) as error:
            raise CannotTell("git: %s" % error) from error
        out.seek(0)
        err.seek(0)
        if done.returncode:
            raise CannotTell("git %s: %s" % (args[0], err.read().decode("utf-8", "replace").strip()[:200]))
        return out.read().decode("utf-8", "replace")


def parse_diff(text):
    """{path: [each added or removed line, without its sign]} of a git diff with -U0 --no-renames."""
    changed, path, header = {}, None, False
    for line in text.split("\n"):
        if line.startswith("diff --git "):
            path, header = None, True
        elif line.startswith("@@"):
            header = False
        elif header and line.startswith(("--- a/", "+++ b/")):
            path = line[6:].rstrip("\t\r")
            changed.setdefault(path, [])
        elif not header and path and line[:1] in ("+", "-"):  # a removed Lua comment reads "--- text": only the header flag tells it from a path
            changed[path].append(line[1:])
    return changed


def lines_of(root, path):
    """No line for what cannot be read: a tracked file that is deleted on disk, another repository inside this one. Its path still counts."""
    try:
        return (Path(root) / path).read_text(encoding="utf-8", errors="replace").splitlines()
    except OSError:
        return []


def branch_changes(root):
    base = git(root, "merge-base", "origin/main", "HEAD").strip()
    changed = parse_diff(git(root, *DIFF, base))
    for path in git(root, "ls-files", "--others", "--exclude-standard").splitlines():
        changed[path] = lines_of(root, path)
    return changed


def commit_changes(root, commit):
    return parse_diff(git(root, *DIFF, commit + "^", commit))


def file_changes(root, globs):
    found = {p: lines_of(root, p) for p in git(root, "ls-files").splitlines() if matches(p, globs)}
    if not found:
        raise CannotTell("no file matches %s" % " ".join(globs))
    return found


def decide(rule, changed):
    """{tier, why, lines (of shipped files), lenses {checklist: [files]}, left_out, reviewers}"""
    shipped = [p for p in sorted(changed) if matches(p, rule["shipped"])]
    lines = sum(len(changed[p]) for p in shipped)
    lenses = {}
    for lens in rule["lens"]:
        pattern = re.compile(lens["lines"]) if lens.get("lines") else None
        for path in sorted(changed):
            if matches(path, lens["paths"]) and (not pattern or any(pattern.search(line) for line in changed[path])):
                files = lenses.setdefault(lens["file"], [])
                if path not in files:
                    files.append(path)
    core = next(((p, row["why"]) for row in rule["tier1"] for p in shipped if matches(p, row["paths"])), None)
    if core:
        tier, why = 1, "%s (%s)" % (core[1], core[0].rsplit("/", 1)[-1])
    elif lines >= rule["size"]["tier1_from"]:
        tier, why = 1, "%d changed lines of shipped files" % lines
    elif lenses:
        tier, why = 2, "shipped files outside the shared core" if shipped else "tests, tools or CI only"
    else:
        tier, why = 3, "no shipped file, test, tool or CI file"
    combat = any(matches(p, rule["combat"]) and not matches(p, rule["no_combat"]) for p in shipped)
    if tier == 3:
        reviewers = "no reviewer"
    elif tier == 1 and lines >= rule["size"]["split_from"]:
        reviewers = "one Opus reviewer for each checklist (Sonnet for tests-and-tools.md)"
    else:
        reviewers = "one %s reviewer for all of them" % ("Opus" if tier == 1 or combat else "Sonnet")
    left_out = sorted({lens["file"] for lens in rule["lens"]} - set(lenses))
    return {"tier": tier, "why": why, "lines": lines, "lenses": lenses, "left_out": left_out, "reviewers": reviewers}


def summary(result):
    if result["tier"] == 3:
        return "Review: none owed. The change holds %s." % result["why"]
    return "Review: tier %d, %s. Checklists: %s; %s. Skill deep-review (.claude/skills/deep-review/SKILL.md)." % (
        result["tier"], result["why"], ", ".join(result["lenses"]), result["reviewers"])


def load_rule(root):
    try:
        with open(Path(root) / RULE, "rb") as fh:
            return tomllib.load(fh)
    except (OSError, tomllib.TOMLDecodeError) as error:
        raise CannotTell("%s: %s" % (RULE, error)) from error


def branch_line(root=ROOT):
    """The one line for tools/ci_local.py. It never raises: a review that nobody can name must not stop the check."""
    try:
        return summary(decide(load_rule(root), branch_changes(root)))
    except Exception as error:  # noqa: BLE001
        return "Review: cannot tell which one is owed (%s). Run tools/review_scope.py." % error


def main(argv=None, root=ROOT):
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    pick = parser.add_mutually_exclusive_group()
    pick.add_argument("--commit")
    pick.add_argument("--files", nargs="+", metavar="GLOB")
    args = parser.parse_args(argv)
    try:
        rule = load_rule(root)
        if args.commit:
            changed = commit_changes(root, args.commit)
        else:
            changed = file_changes(root, args.files) if args.files else branch_changes(root)
        result = decide(rule, changed)
    except CannotTell as error:
        print("Review: cannot tell. %s" % error)
        return 2
    print(summary(result))
    for lens, files in result["lenses"].items():
        print("\n%s:" % lens)
        for path in files:
            print("  " + path)
    if result["left_out"] and result["tier"] < 3:
        print("\nNot reached by this change: %s." % ", ".join(result["left_out"]))
    return 0


if __name__ == "__main__":
    sys.exit(main())
