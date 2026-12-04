#!/usr/bin/env python3
"""Every script of the package loads without an error, in the order of the package, in an empty profile, and each
function has one owner. The code in the text of a timer compiles.

    python tools/check_load.py            # CI
    python tools/check_load.py --order    # print the scripts in the order in which Mudlet runs them

Why. Mudlet runs each script once, from top to bottom, when the package is installed and at each start of Mudlet. At that
moment nobody is logged in: no GMCP data, no settings, nothing that the login function makes. A script that reads such a
thing at its top level raises an error, and Mudlet skips the REST of that script. Nine scripts did this until v4.7.590, some
of them for years: the player saw the errors at the install, and the room items window, the pentagram check of the
Apostate and the command lines of the chat tabs did not work. The Lua tests load one file at a time, after they made what
the file needs, so they cannot see it.

No old script beside its successor. Mudlet (read in its source, and seen in 5.1.1: `.claude/AGENTS.md`) reads `isActive`
only for the top item of the package. Below it, `isActive: 'no'` stops the event handlers of a script and not its code.
Until v4.7.591 the switched-off `CC_Shikudo_Offense_ALL` replaced 28 functions of the new Shikudo offense in this way, and
`sk`, `zz` and `xx` ran the old one for months. So a switched-off script is an error here: delete it, git keeps it.
An ACTIVE script does the same when it defines a function that another script already has; the later one wins, and nobody
sees it. Two systems were dead in this way (the legend deck, the crowd skills of the bard basher). So that is an error too:
one function, one script.

How. The scripts come from the converter's own tree (tools/convert_to_muddler.py), with the scripts of the groups. They run
in one Lua 5.1 state with the mock of the test suite. A Mudlet function that the mock does not have does nothing. A name of
OURS that is not there yet is nil, as in Mudlet.

The text of a timer (2026-12-03). Mudlet compiles `tempTimer(2, [[code]])` when the timer fires, so a fault in that text loads without an
error and does nothing but raise one later. Two shipped timers were like that; KNOWN_TIMERS names them.

It cannot see an error that needs a real window, a saved file or a value that Mudlet returns. For those:
tools/mudlet_install_test.py, by hand.

Exit status: 0 = clean, 1 = an error, a switched-off script or a replaced function, 2 = NOT RUN (no lupa, no yaml, or no scripts were found).
"""
import contextlib
import io
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HERE = os.path.join(ROOT, "tools")
MOCK = os.path.join(ROOT, "src_new", "tests", "mock_mudlet.lua")
sys.path.insert(0, HERE)

# Mudlet's tables. Each field is a function that returns such a table again, so a window can be built at load.
TABLES = "Geyser Adjustable db rex lfs yajl utf8 luasql".split()

PRELUDE = r"""
function check_load_anything()
  return setmetatable({}, {
    __index = function(t, k) local v = check_load_anything() rawset(t, k, v) return v end,
    __call = function() return check_load_anything() end,
    __concat = function() return "" end,
    __tostring = function() return "" end,
  })
end
"""


# Compares the functions that can be reached from _G, after each script, with those before it.
OWNERS = r"""
do
  local skip, owner = {}, {}
  for _, v in pairs(package.loaded) do if type(v) == "table" and v ~= _G then skip[v] = true end end
  for v in pairs(check_load_tables) do skip[v] = true end
  local function source(f) return debug.getinfo(f, "S").source end
  function check_load_owners()
    local out, seen = {}, {}
    local function walk(t, path, depth)
      if seen[t] or skip[t] or depth > 3 then return end
      seen[t] = true
      for k, v in pairs(t) do
        if type(k) == "string" then
          local name = path .. k
          if type(v) == "function" then
            local old = owner[name]
            if old and old ~= v and source(old) ~= source(v) and source(old):sub(1, 1) == "=" and source(old) ~= "=[C]" then
              out[#out + 1] = name .. "\t" .. source(old):sub(2)
            end
            owner[name] = v
          elseif type(v) == "table" then
            walk(v, name .. ".", depth + 1)
          end
        end
      end
    end
    walk(_G, "", 0)
    table.sort(out)
    return table.concat(out, "\n")
  end
end
"""


