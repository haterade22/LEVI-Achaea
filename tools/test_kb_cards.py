"""Tests for tools/kb_cards.py: the validator, the ldm.db parser, the source and anchor checks, the ldm
cross-check and the page.

    python -B tools/test_kb_cards.py
"""
import copy
import os
import sys
import tempfile
import unittest

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import kb_cards as kc  # noqa: E402

try:
    import jsonschema
except ImportError:
    # Three results (.claude/rules/tests.md): without jsonschema the comparison of our own validator against the
    # reference one cannot run, so the whole file is NOT RUN (exit 2), never a skip that lets the suite say OK.
    # CI installs it (build.yml, "Install jsonschema for the card database"); the row has "needs": ["jsonschema"].
    print("NOT RUN: tools/test_kb_cards.py needs jsonschema (pip install jsonschema)")
    sys.exit(2)

SCHEMA = kc.load(kc.p(kc.SCHEMA))


def fact(v="x", src="none", conf="UNVERIFIED", **kw):
    d = {"value": v, "source": src, "confidence": conf}
    d.update(kw)
    return d


def use():
    return {"verdict": "unknown", "when": "Not researched.", "status": "none"}


def good(key="abc", **kw):
    r = {"key": key, "kind": "legend_card", "name": "Abc", "depth": "short", "owned": fact("no"),
         "effect": fact("does a thing"), "cost": {},
         "lines": {"success": [], "refusal": [], "cooldown": [], "expire": []},
         "uses": {"bash": use(), "wade": use(), "pvp": use()}}
    r.update(kw)
    return r


def doc(*recs):
    return {"about": "a", "records": list(recs)}


class Fixture(unittest.TestCase):
    """A small repository in a temp folder: one raw file of 3 lines and one src_new file."""

    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        cls.root = cls.tmp.name
        os.makedirs(os.path.join(cls.root, "kb", "raw"))
        os.makedirs(os.path.join(cls.root, "src_new"))
        with open(os.path.join(cls.root, "kb", "raw", "t.txt"), "w", encoding="utf-8") as f:
            f.write("one\ntwo\nthree\n")
        # Modelled on kb/raw/live/2026-12-04_deathcape-kill-line-two-rows.txt:5-6 (one game line, two quoted rows).
        with open(os.path.join(cls.root, "kb", "raw", "q.txt"), "w", encoding="utf-8") as f:
            f.write('"You feel a surge of energy course through your "\n"fallen foe."\n')
        with open(os.path.join(cls.root, "src_new", "a.lua"), "w", encoding="utf-8") as f:
            f.write("-- x\nfunction hello()\nend\n")
        with open(os.path.join(cls.root, "docs.md"), "w", encoding="utf-8") as f:
            f.write("# Head\nsome text\n")

    @classmethod
    def tearDownClass(cls):
        cls.tmp.cleanup()

    def src(self, s, conf="READ"):
        return kc.check_source(s, conf, self.root, "w")


class Loader(unittest.TestCase):
    def test_load_returns_the_dict(self):
        d = kc.load(kc.p(kc.DATA))
        self.assertIn("records", d)
        self.assertIsInstance(d["about"], str)

    def test_schema_loads_and_has_no_unknown_keyword(self):
        self.assertEqual(kc.lint_schema(SCHEMA), [])


