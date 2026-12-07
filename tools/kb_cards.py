#!/usr/bin/env python3
"""The card database: what each talisman and legend deck card does, what it costs, and when our systems use it.

The game facts about talismans and legend deck cards have ONE home: kb/items/cards.json. Other documents
(docs/legend-deck.md, kb/items/talisman*.md) point here. Every fact names its source and a confidence tag
(CLAUDE.md, rule 5: a timing says whose it is). A code reference is a file plus an anchor text, never a line
number: lines in src_new move with every edit. Only kb/raw citations carry line numbers (kb/raw never changes).

Files:
  kb/items/cards.json          the data (the source of truth; edit it, or `--merge` a batch of records)
  kb/items/cards.schema.json   the contract (a JSON Schema; this tool has its own small validator, CI has no jsonschema)
  kb/items/cards.md            GENERATED page: the top cards for bashing, what we own, every full record, the rest
  src_new/.../legend_deck/002_Legend_Deck_DB.lua   `ldm.db`: every card's text, max charges and recharge rate

The gate (`--check`, CI step `cards`): the data fits the schema; keys are unique; each source exists (a kb/raw
line range reaches no further than the file; an anchor occurs in its file; a URL is WIKI, TOLD is TOLD, `none` is
UNVERIFIED); each code anchor occurs in its src_new file; every ldm.db card has a record and each record's
ldm_key exists; a charge or recharge value that differs from ldm.db names a conflict; each `#N` is a row of
kb/CONFLICTS.md; the page equals what `render` makes of the data.

    python tools/kb_cards.py --check          exit 1 on any error
    python tools/kb_cards.py --write          write kb/items/cards.md (refuses when the data is invalid)
    python tools/kb_cards.py --where          every code reference: key  use  file:line  anchor (the CURRENT line)
    python tools/kb_cards.py --seed           add a `short` record for each ldm.db card that has none
    python tools/kb_cards.py --merge FILE     FILE is {"records": [...]}: replace by key, or add; validate; write
"""
import argparse
import json
import os
import re
import sys

sys.dont_write_bytecode = True
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA = os.path.join("kb", "items", "cards.json")
SCHEMA = os.path.join("kb", "items", "cards.schema.json")
PAGE = os.path.join("kb", "items", "cards.md")
CONFLICTS = os.path.join("kb", "CONFLICTS.md")
LDM = "src_new/scripts/levi_ataxia/levi/ataxia/legend_deck/002_Legend_Deck_DB.lua"

ANNOTATIONS = {"$schema", "$id", "title", "description"}
KNOWN = ANNOTATIONS | {"$defs", "$ref", "type", "required", "properties", "additionalProperties", "enum",
                       "items", "pattern", "minLength", "minimum"}
KEY_ORDER = ["key", "kind", "name", "ldm_key", "suit", "collection", "joker", "set", "keyword", "item_id", "depth",
             "owned", "charges_now", "effect", "command", "target", "cost", "duration", "limits", "lines", "uses",
             "code", "conflicts", "notes"]
COST_ORDER = ["balance", "equilibrium", "battlerage", "health", "mana", "willpower", "endurance", "charges_max",
              "regen_hours", "cooldown", "uses_total"]
COST_SHORT = {"balance": "bal", "equilibrium": "eq", "battlerage": "rage", "health": "hp", "mana": "mana",
              "willpower": "wp", "endurance": "end", "cooldown": "cd"}


def p(*parts, root=ROOT):
    return os.path.join(root, *parts)