def not_run(why):
    print("NOT RUN: check_load: %s" % why, file=sys.stderr)
    sys.exit(2)


def scripts(src=os.path.join(ROOT, "src_new")):
    """[(name, Lua code, switched off?)] in the order in which Mudlet runs them: an item, then its children."""
    try:
        from convert_to_muddler import MuddlerConverter
    except ImportError as err:
        not_run(str(err))
    conv = MuddlerConverter(src, os.path.join(ROOT, "muddler_project"), dry_run=True)
    with contextlib.redirect_stdout(io.StringIO()):
        items = conv._read_lua_files("scripts")
        names = conv._build_name_map("scripts", items)
        tree = conv._build_muddler_tree("scripts", items, names)
    paths = {safe: os.path.relpath(path, ROOT).replace("\\", "/") for path, safe in names.items()}
    out = []

    def walk(nodes, on):
        for node in nodes:
            live = on and node.get("isActive", "yes") == "yes"
            code = node.get("_lua_code") or node.get("script")
            if code and code.strip():
                out.append((paths.get(node.get("_safe_name"), "group " + node["name"]), code, not live))
            walk(node.get("children", []), live)

    walk(tree, True)
    return out


def load(rows):
    """What goes wrong when all of them run in one new Lua state: [(name, error)] of the scripts that raise an error, and
    [(name, function, name of the script that had it)] of the scripts that replace a function of another one."""
    from check_orphans import MUDLET_API
    from run_lua_tests import make_runtime
    lua = make_runtime()
    with open(MOCK, encoding="utf-8") as f:
        lua.execute(f.read())
    lua.execute(PRELUDE)
    missing = lua.eval("function(n) if _G[n] == nil then _G[n] = function() end end end")
    for name in sorted(MUDLET_API):
        missing(name)
    lua.execute("check_load_tables = {}")
    table = lua.eval("function(n) _G[n] = check_load_anything() check_load_tables[_G[n]] = true end")
    for name in TABLES:
        table(name)
    lua.execute(OWNERS)
    owners = lua.globals().check_load_owners
    owners()
    run = lua.eval("""function(code, name)
      local f, err = loadstring(code, "=" .. name)
      if not f then return err end
      local ok, why = pcall(f)
      if not ok then return tostring(why) end
    end""")
    bad, replaced = [], []
    for name, code, _ in rows:
        err = run(code, name)
        if err:
            bad.append((name, err))
        replaced += [(name, *row.split("\t")) for row in owners().split("\n") if row]
    return bad, replaced


# A timer whose code is one literal: the delay, then the text, then the end of the arguments. Not read: a text that is put together with `..` or that
# stands in another long string, a delay with an index or with a call inside a call, `permTimer`, and the inline scripts of `_groups.yaml`.
TIMER = re.compile(r"""\btempTimer\s*\((?:[^"'\[\]()\n]|\([^()"'\n]*\))*,\s*(\[(=*)\[(?:(?!\]=*\]).)*\]\2\]|"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*')\s*[,)]""", re.S)

# Timers whose text did not compile when the check was written: file below src_new -> (how many, what does not happen). One more fails.
KNOWN_TIMERS = {
    "scripts/levi_ataxia/levi/ataxia/004_Aff_gains_losses.lua": (1, "open: no restoration to the legs 2 s after internal bleeding (the box shows)"),
    "triggers/levi_ataxia/for_levi/leviticus/mining/004_Prospect_General.lua": (1, "open: no reminder an hour after a prospect"),
}
COMMENT = re.compile(r"--\[(=*)\[.*?\]\1\]", re.S)


