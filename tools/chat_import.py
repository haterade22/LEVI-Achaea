"""Import profile chatlog files into a local SQLite database outside git (.chat beside the worktrees). No network calls."""
import argparse
from contextlib import closing
from datetime import datetime
from pathlib import Path
import sqlite3
import sys

ROOT = Path(__file__).resolve().parents[1]
LOCAL = ROOT.parent / ".chat"  # beside the worktrees, like .wades (tools/wade_db.py OUT): a worktree is deleted after each release
DB = LOCAL / "chat.db"
# Same profile discovery as tools/fightlog_import.py.
PROFILES = Path.home() / ".config" / "mudlet" / "profiles"
STAMP = "%Y-%m-%dT%H:%M:%SZ"


def find_logs(directory=None, profiles=PROFILES):
    """--dir accepts either a profile or its chatlog folder."""
    if directory is not None:
        folder = Path(directory)
        if (folder / "chatlog").is_dir():
            folder /= "chatlog"
        if not folder.is_dir():
            raise ValueError(f"Chat folder does not exist: {folder}")
        return sorted(folder.glob("*.log"))
    return sorted(Path(profiles).glob("*/chatlog/*.log"))


def import_logs(logs, database=DB):
    database = Path(database)
    database.parent.mkdir(parents=True, exist_ok=True)
    with closing(sqlite3.connect(database)) as db:
        db.execute("""CREATE TABLE IF NOT EXISTS lines (
            ts TEXT NOT NULL, channel TEXT NOT NULL, talker TEXT NOT NULL, text TEXT NOT NULL,
            UNIQUE(ts, channel, talker, text))""")
        before = db.total_changes
        with db:
            for path in logs:
                # Decode each physical row inside the error guard; text streams can decode ahead.
                with Path(path).open("rb") as stream:
                    for number, raw in enumerate(stream, 1):
                        try:
                            raw = raw.decode("utf-8")
                            fields = raw.rstrip("\r\n").split("\t")
                            if len(fields) != 4 or not raw.endswith("\n"):
                                raise ValueError("expected a complete UTC TSV row")
                            stamp = datetime.strptime(fields[0], STAMP)
                            if stamp.strftime(STAMP) != fields[0]:
                                raise ValueError("expected an ISO UTC timestamp")
                        except ValueError as err:
                            raise ValueError(f"{path}:{number}: {err}") from err
                        db.execute("INSERT OR IGNORE INTO lines VALUES (?, ?, ?, ?)", fields)
        return db.total_changes - before


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dir", type=Path, help="profile or chatlog folder; default: all Mudlet profiles")
    args = parser.parse_args(argv)
    try:
        logs = find_logs(args.dir)
        if not logs:
            print(f"No chat logs found under {args.dir or PROFILES}.", file=sys.stderr)
            return 1
        added = import_logs(logs)
    except (OSError, ValueError, sqlite3.Error) as err:
        print(f"Import failed: {err}", file=sys.stderr)
        return 1
    print(f"Imported {added} new lines from {len(logs)} files into {DB}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