class Validator(unittest.TestCase):
    def errs(self, rec):
        return kc.validate(doc(rec), SCHEMA)

    def test_good_record_is_clean(self):
        self.assertEqual(self.errs(good()), [])

    def test_missing_required(self):
        r = good()
        del r["effect"]
        self.assertTrue(any("missing required 'effect'" in e for e in self.errs(r)))

    def test_wrong_type(self):
        self.assertTrue(any("expected type" in e for e in self.errs(good(name=5))))

    def test_bool_is_not_a_number_and_not_an_integer(self):
        self.assertTrue(self.errs(good(item_id=True)))
        r = good()
        r["uses"]["bash"]["rank"] = True
        self.assertTrue(self.errs(r))

    def test_integer_counts_as_number_and_type_list(self):
        self.assertEqual(self.errs(good(effect=fact(3))), [])
        self.assertEqual(self.errs(good(effect=fact(2.5))), [])
        self.assertEqual(self.errs(good(effect=fact(None))), [])
        self.assertTrue(self.errs(good(effect=fact([1]))))

    def test_integer_excludes_a_float(self):
        r = good()
        r["uses"]["bash"]["rank"] = 1.5
        self.assertTrue(self.errs(r))
        r["uses"]["bash"]["rank"] = 1.0   # JSON Schema: a float with no fraction is an integer
        self.assertEqual(self.errs(r), [])

    def test_a_pattern_end_is_the_end_of_the_string(self):
        # Python's '$' also matches before a final newline; JSON Schema's does not.
        self.assertTrue(any("does not match" in e for e in self.errs(good(key="abc\n"))))

    def test_the_lint_refuses_forms_the_validator_ignores(self):
        self.assertTrue(kc.lint_schema({"type": "array", "items": [{"type": "string"}]}))
        self.assertTrue(kc.lint_schema({"type": "object", "additionalProperties": {"type": "string"}}))
        self.assertTrue(kc.lint_schema({"type": "object", "additionalProperties": True}))
        self.assertEqual(kc.lint_schema({"type": "object", "additionalProperties": False}), [])

    def test_bad_enum(self):
        self.assertTrue(any("is not one of" in e for e in self.errs(good(kind="ring"))))

    def test_extra_property(self):
        self.assertTrue(any("extra property 'zzz'" in e for e in self.errs(good(zzz=1))))

    def test_bad_pattern(self):
        self.assertTrue(any("does not match" in e for e in self.errs(good(key="Bad Key"))))

    def test_minimum_and_min_length(self):
        r = good()
        r["uses"]["bash"]["rank"] = 0
        self.assertTrue(any("minimum" in e for e in self.errs(r)))
        self.assertTrue(any("shorter" in e for e in self.errs(good(effect=fact("x", src="abc")))))

    def test_bad_ref_target(self):
        schema = {"type": "object", "properties": {"a": {"$ref": "#/$defs/nope"}}}
        self.assertTrue(any("does not resolve" in e for e in kc.validate({"a": 1}, schema)))

    def test_unknown_keyword_is_an_error(self):
        schema = {"type": "object", "properties": {"a": {"type": "array", "minItems": 1}}}
        self.assertTrue(any("unknown schema keyword 'minItems'" in e for e in kc.validate({"a": [1]}, schema)))

    def test_annotation_keywords_are_not_errors(self):
        schema = {"$schema": "x", "$id": "y", "title": "t", "description": "d", "type": "object"}
        self.assertEqual(kc.validate({}, schema), [])

    def test_duplicate_key(self):
        errs = kc.duplicate_keys(doc(good("a"), good("b"), good("a")))
        self.assertEqual(len(errs), 1)
        self.assertIn("duplicate key 'a'", errs[0])
        self.assertEqual(kc.duplicate_keys(doc(good("a"), good("b"))), [])