def timer_texts(src=os.path.join(ROOT, "src_new")):
    """[(file below src_new, line, the text as Lua reads it)] of each timer with a literal text. A switched-off item counts too: code can switch it on."""
    from lupa import lua51
    literal = lua51.LuaRuntime().eval
    found = []
    for folder, _, files in os.walk(src):
        for name in sorted(files):
            path = os.path.join(folder, name)
            rel = os.path.relpath(path, src).replace(os.sep, "/")
            if not name.endswith(".lua") or rel.startswith("tests/"):
                continue
            with open(path, encoding="utf-8", errors="replace") as fh:
                text = COMMENT.sub(lambda m: "\n" * m.group(0).count("\n"), fh.read())
            for m in TIMER.finditer(text):
                if "--" not in text[text.rfind("\n", 0, m.start()) + 1:m.start()]:
                    found.append((rel, text.count("\n", 0, m.start()) + 1, literal(m.group(1))))
    return found


def broken_timers(texts):
    """[(file, line, Lua's message)] for each text that does not compile."""
    from lupa import lua51
    compile_text = lua51.LuaRuntime(unpack_returned_tuples=True).eval("function(s) local f, e = loadstring(s, '=timer') return e end")
    return [(rel, line, err) for rel, line, text in texts for err in [compile_text(text)] if err]


def report_timers(texts):
    """Prints the new broken timers and the stale rows of KNOWN_TIMERS. Returns 1 for any of them."""
    broken = broken_timers(texts)
    count = {}
    for rel, _, _ in broken:
        count[rel] = count.get(rel, 0) + 1
    new = [row for row in broken if count[row[0]] > KNOWN_TIMERS.get(row[0], (0, ""))[0]]
    stale = sorted(rel for rel, (known, _) in KNOWN_TIMERS.items() if count.get(rel, 0) < known)
    for rel, line, err in new:
        print("src_new/%s:%d\n    the text of this timer is no Lua code: %s" % (rel, line, err))
    for rel in stale:
        print("KNOWN_TIMERS in tools/check_load.py lists more faults in %s than there are: correct the number or remove the row." % rel)
    return 1 if new or stale else 0


def main(argv=None):
    argv = sys.argv[1:] if argv is None else argv
    rows = scripts()
    if not rows:
        not_run("no scripts found below src_new/scripts")
    if argv == ["--order"]:
        for name, _, off in rows:
            print(name + ("   (switched off)" if off else ""))
        return 0
    if argv:
        print(__doc__)
        return 2
    off = [name for name, _, off in rows if off]
    bad, replaced = load(rows)
    for name, err in bad:
        print("%s\n    %s" % (name, err))
    if bad:
        print("\ncheck_load: %d of %d script(s) raise an error when the package loads; Mudlet skips the rest of each one."
              % (len(bad), len(rows)))
        print("Nobody is logged in at that moment. Move the code into a function, or make what it reads first (X = X or {}).")
    for name in off:
        print("%s\n    is switched off" % name)
    if off:
        print("\ncheck_load: %d script(s) are switched off (isActive: 'no', or a group above is). Mudlet runs their code all the"
              " same.\nDelete an old script; git keeps it." % len(off))
    for name, function, first in replaced:
        print("%s\n    replaces %s of %s" % (name, function, first))
    if replaced:
        print("\ncheck_load: %d function(s) have two owners, and the later script wins. Delete the old one, or rename one."
              % len(replaced))
    texts = timer_texts()
    if not texts:
        not_run("no timer with a literal text found below src_new")
    if report_timers(texts) or bad or off or replaced:
        return 1
    known = sum(count for count, _ in KNOWN_TIMERS.values())
    print("check_load: OK -- %d scripts load in the order of the package; none is switched off, and each function has one owner; "
          "the text of %d timers compiles (%d known faults)" % (len(rows), len(texts) - known, known))
    return 0


if __name__ == "__main__":
    sys.exit(main())
