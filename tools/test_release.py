"""Tests for tools/release.py: the decisions, with no network and no git.

    python -B tools/test_release.py
"""
import json
import os
import re
import sys
import tempfile
import unittest
import zipfile

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import release as rel  # noqa: E402

PASSED = {"event": "push", "status": "completed", "conclusion": "success"}
FAILED = {"event": "push", "status": "completed", "conclusion": "failure"}
RUNNING = {"event": "push", "status": "in_progress", "conclusion": ""}
OTHER = {"event": "pull_request", "status": "completed", "conclusion": "success"}


class TagReady(unittest.TestCase):
    def test_commits_at_version_is_the_leading_run_only(self):
        history = [("c3", "4.7.501"), ("c2", "4.7.501"), ("c1", "4.7.500"), ("c0", "4.7.501")]
        self.assertEqual(rel.commits_at_version(history, "4.7.501"), ["c3", "c2"])
        self.assertEqual(rel.commits_at_version(history, "4.7.500"), [], "main is past that version")
        self.assertEqual(rel.commits_at_version([("c1", None)], "4.7.501"), [])

    def test_judge_runs(self):
        self.assertEqual(rel.judge_runs([]), "none")
        self.assertEqual(rel.judge_runs([OTHER]), "none", "only the push run of the commit counts")
        self.assertEqual(rel.judge_runs([PASSED]), "passed")
        self.assertEqual(rel.judge_runs([RUNNING]), "running")
        self.assertEqual(rel.judge_runs([FAILED]), "failed")
        self.assertEqual(rel.judge_runs([FAILED, PASSED]), "passed", "a re-run after an outage that passed")
        self.assertEqual(rel.judge_runs([FAILED, RUNNING]), "running", "a re-run that has not finished is not a failure yet")

    def test_runs_of_commit_filters_the_list_itself(self):
        mine = {"headSha": "aaa", "event": "push", "status": "completed", "conclusion": "success"}
        other = {"headSha": "bbb", "event": "push", "status": "completed", "conclusion": "failure"}
        self.assertEqual(rel.runs_of_commit([other, mine], "aaa"), [mine])
        self.assertEqual(rel.runs_of_commit([other], "aaa"), [])

    def test_pick_commit_takes_the_newest_commit_when_its_run_passed(self):
        states = {"c3": "passed", "c2": "passed", "c1": "passed"}
        sha, seen = rel.pick_commit(["c3", "c2", "c1"], states.get)
        self.assertEqual(sha, "c3")
        self.assertEqual(seen, [("c3", "passed")])

    def test_pick_commit_never_offers_an_older_commit_while_the_newest_runs(self):
        # 2026-12-04: v4.7.617's newest commit held two HIGH fixes; the older commit had passed.
        states = {"c3": "running", "c2": "passed", "c1": "passed"}
        sha, seen = rel.pick_commit(["c3", "c2", "c1"], states.get)
        self.assertIsNone(sha)
        self.assertEqual(seen, [("c3", "running")])

    def test_pick_commit_never_offers_an_older_commit_when_the_newest_failed(self):
        sha, seen = rel.pick_commit(["c3", "c2"], {"c3": "failed", "c2": "passed"}.get)
        self.assertIsNone(sha)
        self.assertEqual(seen, [("c3", "failed")])

    def test_pick_commit_with_no_candidate(self):
        self.assertEqual(rel.pick_commit([], {}.get), (None, []))

    def test_a_word_that_is_not_a_version_is_not_run(self):
        rows = []
        self.assertEqual(rel.tag_ready("latest", out=rows.append), 2)
        self.assertIn("NOT RUN", rows[0])

    def test_version_key(self):
        self.assertLess(rel.version_key("v4.7.99"), rel.version_key("4.7.100"))
        self.assertIsNone(rel.version_key("dmap-v1.0"))