class RealSchema(unittest.TestCase):
    def valid(self, d):
        return not list(jsonschema.Draft202012Validator(SCHEMA).iter_errors(d))

    def test_real_data_and_good_record_pass(self):
        self.assertTrue(self.valid(kc.load(kc.p(kc.DATA))))
        self.assertTrue(self.valid(doc(good())))

    def test_each_bad_record_fails_in_both(self):
        r_missing = good()
        del r_missing["effect"]
        bads = [r_missing, good(name=5), good(kind="ring"), good(zzz=1), good(key="Bad Key"), good(item_id=True)]
        for b in bads:
            self.assertFalse(self.valid(doc(b)), b)
            self.assertTrue(kc.validate(doc(b), SCHEMA), b)

    def test_the_schema_itself_is_valid(self):
        jsonschema.Draft202012Validator.check_schema(SCHEMA)

    def test_both_validators_agree_at_every_level(self):
        # Review 2026-12-07: record-level cases alone could not see a validator that skipped nested items or nested
        # 'required'. Each case below breaks one keyword at one level; both validators must give the same answer.
        def case(fn):
            r = good(depth="full", command=fact("X"), limits=[fact("l")],
                     code=[{"file": "src_new/a.lua", "anchor": "abc"}])
            r["lines"]["success"] = [{"text": "t", "source": "kb/raw/t.txt:1"}]
            r["uses"]["bash"].update({"settings": [{"name": "n", "value": 1, "first_setting": True}], "rank": 1,
                                      "hook": {"file": "src_new/a.lua", "anchor": "abc"}})
            fn(r)
            return doc(r)
        valid = {
            "the base record": lambda r: None,
            "rank 1.0": lambda r: r["uses"]["bash"].update(rank=1.0),
        }
        invalid = {
            "fact without source": lambda r: r["owned"].pop("source"),
            "fact with an extra property": lambda r: r["effect"].update(zz=1),
            "fact with a bad confidence": lambda r: r["effect"].update(confidence="SURE"),
            "limits element not a fact": lambda r: r["limits"].append("free text"),
            "limits fact without value": lambda r: r["limits"][0].pop("value"),
            "line without text": lambda r: r["lines"]["success"][0].pop("text"),
            "line with a bad whose": lambda r: r["lines"]["success"][0].update(whose="ME"),
            "lines without expire": lambda r: r["lines"].pop("expire"),
            "setting without first_setting": lambda r: r["uses"]["bash"]["settings"][0].pop("first_setting"),
            "use with a bad verdict": lambda r: r["uses"]["wade"].update(verdict="maybe"),
            "hook outside src_new": lambda r: r["uses"]["bash"]["hook"].update(file="docs/a.md"),
            "code ref without anchor": lambda r: r["code"][0].pop("anchor"),
            "cost with an unknown field": lambda r: r["cost"].update(gold=fact(1)),
            "rank zero": lambda r: r["uses"]["bash"].update(rank=0),
            "rank 1.5": lambda r: r["uses"]["bash"].update(rank=1.5),
            "conflict without #": lambda r: r.update(conflicts=["88"]),
        }
        for name, fn in list(valid.items()) + list(invalid.items()):
            d = case(fn)
            ours = not kc.validate(d, SCHEMA)
            self.assertEqual(self.valid(d), ours, name)
            self.assertEqual(ours, name in valid, name)


class Ldm(unittest.TestCase):
    SAMPLE = '''ldm.db = {
    ["Agith'tai"] = {
        name       = "Agith'tai",
        suit       = "Tsol'teth",
        collection = "Nemesis",
        joker      = "Ithin'urai",
        category   = "combat",
        tags       = {"combat"},
        short      = "Reflect Mentals 30s",
        long       = "Grants a defence that lasts 30s which has a chance to give focus\\n"..
                     "afflictions delivered to you.",
        max        = 3,
        rate       = 2,
    },
    ["Two Words"] = {
        name       = 'Two Words',
        suit       = "S",
        collection = "C",
        joker      = "",
        short      = "s",
        long       = "x \\"quoted\\" y",
        max        = 1,
        rate       = 0.5,
    },
}
ldm.suitCards = {}
'''

    def test_sample(self):
        d = kc.parse_ldm(self.SAMPLE)
        self.assertEqual(sorted(d), ["Agith'tai", "Two Words"])
        a = d["Agith'tai"]
        self.assertEqual(a["long"], "Grants a defence that lasts 30s which has a chance to give focus\n"
                                    "afflictions delivered to you.")
        self.assertEqual((a["max"], a["rate"], a["suit"], a["joker"]), (3, 2, "Tsol'teth", "Ithin'urai"))
        t = d["Two Words"]
        self.assertEqual((t["name"], t["long"], t["rate"], t["joker"]), ("Two Words", 'x "quoted" y', 0.5, ""))

    def test_card_key(self):
        self.assertEqual(kc.card_key("Two Words"), "two-words")
        self.assertEqual(kc.card_key("Agith'tai"), "agith'tai")

    def test_real_file_entry_count(self):
        text = kc.read_text(kc.p(*kc.LDM.split("/")))
        d = kc.parse_ldm(text)
        self.assertEqual(len(d), 111)
        # 112 lines match `max =`: the 111 entries and the field list in the header comment.
        self.assertEqual(len(__import__("re").findall(r"max *=", text)), 112)
        self.assertEqual([k for k, c in d.items() if c["max"] is None or c["rate"] is None or not c["suit"]], [])


