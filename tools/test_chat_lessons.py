"""Chat import, candidate context and verbatim proof checks. Run with Python 3.14 -B."""
import contextlib
import io
import json
from pathlib import Path
import sqlite3
import tempfile
import unittest

import chat_import as ci
import chat_lessons as cl


class ChatLessons(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.db = self.root / "private" / "chat.db"
        self.out = self.root / "private" / "candidates"
        self.write("kb/afflictions/afflictions.json", json.dumps({
            "asthma": {"name": "Asthma"}, "spiritburn": {"name": "Spiritburn"}}))
        self.write("kb/classes/abilities.json", json.dumps({"Spirituality": {"abilities": [
            {"skill": "Inquisition"}, {"skill": "Touch"}, {"skill": "Return"}]}}))
        self.write("kb/classes/priest.md", "# Priest: skills and abilities\n")
        self.write("kb/raw/live/proof.txt", "You feel short of breath.\nA second exact line.\n")

    def write(self, rel, text):
        path = self.root / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")
        return path

    def import_rows(self, rows):
        log = self.write("profile/chatlog/2026-12-10.log", "".join(
            "\t".join(row) + "\n" for row in rows))
        return ci.import_logs([log], self.db)

    def test_import_deduplicates_all_four_fields(self):
        rows = [("2026-12-10T10:00:00Z", "clt1", "Alice", "asthma"),
                ("2026-12-10T10:00:00Z", "clt1", "Bob", "asthma")]
        self.assertEqual(self.import_rows(rows + rows), 2)
        self.assertEqual(self.import_rows(rows), 0)
        with contextlib.closing(sqlite3.connect(self.db)) as db:
            self.assertEqual(db.execute("select * from lines order by talker").fetchall(), rows)

    def test_profile_discovery_and_explicit_directory(self):
        log = self.write("profiles/A/chatlog/2026-12-10.log", "")
        self.assertEqual(ci.find_logs(profiles=self.root / "profiles"), [log])
        self.assertEqual(ci.find_logs(directory=log.parent), [log])
        self.assertEqual(ci.find_logs(directory=log.parent.parent), [log])

    def test_bad_import_rolls_back_with_file_and_line(self):
        log = self.write("bad.log", "2026-12-10T10:00:00Z\tclt1\tA\tasthma\nnot a row\n")
        with self.assertRaisesRegex(ValueError, r"bad.log:2"):
            ci.import_logs([log], self.db)
        with contextlib.closing(sqlite3.connect(self.db)) as db:
            self.assertEqual(db.execute("select count(*) from lines").fetchone()[0], 0)

    def test_invalid_utf8_names_the_file_and_line_and_rolls_back(self):
        good = self.write("good.log", "2026-12-10T10:00:00Z\tclt1\tA\tasthma\n")
        bad = self.root / "invalid-utf8.log"
        # A text stream can decode ahead and fail before yielding the first valid row.
        bad.write_bytes(good.read_bytes() + b"2026-12-10T10:00:01Z\tclt1\tB\t\xff\n")
        with self.assertRaises(ValueError) as caught:
            ci.import_logs([good, bad], self.db)
        self.assertIn(f"{bad}:2:", str(caught.exception))
        self.assertIsInstance(caught.exception.__cause__, UnicodeDecodeError)
        with contextlib.closing(sqlite3.connect(self.db)) as db:
            self.assertEqual(db.execute("select count(*) from lines").fetchone()[0], 0)

    def test_candidates_affliction_with_context_gap_channel_and_since(self):
        self.import_rows([
            ("2026-12-09T10:00:00Z", "clt1", "A", "asthma yesterday"),
            ("2026-12-10T10:00:00Z", "clt1", "A", "asthma first"),
            ("2026-12-10T10:05:00Z", "clt1", "B", "yes, that one"),
            ("2026-12-10T10:05:01Z", "ct", "C", "unrelated chat"),
            ("2026-12-10T10:10:01Z", "clt1", "B", "Priest second"),
            ("2026-12-10T11:00:00Z", "clt1", "B", "ordinary chatter"),
        ])
        paths = cl.candidates(self.db, self.root, self.out, "2026-12-10")
        self.assertEqual([p.name for p in paths], ["2026-12-10.md"])
        text = paths[0].read_text(encoding="utf-8")
        self.assertIn("2026-12-10T10:00:00Z", text)
        self.assertIn("clt1", text)
        self.assertIn("asthma first", text)
        self.assertIn("affliction:asthma", text)
        self.assertIn("yes, that one", text)
        self.assertEqual(text.count("## Conversation"), 2)
        for absent in ("yesterday", "unrelated chat", "ordinary chatter"):
            self.assertNotIn(absent, text)

    def test_candidates_ability_class_word_boundaries_and_common_words(self):
        self.write("kb/classes/priest/abilities.json", json.dumps({"Zeal": {"abilities": [
            {"skill": "Spiritlance"}]}}))
        self.import_rows([
            ("2026-12-10T10:00:00Z", "clt", "A", "INQUISITION Priest Spiritlance"),
            ("2026-12-10T11:00:00Z", "clt", "B", "touch return asthmatic priesthood"),
            ("2026-12-10T12:00:00Z", "clt", "B", "PR\u0130EST"),
        ])
        text = cl.candidates(self.db, self.root, self.out)[0].read_text(encoding="utf-8")
        for term in ("ability:inquisition", "ability:spiritlance", "class:priest"):
            self.assertIn(term, text)
        self.assertNotIn("priesthood", text)
        self.assertNotIn("PR\u0130EST", text)

    def test_check_proven_player_broken_and_exit_status(self):
        lessons = self.write("lessons.md", '''Lesson: Supported wording
Chat: 2026-12-10T10:00:00Z Alice
Proof: kb/raw/live/proof.txt :: "You feel short of breath."
Proof: kb/raw/live/proof.txt :: A second exact line.

Lesson: Player advice
Chat: 2026-12-10T10:01:00Z Bob

Lesson: Wrong quote
Chat: 2026-12-10T10:02:00Z Alice
Proof: kb/raw/live/proof.txt :: You feel short of Breath.
''')
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = cl.main(["check", str(lessons)], root=self.root)
        self.assertEqual(code, 1)
        rows = out.getvalue().splitlines()
        self.assertEqual([r.split("\t")[0] for r in rows], ["PROVEN", "PLAYER", "BROKEN"])
        self.assertIn("kb/raw/live/proof.txt", rows[2])
        clean = self.write("clean.md", "Lesson: Fine\nProof: kb/raw/live/proof.txt :: A second exact line.\n")
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(cl.main(["check", str(clean)], root=self.root), 0)

    def test_check_missing_empty_malformed_and_outside_raw_are_broken(self):
        self.write("secret.txt", "private")
        lessons = self.write("bad-lessons.md", '''Lesson: Missing
Proof: kb/raw/missing.txt :: quote
Lesson: Empty
Proof: kb/raw/live/proof.txt :: ""
Lesson: Malformed
Proof: missing separator
Lesson: Escape
Proof: kb/raw/../../secret.txt :: private
Lesson: Absolute
Proof: ABSOLUTE :: private
'''.replace("ABSOLUTE", str(self.root / "secret.txt")))
        rows = cl.check_lessons(lessons, self.root)
        self.assertEqual([r[0] for r in rows], ["BROKEN"] * 5)

    def test_check_one_bad_proof_breaks_the_whole_lesson(self):
        lessons = self.write("mixed.md", '''Lesson: Mixed
Proof: kb/raw/live/proof.txt :: A second exact line.
Proof: kb/raw/missing.txt :: Missing.
''')
        self.assertEqual(cl.check_lessons(lessons, self.root)[0][0], "BROKEN")

    def test_whitespace_only_quoted_proof_is_broken(self):
        for quote in ('" "', "'   '", '"\t "', '"\u00a0"'):
            with self.subTest(quote=quote):
                lessons = self.write("whitespace.md",
                                     f"Lesson: Empty proof\nProof: kb/raw/live/proof.txt :: {quote}\n")
                row = cl.check_lessons(lessons, self.root)[0]
                self.assertEqual(row[0], "BROKEN")
                self.assertIn("empty proof text", row[2])

    def test_nonempty_quoted_proof_keeps_its_verbatim_whitespace(self):
        lessons = self.write("padded.md",
                             'Lesson: Padded\nProof: kb/raw/live/proof.txt :: " A second exact line. "\n')
        self.assertEqual(cl.check_lessons(lessons, self.root)[0][0], "BROKEN")


if __name__ == "__main__":
    unittest.main(verbosity=2)
