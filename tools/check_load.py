#!/usr/bin/env python3
"""Every script of the package loads without an error, in the order of the package, in an empty profile.

    python tools/check_load.py            # CI
    python tools/check_load.py --order    # print the scripts in the order in which Mudlet runs them

Why. Mudlet runs each script once, from top to bottom, when the package is installed and at each start of Mudlet. At that
moment nobody is logged in: no GMCP data, no settings, nothing that the login function makes. A script that reads such a
thing at its top level raises an error, and Mudlet skips the REST of that script. Nine scripts did this until v4.7.590, some
of them for years: the player saw the errors at the install, and the room items window, the pentagram check of the
Apostate and the command lines of the chat tabs did not work. The Lua tests load one file at a time, after they made what
the file needs, so they cannot see it.

A switched-off script runs too. Mudlet (read in its source, and seen in 5.1.1: `.claude/AGENTS.md`) reads `isActive` only for
the top item of the package. Below it, `isActive: 'no'` stops the event handlers of a script and not its code. So this
check loads them all.

How. The scripts come from the converter's own tree (tools/convert_to_muddler.py), with the scripts of the groups. They run
in one Lua 5.1 state with the mock of the test suite. A Mudlet function that the mock does not have does nothing. A name of
OURS that is not there yet is nil, as in Mudlet.

It cannot see an error that needs a real window, a saved file or a value that Mudlet returns. For those:
tools/mudlet_install_test.py, by hand.

Exit status: 0 = each script loads, 1 = one does not, 2 = NOT RUN (no lupa, no yaml, or no scripts were found).
"""
import contextlib
import io
import os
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
    """[(name, error)] of the scripts that raise an error when all of them run in one new Lua state."""
    from check_orphans import MUDLET_API
    from run_lua_tests import make_runtime
    lua = make_runtime()
    with open(MOCK, encoding="utf-8") as f:
        lua.execute(f.read())
    lua.execute(PRELUDE)
    missing = lua.eval("function(n) if _G[n] == nil then _G[n] = function() end end end")
    for name in sorted(MUDLET_API):
        missing(name)
    table = lua.eval("function(n) _G[n] = check_load_anything() end")
    for name in TABLES:
        table(name)
    run = lua.eval("""function(code, name)
      local f, err = loadstring(code, "=" .. name)
      if not f then return err end
      local ok, why = pcall(f)
      if not ok then return tostring(why) end
    end""")
    bad = []
    for name, code, _ in rows:
        err = run(code, name.rsplit("/", 1)[-1])
        if err:
            bad.append((name, err))
    return bad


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
    bad = load(rows)
    for name, err in bad:
        print("%s\n    %s" % (name, err))
    if bad:
        print("\ncheck_load: %d of %d script(s) raise an error when the package loads; Mudlet skips the rest of each one."
              % (len(bad), len(rows)))
        print("Nobody is logged in at that moment. Move the code into a function, or make what it reads first (X = X or {}).")
        return 1
    print("check_load: OK -- %d scripts load in the order of the package (%d of them switched off)"
          % (len(rows), sum(off for _, _, off in rows)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