class Sources(Fixture):
    def test_a_game_line_must_occur_in_its_raw_range(self):
        # Review 2026-12-07: a line's text was never compared with the rows it cites.
        line = lambda s, t: kc.check_source(s, None, self.root, "w", text=t)  # noqa: E731
        self.assertEqual(line("kb/raw/t.txt:2-3", "two three"), [])
        self.assertTrue(line("kb/raw/t.txt:2-3", "two four"))
        self.assertTrue(line("kb/raw/t.txt:1", "two"))
        self.assertEqual(line("kb/raw/q.txt:1-2", "You feel a surge of energy course through your fallen foe."), [])
        self.assertTrue(line("kb/raw/q.txt:1-2", "You feel a surge of energy course through your fallen friend."))

    def test_good_forms(self):
        self.assertEqual(self.src("kb/raw/t.txt"), [])
        self.assertEqual(self.src("kb/raw/t.txt:2"), [])
        self.assertEqual(self.src("kb/raw/t.txt:1-3"), [])
        self.assertEqual(self.src("docs.md"), [])
        self.assertEqual(self.src("docs.md::some text"), [])
        self.assertEqual(self.src("src_new/a.lua::function hello"), [])
        self.assertEqual(self.src("https://x.example/a", "WIKI"), [])
        self.assertEqual(self.src("TOLD: maintainer 2026-12-05", "TOLD"), [])
        self.assertEqual(self.src("none", "UNVERIFIED"), [])

    def test_missing_file(self):
        self.assertTrue(self.src("kb/raw/nope.txt"))

    def test_raw_line_past_eof(self):
        self.assertTrue(self.src("kb/raw/t.txt:4"))
        self.assertTrue(self.src("kb/raw/t.txt:2-9"))
        self.assertTrue(self.src("kb/raw/t.txt:3-2"))

    def test_line_number_on_non_raw_path(self):
        errs = self.src("src_new/a.lua:2")
        self.assertTrue(errs and "lines move" in errs[0])
        self.assertTrue(self.src("docs.md:1"))

    def test_missing_anchor(self):
        self.assertTrue(self.src("src_new/a.lua::function nothere"))

    def test_https_needs_wiki_but_a_line_object_accepts_any_https(self):
        self.assertTrue(self.src("https://x.example/a", "READ"))
        self.assertEqual(kc.check_source("https://x.example/a", None, self.root, "w"), [])

    def test_told_needs_told(self):
        self.assertTrue(self.src("TOLD: maintainer 2026-12-05", "READ"))

    def test_none_needs_unverified(self):
        self.assertTrue(self.src("none", "READ"))
        self.assertTrue(kc.check_source("none", None, self.root, "w"))

    def test_unrecognised_form(self):
        self.assertTrue(self.src("somewhere i read it"))

    def test_code_ref(self):
        ok = {"file": "src_new/a.lua", "anchor": "function hello"}
        self.assertEqual(kc.check_coderef(ok, self.root, "w"), [])
        self.assertTrue(kc.check_coderef({"file": "src_new/a.lua", "anchor": "function gone"}, self.root, "w"))
        self.assertTrue(kc.check_coderef({"file": "src_new/b.lua", "anchor": "x"}, self.root, "w"))
        self.assertTrue(kc.check_coderef({"file": "docs.md", "anchor": "Head"}, self.root, "w"))

    def test_check_sources_walks_facts_lines_hooks_and_code(self):
        bad = "kb/raw/nope.txt"
        r = good(effect=fact("x", bad, "READ"), cost={"mana": fact(1, bad, "READ")},
                 limits=[fact("x", bad, "READ")], code=[{"file": "src_new/a.lua", "anchor": "zzzz"}])
        r["lines"]["success"] = [{"text": "t", "source": bad}]
        r["uses"]["bash"]["hook"] = {"file": "src_new/a.lua", "anchor": "zzzz"}
        errs = kc.check_sources(doc(r), self.root)
        self.assertEqual(len(errs), 6, errs)
        self.assertEqual(kc.check_sources(doc(good()), self.root), [])

    def test_where_prints_the_current_line(self):
        r = good(code=[{"file": "src_new/a.lua", "anchor": "function hello"}])
        rows = kc.where_lines(doc(r), self.root)
        self.assertEqual(rows, ["abc  code  src_new/a.lua:2  function hello"])