class Post(unittest.TestCase):
    XML = '<Script><script>ataxiagui = ataxiagui or {}\nataxiaVersion = &quot;%s&quot;\t--last was 4.3</script></Script>'

    def test_version_in_xml_reads_both_quote_forms(self):
        self.assertEqual(rel.version_in_xml(self.XML % "4.7.500"), "4.7.500")
        self.assertEqual(rel.version_in_xml('ataxiaVersion = "4.7.9"'), "4.7.9")
        self.assertIsNone(rel.version_in_xml("no version here"))

    def test_version_in_package_and_in_the_loose_file(self):
        with tempfile.TemporaryDirectory() as folder:
            package = os.path.join(folder, "Book_of_Leviticus.mpackage")
            with zipfile.ZipFile(package, "w") as z:
                z.writestr("Book_of_Leviticus.xml", self.XML % "4.7.501")
                z.writestr("config.lua", "mpackage = [[Book_of_Leviticus]]")
            loose = os.path.join(folder, "Book_of_Leviticus.xml")
            with open(loose, "w", encoding="utf-8") as fh:
                fh.write(self.XML % "4.7.496")
            self.assertEqual(rel.version_in_package(package), "4.7.501")
            self.assertEqual(rel.version_in_loose_xml(loose), "4.7.496")
            self.assertIsNone(rel.version_in_package(os.path.join(folder, "missing.mpackage")))
            self.assertIsNone(rel.version_in_package(loose), "a file that is not a zip has no readable version")
            self.assertIsNone(rel.version_in_loose_xml(os.path.join(folder, "missing.xml")))

    def test_judge_build_folder(self):
        self.assertEqual(rel.judge_build_folder("4.7.501", "4.7.501", "4.7.501"), [])
        # The state found on 2026-11-13: the package was refreshed, the loose XML was three versions old.
        problems = rel.judge_build_folder("4.7.499", "4.7.499", "4.7.496")
        self.assertEqual(problems, ["the loose Book_of_Leviticus.xml holds 4.7.496"])
        self.assertEqual(len(rel.judge_build_folder("4.7.501", None, None)), 2)
        self.assertIn("no readable version", rel.judge_build_folder("4.7.501", None, "4.7.501")[0])

    def test_a_file_with_the_old_name_is_found(self):
        with tempfile.TemporaryDirectory() as folder:
            self.assertEqual(rel.old_files(folder), [])
            for name in ("Levi_Ataxia.xml", "Book_of_Leviticus.xml"):
                open(os.path.join(folder, name), "w").close()
            self.assertEqual(rel.old_files(folder), ["Levi_Ataxia.xml"])

    def test_a_release_needs_the_package_under_both_names(self):
        both = json.dumps({"assets": [{"name": "Book_of_Leviticus.mpackage"}, {"name": "Levi_Ataxia.mpackage"}]})
        self.assertEqual(rel.missing_assets(both), [])
        self.assertEqual(rel.missing_assets('{"assets": [{"name": "Book_of_Leviticus.mpackage"}]}'), ["Levi_Ataxia.mpackage"])
        self.assertIsNone(rel.missing_assets(""), "no answer is not a verdict")


class OnePackageName(unittest.TestCase):
    """The name is in five files. An updater that asks for a file that no release has stops every update (404)."""

    def read(self, *parts):
        with open(os.path.join(rel.ROOT, *parts), encoding="utf-8") as fh:
            return fh.read()

    def test_the_build_and_the_updater_use_the_name(self):
        updater = self.read("src_new", "scripts", "levi_ataxia", "levi", "ataxia", "misc_scripts", "021_Auto_Update.lua")
        self.assertEqual(json.loads(self.read("muddler_project", "mfile"))["package"], rel.PACKAGE)
        self.assertEqual(re.findall(r'^PACKAGE_NAME = "(.*?)"', self.read("tools", "convert_to_muddler.py"), re.M), [rel.PACKAGE])
        self.assertEqual(re.findall(r'^local UPDATE_URL = ".*/releases/latest/download/(.*?)"', updater, re.M), [rel.PACKAGE + ".mpackage"])
        self.assertIn('local OLD_NAME, NEW_NAME = "%s", "%s"' % (rel.OLD_PACKAGE, rel.PACKAGE), updater)

    def test_the_workflow_publishes_both_assets(self):
        workflow = self.read(".github", "workflows", "build.yml")
        release = workflow[workflow.index("softprops/action-gh-release"):]
        published = re.findall(r"^ +muddler_project/build/(\S+)$", release, re.M)
        self.assertEqual(sorted(published), sorted(rel.ASSETS))
        self.assertIn("cp muddler_project/build/%s muddler_project/build/%s" % rel.ASSETS, workflow)
        self.assertIn("fail_on_unmatched_files: true", release)


if __name__ == "__main__":
    unittest.main(verbosity=1)