def load(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def read_text(path):
    with open(path, encoding="utf-8", errors="replace") as f:
        return f.read()


# ---------------------------------------------------------------- the validator

def _type_ok(value, name):
    if name == "string":
        return isinstance(value, str)
    if name == "boolean":
        return isinstance(value, bool)
    if name == "null":
        return value is None
    if name == "integer":
        # As JSON Schema: 1.0 is an integer, 1.5 is not, and a boolean is never one.
        if isinstance(value, float):
            return value.is_integer()
        return isinstance(value, int) and not isinstance(value, bool)
    if name == "number":
        return isinstance(value, (int, float)) and not isinstance(value, bool)
    if name == "object":
        return isinstance(value, dict)
    if name == "array":
        return isinstance(value, list)
    raise ValueError("unknown type name %r" % name)


def lint_schema(node, where="#"):
    """Errors for a keyword that validate() does not implement, anywhere in the schema."""
    errs = []
    if not isinstance(node, dict):
        return ["%s: a schema must be an object" % where]
    for k in node:
        if k not in KNOWN:
            errs.append("%s: unknown schema keyword %r (the validator would ignore it)" % (where, k))
    for k, sub in node.get("properties", {}).items():
        errs += lint_schema(sub, "%s/properties/%s" % (where, k))
    for k, sub in node.get("$defs", {}).items():
        errs += lint_schema(sub, "%s/$defs/%s" % (where, k))
    # _check implements only these two forms; any other form would be ignored without a word.
    if "items" in node:
        if isinstance(node["items"], dict):
            errs += lint_schema(node["items"], where + "/items")
        else:
            errs.append("%s/items: only a schema object is implemented" % where)
    if "additionalProperties" in node and node["additionalProperties"] is not False:
        errs.append("%s/additionalProperties: only false is implemented" % where)
    return errs


def _pattern(pat):
    """A JSON Schema pattern is ECMA 262: a final '$' ends the string. In Python it also matches before a final newline."""
    if pat.endswith("$") and not pat.endswith("\\$"):
        return pat[:-1] + r"\Z"
    return pat


def _resolve(ref, root_schema):
    if not ref.startswith("#/"):
        return None
    node = root_schema
    for part in ref[2:].split("/"):
        if not isinstance(node, dict) or part not in node:
            return None
        node = node[part]
    return node


def _check(value, schema, root_schema, path, errs):
    if "$ref" in schema:
        target = _resolve(schema["$ref"], root_schema)
        if target is None:
            errs.append("%s: $ref %r does not resolve" % (path, schema["$ref"]))
        else:
            _check(value, target, root_schema, path, errs)
    if "type" in schema:
        names = schema["type"] if isinstance(schema["type"], list) else [schema["type"]]
        if not any(_type_ok(value, n) for n in names):
            errs.append("%s: expected type %s, got %s" % (path, "/".join(names), type(value).__name__))
            return
    if "enum" in schema and value not in schema["enum"]:
        errs.append("%s: %r is not one of %s" % (path, value, schema["enum"]))
    if isinstance(value, str):
        if "pattern" in schema and not re.search(_pattern(schema["pattern"]), value):
            errs.append("%s: %r does not match %s" % (path, value, schema["pattern"]))
        if "minLength" in schema and len(value) < schema["minLength"]:
            errs.append("%s: shorter than %d characters" % (path, schema["minLength"]))
    if "minimum" in schema and isinstance(value, (int, float)) and not isinstance(value, bool):
        if value < schema["minimum"]:
            errs.append("%s: %r is below the minimum %r" % (path, value, schema["minimum"]))
    if isinstance(value, dict):
        for r in schema.get("required", []):
            if r not in value:
                errs.append("%s: missing required %r" % (path, r))
        props = schema.get("properties", {})
        for k, v in value.items():
            if k in props:
                _check(v, props[k], root_schema, "%s.%s" % (path, k), errs)
            elif schema.get("additionalProperties") is False:
                errs.append("%s: extra property %r" % (path, k))
    if isinstance(value, list) and isinstance(schema.get("items"), dict):
        for i, v in enumerate(value):
            _check(v, schema["items"], root_schema, "%s[%d]" % (path, i), errs)


def validate(data, schema):
    errs = lint_schema(schema)
    _check(data, schema, schema, "$", errs)
    return errs


def duplicate_keys(data):
    seen, errs = set(), []
    for i, r in enumerate(data.get("records", [])):
        k = r.get("key") if isinstance(r, dict) else None
        if k in seen:
            errs.append("$.records[%d]: duplicate key %r" % (i, k))
        seen.add(k)
    return errs


# ---------------------------------------------------------------- ldm.db

_STR = re.compile(r'"((?:[^"\\]|\\.)*)"|\'((?:[^\'\\]|\\.)*)\'')
_ENTRY = re.compile(r'^[ \t]*\[(?:"((?:[^"\\]|\\.)*)"|\'((?:[^\'\\]|\\.)*)\')\]\s*=\s*\{', re.M)
_FIELD = re.compile(r'^[ \t]*(name|suit|collection|joker|category|short|long)\s*=\s*', re.M)
_NUM = re.compile(r'^[ \t]*(max|rate)\s*=\s*([0-9]+(?:\.[0-9]+)?)', re.M)
_ESC = {"n": "\n", "t": "\t"}


def _unescape(s):
    return re.sub(r"\\(.)", lambda m: _ESC.get(m.group(1), m.group(1)), s)


def _read_expr(text, pos):
    """A Lua string expression: literals joined by `..`."""
    out = []
    while True:
        m = _STR.match(text, pos)
        if not m:
            break
        out.append(_unescape(m.group(1) if m.group(1) is not None else m.group(2)))
        pos = m.end()
        ws = re.compile(r"\s*").match(text, pos)
        pos = ws.end()
        if text.startswith("..", pos):
            pos = re.compile(r"\s*").match(text, pos + 2).end()
            continue
        break
    return "".join(out)


def parse_ldm(text):
    start = text.find("ldm.db = {")
    if start >= 0:
        text = text[start + len("ldm.db = {"):]
    end = text.find("ldm.suitCards")
    if end >= 0:
        text = text[:end]
    ms = list(_ENTRY.finditer(text))
    out = {}
    for i, m in enumerate(ms):
        key = _unescape(m.group(1) if m.group(1) is not None else m.group(2))
        block = text[m.end(): ms[i + 1].start() if i + 1 < len(ms) else len(text)]
        rec = {f: "" for f in ("name", "suit", "collection", "joker", "category", "short", "long")}
        rec["max"] = None
        rec["rate"] = None
        for fm in _FIELD.finditer(block):
            rec[fm.group(1)] = _read_expr(block, fm.end())
        for nm in _NUM.finditer(block):
            v = float(nm.group(2))
            rec[nm.group(1)] = int(v) if v == int(v) else v
        out[key] = rec
    return out


def card_key(ldm_key):
    return ldm_key.lower().replace(" ", "-")


# ---------------------------------------------------------------- sources and code anchors

def check_source(src, conf, root, where, text=None):
    """Errors for one source string. conf is the fact's confidence, or None for a game line (a `line` object).

    text is a game line's own text: when its source is a kb/raw line range, the text must occur in that range, with
    white space made equal (the client can wrap one game line over two rows)."""
    if not isinstance(src, str):
        return ["%s: source is not a string" % where]
    if src == "none":
        if conf is None:
            return ["%s: a game line cannot have source 'none'" % where]
        return [] if conf == "UNVERIFIED" else ["%s: source 'none' needs confidence UNVERIFIED, not %s" % (where, conf)]
    if src.startswith("TOLD:"):
        return [] if conf in (None, "TOLD") else ["%s: a TOLD source needs confidence TOLD, not %s" % (where, conf)]
    if src.startswith("https://"):
        return [] if conf in (None, "WIKI") else ["%s: an https source needs confidence WIKI, not %s" % (where, conf)]
    anchor = lines = None
    path = src
    if "::" in src:
        path, anchor = src.split("::", 1)
    else:
        m = re.match(r"^(.*?):(\d+)(?:-(\d+))?$", src)
        if m:
            path = m.group(1)
            lines = (int(m.group(2)), int(m.group(3) or m.group(2)))
    if not re.match(r"^[A-Za-z0-9_./'()-]+\.[A-Za-z0-9]+$", path):
        return ["%s: unrecognised source form %r" % (where, src)]
    full = p(*path.split("/"), root=root)
    if not os.path.isfile(full):
        return ["%s: source file %s does not exist" % (where, path)]
    if lines is not None:
        if not path.startswith("kb/raw/"):
            return ["%s: a line number on %s: lines move; name an anchor with '::'" % (where, path)]
        rows = read_text(full).splitlines()
        n = len(rows)
        if lines[0] < 1 or lines[1] < lines[0] or lines[1] > n:
            return ["%s: lines %d-%d are outside %s (%d lines)" % (where, lines[0], lines[1], path, n)]
        if text is not None:
            # Some captures quote each buffer row ("...of your " / "fallen foe."): drop one enclosing pair per row.
            cut = [r.strip() for r in rows[lines[0] - 1:lines[1]]]
            cut = [r[1:-1] if len(r) >= 2 and r[0] == r[-1] == '"' else r for r in cut]
            got = " ".join(" ".join(cut).split())
            if " ".join(text.split()) not in got:
                return ["%s: the line's text does not occur in %s:%d-%d" % (where, path, lines[0], lines[1])]
    if anchor is not None and anchor not in read_text(full):
        return ["%s: anchor %r does not occur in %s" % (where, anchor, path)]
    return []


def check_coderef(ref, root, where):
    f = ref.get("file", "")
    if not f.startswith("src_new/"):
        return ["%s: code file %r is not under src_new/" % (where, f)]
    full = p(*f.split("/"), root=root)
    if not os.path.isfile(full):
        return ["%s: code file %s does not exist" % (where, f)]
    if ref.get("anchor", "") not in read_text(full):
        return ["%s: anchor %r does not occur in %s" % (where, ref.get("anchor"), f)]
    return []


def walk(data):
    """Yield (where, 'fact'|'line'|'code', object, record) for every fact, game line and code reference."""
    for rec in data.get("records", []):
        k = rec.get("key", "?")
        for f in ("owned", "charges_now", "effect", "command", "target", "duration"):
            if isinstance(rec.get(f), dict):
                yield "%s.%s" % (k, f), "fact", rec[f], rec
        for c, f in (rec.get("cost") or {}).items():
            if isinstance(f, dict):
                yield "%s.cost.%s" % (k, c), "fact", f, rec
        for i, f in enumerate(rec.get("limits") or []):
            yield "%s.limits[%d]" % (k, i), "fact", f, rec
        for kind, arr in (rec.get("lines") or {}).items():
            for i, ln in enumerate(arr):
                yield "%s.lines.%s[%d]" % (k, kind, i), "line", ln, rec
        for u, use in (rec.get("uses") or {}).items():
            if isinstance(use, dict) and isinstance(use.get("hook"), dict):
                yield "%s.uses.%s.hook" % (k, u), "code", use["hook"], rec
        for i, ref in enumerate(rec.get("code") or []):
            yield "%s.code[%d]" % (k, i), "code", ref, rec


def check_sources(data, root=ROOT):
    errs = []
    for where, kind, obj, _rec in walk(data):
        if kind == "fact":
            errs += check_source(obj.get("source"), obj.get("confidence"), root, where)
        elif kind == "line":
            errs += check_source(obj.get("source"), None, root, where, text=obj.get("text", ""))
        else:
            errs += check_coderef(obj, root, where)
    return errs


def where_lines(data, root=ROOT):
    rows = []
    for where, kind, obj, rec in walk(data):
        if kind != "code":
            continue
        use = where.split(".", 1)[1]
        use = "hook:" + use.split(".")[1] if use.startswith("uses.") else "code"
        full = p(*obj["file"].split("/"), root=root)
        line = "?"
        if os.path.isfile(full):
            text = read_text(full)
            i = text.find(obj["anchor"])
            if i >= 0:
                line = str(text.count("\n", 0, i) + 1)
        rows.append("%s  %s  %s:%s  %s" % (rec["key"], use, obj["file"], line, obj["anchor"]))
    return rows


# ---------------------------------------------------------------- ldm cross-check

def _num(v):
    if isinstance(v, bool):
        return None
    if isinstance(v, (int, float)):
        return float(v)
    try:
        return float(v)
    except (TypeError, ValueError):
        return None


def _norm(s):
    return re.sub(r"[^a-z0-9]", "", (s or "").lower())


def _conflict_row(n, conflicts_text):
    m = re.search(r"^\| *%s *\|.*$" % re.escape(n), conflicts_text, re.M)
    return m.group(0) if m else None


def _a_conflict_names_the_card(r, conflicts_text):
    """True when one of the record's conflict rows names this card (by its ldm key or its key, case, space and
    punctuation ignored). An unrelated row must not excuse a disagreement with ldm.db."""
    names = {x for x in (_norm(r.get("ldm_key")), _norm(r.get("key"))) if x}
    for c in r.get("conflicts") or []:
        row = _conflict_row(c.lstrip("#"), conflicts_text)
        if row and any(n in _norm(row) for n in names):
            return True
    return False


def cross_check_ldm(data, ldm, conflicts_text):
    errs = []
    recs = data.get("records", [])
    have = {}
    for r in recs:
        if r.get("kind") == "legend_card" and r.get("ldm_key"):
            lk = r["ldm_key"]
            if lk in have:
                errs.append("%s and %s: both records have ldm_key %r" % (have[lk].get("key"), r.get("key"), lk))
            have[lk] = r
    for r in recs:
        if r.get("kind") == "legend_card":
            lk = r.get("ldm_key")
            named = _a_conflict_names_the_card(r, conflicts_text)
            if not lk:
                if not named:
                    errs.append("%s: a legend_card record needs ldm_key, or a conflict row that names the card"
                                % r.get("key"))
            elif lk not in ldm and not named:
                errs.append("%s: ldm_key %r is not in ldm.db and no conflict row names the card" % (r.get("key"), lk))
            elif lk in ldm:
                cost = r.get("cost") or {}
                for field, src in (("charges_max", "max"), ("regen_hours", "rate")):
                    f = cost.get(field)
                    if isinstance(f, dict) and _num(f.get("value")) != _num(ldm[lk][src]) and not named:
                        errs.append("%s: cost.%s %r differs from ldm.db %s %r: name a conflict row that names the card"
                                    % (r["key"], field, f.get("value"), src, ldm[lk][src]))
        for c in r.get("conflicts") or []:
            n = c.lstrip("#")
            if not re.search(r"^\| *%s *\|" % re.escape(n), conflicts_text, re.M):
                errs.append("%s: conflict %s is not a row of kb/CONFLICTS.md" % (r.get("key"), c))
    for lk in sorted(ldm):
        if lk not in have:
            errs.append("ldm.db card %r has no record (run --seed)" % lk)
    return errs


# ---------------------------------------------------------------- rendering

def cell(s, limit=None):
    s = " ".join(str(s).split()).replace("|", "\\|")
    if limit and len(s) > limit:
        s = s[: limit - 3].rstrip() + "..."
    return s


def fmt_value(f):
    v = f.get("value")
    # A null value is "not known" when the fact is UNVERIFIED, and "none" when its source states no value.
    if v is None:
        s = "unknown" if f.get("confidence") == "UNVERIFIED" else "none"
    else:
        s = str(v)
    if f.get("unit"):
        s += " " + f["unit"]
    return s


def fmt_fact(f):
    parts = [fmt_value(f)]
    if f.get("whose"):
        parts.append("(%s%s)" % (f["whose"], ": " + f["who"] if f.get("who") else ""))
    s = " ".join(parts) + "; " + f.get("confidence", "?") + "; source: " + f.get("source", "?")
    if f.get("note"):
        s += "; " + f["note"]
    return s


def cost_text(rec):
    cost = rec.get("cost") or {}
    out = []
    for k in COST_ORDER:
        f = cost.get(k)
        if not isinstance(f, dict) or k in ("charges_max", "regen_hours", "uses_total"):
            continue
        s = "%s %s" % (COST_SHORT[k], fmt_value(f))
        if f.get("whose"):
            s += " (%s)" % f["whose"]
        out.append(s)
    cm, rh = cost.get("charges_max"), cost.get("regen_hours")
    # A fact whose value is null (not known) is left out, not printed as "None".
    cm = cm if isinstance(cm, dict) and cm.get("value") is not None else None
    rh = rh if isinstance(rh, dict) and rh.get("value") is not None else None
    if cm and rh:
        out.append("%s charges / %s h" % (cm.get("value"), rh.get("value")))
    elif cm:
        out.append("%s charges" % cm.get("value"))
    elif rh:
        out.append("%s h per charge" % rh.get("value"))
    if cost.get("uses_total"):
        out.append("%s uses" % cost["uses_total"].get("value"))
    return ", ".join(out) or "none stated"


def sort_records(records):
    return sorted(records, key=lambda r: (0 if r.get("kind") == "talisman" else 1,
                                          "" if r.get("kind") == "talisman" else r.get("suit", ""), r.get("key", "")))


def order_record(r):
    out = {k: r[k] for k in KEY_ORDER if k in r}
    out.update({k: v for k, v in r.items() if k not in out})
    return out


def dumps(data):
    d = {"about": data.get("about", ""), "records": [order_record(r) for r in data.get("records", [])]}
    return json.dumps(d, indent=1, ensure_ascii=False) + "\n"


def _block(rec):
    L = []
    L.append("### %s (`%s`)" % (rec["name"], rec["key"]))
    L.append("")
    head = ["kind: " + rec["kind"]]
    for k in ("suit", "collection", "joker", "set", "keyword", "ldm_key"):
        if rec.get(k):
            head.append("%s: %s" % (k, rec[k]))
    if rec.get("item_id") is not None:
        head.append("item id: %s" % rec["item_id"])
    L.append("- " + "; ".join(head))
    for label, k in (("Owned", "owned"), ("Charges now", "charges_now"), ("Effect", "effect"),
                     ("Command", "command"), ("Target", "target"), ("Duration", "duration")):
        if isinstance(rec.get(k), dict):
            L.append("- %s: %s" % (label, fmt_fact(rec[k])))
    cost = rec.get("cost") or {}
    if cost:
        L.append("- Cost:")
        for k in COST_ORDER:
            if isinstance(cost.get(k), dict):
                L.append("  - %s: %s" % (k, fmt_fact(cost[k])))
    if rec.get("limits"):
        L.append("- Limits:")
        for f in rec["limits"]:
            L.append("  - " + fmt_fact(f))
    L.append("- Game lines:")
    for kind in ("success", "refusal", "cooldown", "expire"):
        arr = (rec.get("lines") or {}).get(kind, [])
        if not arr:
            L.append("  - %s: UNCAPTURED" % kind)
            continue
        L.append("  - %s:" % kind)
        for ln in arr:
            w = " (%s)" % ln["whose"] if ln.get("whose") else ""
            L.append("    - `%s`%s; source: %s" % (ln["text"], w, ln["source"]))
    L.append("- Uses:")
    for u in ("bash", "wade", "pvp"):
        use = rec["uses"][u]
        s = "  - **%s**: %s, %s. When: %s" % (u, use["verdict"], use["status"], use["when"])
        if use.get("why"):
            s += " Why: " + use["why"]
        L.append(s)
        if use.get("rank") is not None:
            L.append("    - bashing rank: %s" % use["rank"])
        if use.get("hook"):
            h = use["hook"]
            L.append("    - hook: `%s` `%s`%s" % (h["file"], h["anchor"], " - " + h["what"] if h.get("what") else ""))
        for st in use.get("settings") or []:
            s = "    - setting %s = %s%s" % (st["name"], st["value"], " (first setting)" if st["first_setting"] else "")
            if st.get("why"):
                s += ": " + st["why"]
            L.append(s)
        if use.get("user_rule"):
            L.append("    - user rule: " + use["user_rule"])
    if rec.get("code"):
        L.append("- Code:")
        for c in rec["code"]:
            L.append("  - `%s` `%s`%s" % (c["file"], c["anchor"], " - " + c["what"] if c.get("what") else ""))
    if rec.get("conflicts"):
        L.append("- Conflicts: " + ", ".join(rec["conflicts"]) + " (kb/CONFLICTS.md)")
    if rec.get("notes"):
        L.append("- Notes: " + rec["notes"])
    L.append("")
    return L


def render(data):
    recs = sort_records(data.get("records", []))
    full = [r for r in recs if r.get("depth") == "full"]
    short = [r for r in recs if r.get("depth") != "full"]
    L = ["---", "topic: cards", "confidence: mixed (tagged per claim)", "sources:", "  - kb/items/cards.json",
         "last_verified: generated by tools/kb_cards.py", "---", "", "# Talismans and legend deck cards", "",
         "GENERATED by tools/kb_cards.py from cards.json. Do not edit; edit the JSON and run `--write`.", ""]
    if data.get("about"):
        L += [data["about"], ""]
    L += ["## Bashing: the top cards and why", ""]
    ranked = sorted((r for r in recs if (r["uses"]["bash"].get("rank") is not None)),
                    key=lambda r: (r["uses"]["bash"]["rank"], r["key"]))
    if ranked:
        L += ["| Rank | Card | Kind | Gain | Cost | Rule | Status |", "|---|---|---|---|---|---|---|"]
        for r in ranked:
            b = r["uses"]["bash"]
            L.append("| %s | %s | %s | %s | %s | %s | %s |" % (
                b["rank"], cell(r["name"]), r["kind"], cell(b.get("why", "")), cell(cost_text(r)),
                cell(b["when"]), b["status"]))
    else:
        L.append("No card is ranked yet.")
    L += ["", "## What we own", ""]
    owned = [r for r in recs if r["owned"].get("value") == "yes"]
    if owned:
        L += ["| Card | Kind | Charges now | Effect |", "|---|---|---|---|"]
        for r in owned:
            cn = fmt_value(r["charges_now"]) if isinstance(r.get("charges_now"), dict) else ""
            L.append("| %s | %s | %s | %s |" % (cell(r["name"]), r["kind"], cell(cn), cell(r["effect"]["value"], 140)))
    else:
        L.append("None recorded as owned.")
    L += ["", "## Talismans", ""]
    tal = [r for r in full if r["kind"] == "talisman"]
    for r in tal:
        L += _block(r)
    if not tal:
        L += ["None researched yet.", ""]
    L += ["## Legend deck cards (full records)", ""]
    cards = [r for r in full if r["kind"] == "legend_card"]
    for r in cards:
        L += _block(r)
    if not cards:
        L += ["None researched yet.", ""]
    L += ["## The other cards (from ldm.db, not researched)", ""]
    if short:
        L += ["| Card | Suit or set | Effect | Charges | Regen (h) |", "|---|---|---|---|---|"]
        for r in short:
            cost = r.get("cost") or {}
            ch = cost.get("charges_max", {}).get("value", "")
            rg = cost.get("regen_hours", {}).get("value", "")
            L.append("| %s | %s | %s | %s | %s |" % (cell(r["name"]), cell(r.get("suit") or r.get("set") or ""),
                                                     cell(r["effect"]["value"]), ch, rg))
    else:
        L.append("None.")
    L.append("")
    return "\n".join(L)


# ---------------------------------------------------------------- seed, merge, check

def seed_record(lk, c):
    src = LDM + '::["%s"]' % lk
    effect = re.sub(r"\s*\n\s*", " ", c["long"]).strip() or c["short"]

    def f(v, unit=None):
        d = {"value": v}
        if unit:
            d["unit"] = unit
        d.update({"source": src, "confidence": "READ", "whose": "BASE"})
        return d
    empty = {"success": [], "refusal": [], "cooldown": [], "expire": []}
    use = lambda: {"verdict": "unknown", "when": "Not researched.", "status": "none"}  # noqa: E731
    rec = {"key": card_key(lk), "kind": "legend_card", "name": c["name"] or lk, "ldm_key": lk, "suit": c["suit"],
           "collection": c["collection"], "joker": c["joker"], "depth": "short",
           "owned": {"value": "unknown", "source": "none", "confidence": "UNVERIFIED"},
           "effect": {"value": effect, "source": src, "confidence": "READ"},
           "cost": {}, "lines": empty, "uses": {"bash": use(), "wade": use(), "pvp": use()}}
    if c["max"] is not None:
        rec["cost"]["charges_max"] = f(c["max"])
    if c["rate"] is not None:
        rec["cost"]["regen_hours"] = f(c["rate"], "h per charge")
    return rec


def seed(data, root=ROOT):
    ldm = parse_ldm(read_text(p(*LDM.split("/"), root=root)))
    have = {r.get("ldm_key") for r in data["records"]}
    added = 0
    for lk in sorted(ldm):
        if lk not in have:
            data["records"].append(seed_record(lk, ldm[lk]))
            added += 1
    data["records"] = sort_records(data["records"])
    return added


def merge(data, new):
    idx = {r["key"]: i for i, r in enumerate(data["records"])}
    added = replaced = 0
    for r in new:
        if r["key"] in idx:
            data["records"][idx[r["key"]]] = r
            replaced += 1
        else:
            data["records"].append(r)
            idx[r["key"]] = len(data["records"]) - 1
            added += 1
    data["records"] = sort_records(data["records"])
    return added, replaced


def all_errors(data, schema, root=ROOT, check_page=True):
    errs = validate(data, schema) + duplicate_keys(data)
    if errs:
        return errs
    errs += check_sources(data, root)
    ldm = parse_ldm(read_text(p(*LDM.split("/"), root=root)))
    errs += cross_check_ldm(data, ldm, read_text(p(CONFLICTS, root=root)))
    if check_page and not errs:
        page = p(PAGE, root=root)
        cur = None
        if os.path.isfile(page):
            with open(page, encoding="utf-8", newline="") as fh:
                cur = fh.read()
        if cur != render(data):
            errs.append("kb/items/cards.md is not what render() makes of cards.json: run --write")
    return errs


def write_text(path, text):
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--check", action="store_true", help="exit 1 on any error")
    ap.add_argument("--write", action="store_true", help="write kb/items/cards.md")
    ap.add_argument("--where", action="store_true", help="print every code reference with its current line")
    ap.add_argument("--seed", action="store_true", help="add a short record for each ldm.db card without one")
    ap.add_argument("--merge", metavar="FILE", help="replace or add the records of FILE")
    a = ap.parse_args()
    data = load(p(DATA))
    schema = load(p(SCHEMA))
    if a.seed:
        n = seed(data)
        errs = validate(data, schema) + duplicate_keys(data)
        if errs:
            print("\n".join(errs))
            return 1
        write_text(p(DATA), dumps(data))
        print("seeded %d records" % n)
    elif a.merge:
        added, replaced = merge(data, load(a.merge)["records"])
        errs = validate(data, schema) + duplicate_keys(data)
        if errs:
            print("\n".join(errs))
            return 1
        write_text(p(DATA), dumps(data))
        print("merged: %d added, %d replaced" % (added, replaced))
    elif a.write:
        errs = all_errors(data, schema, check_page=False)
        if errs:
            print("\n".join(errs))
            print("cards: NOT WRITTEN (%d errors)" % len(errs))
            return 1
        write_text(p(PAGE), render(data))
        print("wrote " + PAGE)
    elif a.where:
        print("\n".join(where_lines(data)))
    else:
        errs = all_errors(data, schema)
        recs = data["records"]
        if errs:
            print("\n".join(errs))
            print("cards: %d errors" % len(errs))
            return 1
        print("cards: OK (%d records, %d full, %d owned)" % (
            len(recs), sum(1 for r in recs if r["depth"] == "full"),
            sum(1 for r in recs if r["owned"].get("value") == "yes")))
    return 0


if __name__ == "__main__":
    sys.exit(main())