class LdmCross(unittest.TestCase):
    LDM = {"Abc": {"max": 3, "rate": 2}}
    CONF = "| 5 | x |\n|  88 | y: cards Abc and Zzz |\n"

    def rec(self, **kw):
        return good(ldm_key="Abc", **kw)

    def errs(self, data, ldm=None, conf=None):
        return kc.cross_check_ldm(data, self.LDM if ldm is None else ldm, self.CONF if conf is None else conf)

    def test_clean(self):
        self.assertEqual(self.errs(doc(self.rec())), [])

    def test_missing_record(self):
        errs = self.errs(doc(), self.LDM)
        self.assertTrue(errs and "no record" in errs[0])

    def test_unknown_ldm_key(self):
        errs = self.errs(doc(good(ldm_key="Zzz")))
        self.assertTrue(any("not in ldm.db" in e for e in errs))

    def test_unknown_ldm_key_with_a_conflict_is_allowed_for_that_check(self):
        errs = self.errs(doc(good(ldm_key="Zzz", conflicts=["#88"])), {"Zzz2": {"max": 1, "rate": 1}})
        self.assertFalse(any("not in ldm.db" in e for e in errs))

    def test_an_unrelated_conflict_row_excuses_nothing(self):
        # Review 2026-12-07: any conflict used to excuse every disagreement of the record.
        errs = self.errs(doc(good(ldm_key="Zzz", conflicts=["#5"])), {"Zzz2": {"max": 1, "rate": 1}})
        self.assertTrue(any("not in ldm.db" in e for e in errs))
        r = self.rec(cost={"charges_max": fact(9, "none", "UNVERIFIED")}, conflicts=["#5"])
        self.assertTrue(any("charges_max" in e for e in self.errs(doc(r))))
        errs = self.errs(doc(good("nokey", conflicts=["#5"]), self.rec()))
        self.assertTrue(any("needs ldm_key" in e for e in errs))

    def test_two_records_cannot_share_an_ldm_key(self):
        errs = self.errs(doc(self.rec(), self.rec(key="abd")))
        self.assertTrue(any("both records have ldm_key 'Abc'" in e for e in errs))

    def test_charges_mismatch_needs_a_conflict(self):
        r = self.rec(cost={"charges_max": fact(4, "none", "UNVERIFIED")})
        self.assertTrue(any("charges_max" in e for e in self.errs(doc(r))))
        r = self.rec(cost={"regen_hours": fact(9, "none", "UNVERIFIED")})
        self.assertTrue(any("regen_hours" in e for e in self.errs(doc(r))))

    def test_mismatch_with_an_existing_conflict_is_ok(self):
        r = self.rec(cost={"charges_max": fact(4, "none", "UNVERIFIED")}, conflicts=["#88"])
        self.assertEqual(self.errs(doc(r)), [])

    def test_conflict_row_must_exist(self):
        r = self.rec(cost={"charges_max": fact(4, "none", "UNVERIFIED")}, conflicts=["#99"])
        errs = self.errs(doc(r))
        self.assertTrue(any("#99" in e for e in errs))
        # #8 must not match the row of #88
        errs = self.errs(doc(self.rec(conflicts=["#8"])))
        self.assertTrue(any("#8 " in e for e in errs))

    def test_a_boolean_is_not_a_number(self):
        r = self.rec(cost={"charges_max": fact(True, "none", "UNVERIFIED")})
        self.assertTrue(any("charges_max" in e for e in self.errs(doc(r), {"Abc": {"max": 1, "rate": 2}})))

    def test_equal_values_pass_across_int_float_string(self):
        r = self.rec(cost={"charges_max": fact(3.0, "none", "UNVERIFIED"), "regen_hours": fact("2", "none", "UNVERIFIED")})
        self.assertEqual(self.errs(doc(r)), [])


class Page(unittest.TestCase):
    def test_render_is_deterministic_and_ordered(self):
        a = good("b", suit="S", name="Bee")
        b = good("a", suit="S", name="Aye")
        t = good("z", kind="talisman", name="Zed")
        self.assertEqual(kc.render(doc(a, b, t)), kc.render(doc(t, b, a)))
        self.assertEqual(kc.render(doc(a, b, t)), kc.render(copy.deepcopy(doc(a, b, t))))

    def test_render_has_no_line_numbers_of_src_new(self):
        r = good(depth="full", code=[{"file": "src_new/a.lua", "anchor": "function hello"}])
        r["uses"]["bash"].update({"hook": {"file": "src_new/a.lua", "anchor": "function hello"}, "rank": 1,
                                  "status": "built", "verdict": "auto", "settings": [
                                      {"name": "n", "value": 3, "first_setting": True}]})
        page = kc.render(doc(r))
        self.assertIn("`src_new/a.lua` `function hello`", page)
        self.assertIn("n = 3 (first setting)", page)
        self.assertIn("UNCAPTURED", page)
        self.assertNotIn("a.lua:", page)

    def test_a_null_value_is_unknown_when_unverified_and_none_when_stated(self):
        r = good(cost={"balance": fact(None, "none", "UNVERIFIED"),
                       "cooldown": fact(None, "kb/raw/x.txt", "CONFIRMED (HELP)")})
        self.assertEqual(kc.cost_text(r), "bal unknown, cd none")

    def test_a_null_charge_count_or_regen_is_left_out(self):
        r = good(cost={"charges_max": fact(1, "none", "UNVERIFIED"), "regen_hours": fact(None, "none", "UNVERIFIED")})
        self.assertEqual(kc.cost_text(r), "1 charges")
        r = good(cost={"charges_max": fact(None, "none", "UNVERIFIED"), "regen_hours": fact(2, "none", "UNVERIFIED")})
        self.assertEqual(kc.cost_text(r), "2 h per charge")

    def test_the_real_page_is_current(self):
        data = kc.load(kc.p(kc.DATA))
        with open(kc.p(kc.PAGE), encoding="utf-8", newline="") as f:
            self.assertEqual(f.read(), kc.render(data))

    def test_the_real_data_passes_every_check(self):
        self.assertEqual(kc.all_errors(kc.load(kc.p(kc.DATA)), SCHEMA), [])


class StalePage(unittest.TestCase):
    """all_errors on a temp repository: the page must equal render()."""

    def test_missing_stale_and_current_page(self):
        with tempfile.TemporaryDirectory() as root:
            for rel in (kc.LDM, kc.CONFLICTS, kc.SCHEMA):
                dst = os.path.join(root, *rel.split("/")) if "/" in rel else os.path.join(root, *os.path.split(rel))
                os.makedirs(os.path.dirname(dst), exist_ok=True)
                with open(dst, "w", encoding="utf-8", newline="") as o:
                    o.write(kc.read_text(kc.p(*rel.split("/")) if "/" in rel else kc.p(rel)))
            os.makedirs(os.path.join(root, "kb", "items"), exist_ok=True)
            data = {"about": "a", "records": []}
            kc.seed(data)
            page = os.path.join(root, "kb", "items", "cards.md")
            errs = kc.all_errors(data, SCHEMA, root)
            self.assertEqual(len(errs), 1)
            self.assertIn("cards.md", errs[0])
            kc.write_text(page, kc.render(data))
            self.assertEqual(kc.all_errors(data, SCHEMA, root), [])
            kc.write_text(page, kc.render(data) + "edited" + chr(10))
            self.assertEqual(len(kc.all_errors(data, SCHEMA, root)), 1)


class SeedAndMerge(unittest.TestCase):
    def test_seed_adds_one_short_record_per_ldm_card_and_is_idempotent(self):
        data = {"about": "a", "records": []}
        n = kc.seed(data)
        self.assertEqual(n, 111)
        self.assertEqual(kc.validate(data, SCHEMA), [])
        self.assertEqual(kc.seed(data), 0)

    def test_merge_replaces_and_adds(self):
        data = doc(good("a"), good("b"))
        added, replaced = kc.merge(data, [good("a", name="New"), good("c")])
        self.assertEqual((added, replaced), (1, 1))
        self.assertEqual([r["key"] for r in data["records"]], ["a", "b", "c"])
        self.assertEqual(data["records"][0]["name"], "New")


if __name__ == "__main__":
    unittest.main()
