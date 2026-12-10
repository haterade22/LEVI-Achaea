#!/usr/bin/env python3
"""The tutorial's gate and its page: src_new/.../misc_scripts/037_Tutorial.lua and the lesson files after it.

    python tools/tutorial_pages.py                      # write docs/tutorial.md from the lessons
    python tools/tutorial_pages.py --check              # CI: the page is current, and every command works
    python tools/tutorial_pages.py --which "bash on"    # the ACTIVE aliases that take this command
    python tools/tutorial_pages.py --help               # this text. An argument it does not know writes nothing

Why a gate. The package changes several times a week, and the setup wizard shows what happens to a text that
nothing checks: on 2026-12-03 it still told new players to type commands that no alias takes. So --check reads the
lessons with the real Lua, and fails when

  * a command of this package (a step, a `cmds` row, or {markup} in the text) matches no active alias. "Active"
    is the converter's own tree (tools/convert_to_muddler.py): the item and every folder above it are on. An alias
    with no script and no command takes a line and does nothing, so it does not count (`ashow prios` was in a lesson);
  * the command goes to an alias that takes free text (`mnem ...`, `levi setup ...`) and the word after the
    first is not in the Lua that reads it (DISPATCHERS);
  * the setup wizard (020_Setup_Wizard.lua) prints, in its command colour, a command that no active alias takes;
  * a lesson names a function key that no active key script is on;
  * a text in the Lua, the README or GETTING_STARTED.md uses the old name of the system or of a command (OLD_NAME):
    it is The Book of Leviticus since v4.7.578 (docs/plans/system-rename.md);
  * a lesson has no id, repeats one, prints a byte that is not ASCII, or is longer than one screen;
  * docs/tutorial.md is not what the lessons give now.

It cannot say that a command does what the lesson says. That is read in the code when a lesson is written.

Exit status: 0 = clean, 1 = a finding, 2 = NOT RUN (no lupa, no yaml, or no lessons were found).
"""
import contextlib
import glob
import io
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "src_new")
MISC = os.path.join(SRC, "scripts", "levi_ataxia", "levi", "ataxia", "misc_scripts")
ENGINE = os.path.join(MISC, "037_Tutorial.lua")
OUT = os.path.join(ROOT, "docs", "tutorial.md")
QT_F1 = 16777264    # Mudlet's keyCode of F1; F2 to F12 follow it
MAX_ROWS = 44       # printed rows of one lesson: more than this scrolls off an ordinary window

# Aliases that take any text: the file that reads the words after the prefix. Each fixed word of such a command must be
# in that file: "quoted", or a key of a table (staff = ...).
LEVI = "src_new/scripts/levi_ataxia/levi/"
ALIAS = "src_new/aliases/levi_ataxia/for_levi/levi_062424/"
DISPATCHERS = {
    "levi setup": LEVI + "ataxia/misc_scripts/020_Setup_Wizard.lua",
    "levi chatlog": LEVI + "ataxia/misc_scripts/048_Chat_Log.lua",
    "mnem": LEVI + "ataxia/mnemosyne/003_Commands.lua",
    "why": LEVI + "ataxia/misc_scripts/034_Decision_Log.lua",
    "wadelog": LEVI + "ataxia/mnemosyne/020_Wade_Log.lua",
    "armour": LEVI + "levi_scripts/gear_system/002_Armour_Paragons.lua",
    "levibars": LEVI + "levi_scripts/build_windows/016_buildVitalBars.lua",
    "fightlog": LEVI + "ataxia/misc_scripts/026_Fight_Log.lua",
    "mm": ALIAS + "magi_things/006_Magi_Mode.lua",
    "slc": ALIAS + "slc/005_SLC_Toggle.lua",
    "gearaudit": LEVI + "levi_scripts/gear_system/001_Gear_Audit.lua",
    "catalog": LEVI + "levi_scripts/item_catalog/003_Item_Catalog_Functions.lua",
    "bash reflect": ALIAS + "configs/037_Magi_Reflection.lua",
    "bash laststand": ALIAS + "configs/035_Last_Stand.lua",
}

# What a placeholder stands for when a command is tried against the aliases.
SAMPLES = {"n": "30", "number": "30", "hp": "3000", "percent": "30", "id": "123456", "days": "25", "direction": "n",
           "dir": "n", "limb": "head", "name": "Penwize", "player": "Penwize", "width": "0", "seconds": "4", "pack": "pack123"}


def not_run(why):
    print("NOT RUN: tutorial_pages: " + why, file=sys.stderr)
    sys.exit(2)


def does_something(path):
    """Has this alias a script (more than comments) or a command?"""
    head, _, body = open(path, encoding="utf-8").read().partition("]]--")
    command = re.search(r"^command:[ \t]*(.*?)[ \t]*$", head, re.M)
    body = re.sub(r"--\[\[.*?\]\]", "", body, flags=re.S)
    return bool((command and command.group(1).strip("'\"")) or re.sub(r"--[^\n]*", "", body).strip())


def active_aliases():
    """[(compiled regex, regex text, path)] of every alias that does something and is on, with every folder above it on."""
    sys.path.insert(0, os.path.join(ROOT, "tools"))
    try:
        from convert_to_muddler import MuddlerConverter
    except ImportError as err:
        not_run(str(err))
    conv = MuddlerConverter(SRC, os.path.join(ROOT, "muddler_project"), dry_run=True)
    with contextlib.redirect_stdout(io.StringIO()):
        items = conv._read_lua_files("aliases")
        names = conv._build_name_map("aliases", items)
        tree = conv._build_muddler_tree("aliases", items, names)
    paths = {safe: path for path, safe in names.items()}
    out = []

    def walk(nodes, on):
        for node in nodes:
            live = on and node.get("isActive", "yes") == "yes"
            if live and node.get("regex"):
                try:
                    # PCRE takes (?i) anywhere; Python only at the start.
                    rx = re.compile(node["regex"].replace("(?i)", ""), re.I if "(?i)" in node["regex"] else 0)
                except re.error:
                    rx = None
                path = os.path.relpath(paths.get(node.get("_safe_name"), "?"), ROOT).replace("\\", "/")
                source = os.path.join(ROOT, path)
                if not os.path.isfile(source) or does_something(source):
                    out.append((rx, node["regex"], path))
            walk(node.get("children", []), live)

    walk(tree, True)
    return out


def variants(command):
    """The command lines a lesson's command stands for: <x> is filled in, [x] is with and without, a|b is each."""
    lines = [""]
    for word in re.findall(r"\[[^\]]*\]|<[^>]*>|\S+", command):
        optional, filled = word.startswith("["), word.startswith("<")
        inner = word.strip("[]<>") if optional or filled else word
        choices = []
        for choice in inner.split("|"):
            name = choice.strip("<>").lower().split()
            sample = next((SAMPLES[w] for w in name if w in SAMPLES), None)
            # One lone <word> is something to fill in; in a choice (<on|off>) it is the word itself.
            lone = "|" not in inner and (filled or choice.startswith("<"))
            choices.append(sample if sample and (filled or choice.startswith("<")) else "word" if lone else choice)
        grown = [(line + " " + c).strip() for line in lines for c in choices]
        lines = (lines + grown) if optional else grown
    return lines


def takers(line, aliases):
    return [(text, path) for rx, text, path in aliases if rx and rx.search(line)]


def fixed_words(text):
    """The words of a command that are not for the player to fill in. A choice (<on|off>) gives each of its words."""
    out = []
    for word in re.findall(r"\[[^\]]*\]|<[^>]*>|\S+", text):
        inner = word.strip("[]<>")
        if word[0] not in "[<" or "|" in inner:
            out += [w for w in inner.split("|") if re.match(r"[a-z]\w+$", w)]
    return out


def check_command(command, aliases):
    """None, or why this command does not work."""
    for line in variants(command):
        if not takers(line, aliases):
            return "no active alias takes '%s'" % line
    for prefix, source in DISPATCHERS.items():
        if command.startswith(prefix + " "):
            code = re.sub(r"--[^\n]*", "", open(os.path.join(ROOT, source), encoding="utf-8").read())
            for word in fixed_words(command[len(prefix):]):
                quoted = re.search(r"""["'^(| ]%s["'$)| ?]""" % re.escape(word), code)
                if not quoted and not re.search(r"\b%s\s*=" % re.escape(word), code):
                    return "'%s': %s does not read the word \"%s\"" % (command, source, word)
    return None


def load_lessons():
    """The lessons as Python data, read with the real Lua 5.1 files."""
    try:
        import lupa.lua51 as lupa
    except ImportError:
        not_run("needs lupa with Lua 5.1, and %s has none" % sys.executable)
    lua = lupa.LuaRuntime(unpack_returned_tuples=True)
    lua.execute("""
      function registerAnonymousEventHandler() return 1 end
      function killAnonymousEventHandler() end
      function tempTimer() return 1 end
      function killTimer() end
      function cecho(s) OUT = OUT .. s end
      function cechoLink(s) OUT = OUT .. s end
      function getEpoch() return 1000000 end
      function ataxiaEcho() end
      ataxia, OUT = {}, ""
    """)
    files = sorted(f for f in os.listdir(MISC) if re.match(r"\d+_Tutorial", f))
    for name in files:
        lua.globals().FILE = os.path.join(MISC, name).replace("\\", "/")
        lua.execute("dofile(FILE)")
    lua.execute("""
      function RENDER(i) OUT = ""; ataxiaTutorial.show(i); return OUT end
      function ROWS(t) return t and #t or 0 end
    """)
    g = lua.globals()
    chapters = []
    index = 0

    def rows(t):
        return [{"cmd": r[1], "what": r[2], "game": bool(r["game"])} for r in t.values()] if t else []

    for c in g.ataxiaTutorial.chapters.values():
        lessons = []
        for l in c.lessons.values():
            index += 1
            lessons.append({
                "id": l.id, "title": l.title, "text": list(l.text.values()) if l.text else [],
                "warn": list(l.warn.values()) if l.warn else [], "steps": rows(l.steps), "cmds": rows(l.cmds),
                "check": [r[1] for r in l.check.values()] if l.check else [], "printed": g.RENDER(index),
            })
        chapters.append({"key": c.key, "title": c.title, "blurb": c.blurb, "lessons": lessons})
    if not index:
        not_run("no lesson in %s" % MISC)
    return chapters


def active_keys():
    """{"F1": path} of the function keys that are on."""
    out = {}
    for path in glob.glob(os.path.join(SRC, "keys", "**", "*.lua"), recursive=True):
        head = open(path, encoding="utf-8").read().split("]]--", 1)[0]
        code = re.search(r"^keyCode:\s*(\d+)", head, re.M)
        plain = re.search(r"^keyModifier:\s*0\s*$", head, re.M)
        if code and plain and re.search(r"isActive:\s*'yes'", head):
            n = int(code.group(1)) - QT_F1 + 1
            if 1 <= n <= 12:
                out["F%d" % n] = os.path.relpath(path, ROOT).replace("\\", "/")
    return out


def wizard_commands():
    """What the setup wizard tells a player to type: the text that it prints in its command colours, G and HL."""
    code = open(os.path.join(ROOT, DISPATCHERS["levi setup"]), encoding="utf-8").read()
    texts = re.findall(r'\b(?:G|HL) \.\. "((?:[a-z]{2,}|F\d+)(?: [^"]*[^" ])?)"', code)
    return [t for t in dict.fromkeys(texts) if t != "none" and "<section>" not in t]


def lesson_commands(lesson):
    """Every command of this package that the lesson names."""
    out = [r["cmd"] for r in lesson["steps"] + lesson["cmds"] if not r["game"]]
    prose = lesson["text"] + lesson["warn"] + lesson["check"] + [r["what"] for r in lesson["steps"] + lesson["cmds"]]
    for text in prose:
        out += re.findall(r"\{([^!}][^}]*)\}", text)
    return list(dict.fromkeys(out))


def check_key(name, keys):
    return None if name in keys else "no active key script is on %s" % name


def findings(chapters, aliases):
    out, seen = [], set()
    keys, names = active_keys(), {c["key"] for c in chapters}
    words = set(re.findall(r'cmd == "(\w+)"', open(ENGINE, encoding="utf-8").read()))
    for key in sorted(names & words):
        out.append("%s: the chapter has the name of a command (atut %s)" % (key, key))
    for c in chapters:
        for l in c["lessons"]:
            where = "%s / %s" % (c["key"], l["id"])
            if not l["id"] or l["id"] in seen:
                out.append("%s: the id is missing or used twice" % where)
            seen.add(l["id"])
            for command in lesson_commands(l):
                why = check_key(command, keys) if re.match(r"F\d+$", command) else check_command(command, aliases)
                own = re.match(r"(?:atut|levi tutorial) ([a-z]+)", command)
                if own and not why and own.group(1) not in names | words:
                    why = "the tutorial has no '%s'" % own.group(1)
                if why:
                    out.append("%s: %s" % (where, why))
            if re.search(r"[^\x00-\x7f]", l["printed"]):
                out.append("%s: prints a byte that is not ASCII" % where)
            rows = l["printed"].count("\n")
            if rows > MAX_ROWS:
                out.append("%s: %d rows, more than %d: split the lesson" % (where, rows, MAX_ROWS))
    for command in wizard_commands():
        why = check_key(command, keys) if re.match(r"F\d+$", command) else check_command(command, aliases)
        if why:
            out.append("the setup wizard (020_Setup_Wizard.lua): %s" % why)
    return out


OLD_NAME = re.compile(r"\bAtaxia\b|\bLeviticus Code\b|\bataxia (?:setup|tutorial|core|gui)\b|\bataxia(?:dmg|bars|chat)\b")
# Names inside Mudlet and the old package name, which the installer and the updater look for.
OLD_NAME_OK = {"Ataxia", "Ataxia Chat Capture"}
LUA_TEXT = re.compile(r"""--\[\[.*?\]\]|--[^\n]*|"((?:\\.|[^"\\\n])*)"|'((?:\\.|[^'\\\n])*)'|\[\[(.*?)\]\]""", re.S)


def old_names(files=None):
    """Each text for a player that still has the old name. `files` is {path: content}, for the tests."""
    if files is None:
        paths = glob.glob(os.path.join(SRC, "**", "*.lua"), recursive=True)
        paths = [p for p in paths if not p.startswith(os.path.join(SRC, "tests"))]
        paths += [os.path.join(ROOT, p) for p in ("README.md", "GETTING_STARTED.md")]
        files = {os.path.relpath(p, ROOT).replace("\\", "/"): open(p, encoding="utf-8", errors="replace").read() for p in paths}
    out = []
    for path, code in sorted(files.items()):
        if path.endswith(".lua"):
            texts = [(m.start(), next((g for g in m.groups() if g is not None), "")) for m in LUA_TEXT.finditer(code)]
        else:   # a document: the credits name the system that this one came from
            credits = re.search(r"^## Credits\n.*?(?=^## )", code, re.S | re.M)
            texts = [(m.start(), m.group(0)) for m in re.finditer(r"[^\n]+", code)
                     if not (credits and credits.start() <= m.start() < credits.end())]
        for at, text in texts:
            hit = not (path.endswith(".lua") and text in OLD_NAME_OK) and OLD_NAME.search(text)
            if hit:
                out.append("%s:%d: the old name '%s' in a text for players" % (path, code.count("\n", 0, at) + 1, hit.group(0)))
    return out


def brackets(command):
    """The game prints <name> as [name], because <...> is a colour there. So this page does too."""
    return command.replace("<", "[").replace(">", "]")


def md(text):
    return re.sub(r"\{!?([^}]*)\}", lambda m: "`%s`" % brackets(m.group(1)), text)


def cell(text):
    return md(text).replace("|", "\\|")


def anchor(title):
    return re.sub(r"[^a-z0-9 -]", "", title.lower()).replace(" ", "-")


def page(chapters):
    out = [
        "# The Book of Leviticus: the tutorial",
        "",
        "<!-- GENERATED by tools/tutorial_pages.py from src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/*_Tutorial*.lua.",
        "     Do not edit this page. Edit the lesson, then run: python tools/tutorial_pages.py -->",
        "",
        "This is the walkthrough that the package shows in the game. Type `levi tutorial` (or `atut`) to read it there:",
        "each command is then a link, and a page shows what you have done. Nothing in the tutorial sends a command for you.",
        "",
        "The game asks you once after the install, and then every 25 days while a lesson is unread or changed.",
        "`atut remind [days]` sets the days (20 to 30), `atut never` stops the question.",
        "",
        "In a command, `[name]` is for you to fill in, and `[on|off]` is a choice.",
        "",
    ]
    for c in chapters:
        out.append("- [%s](#%s): %s" % (c["title"], anchor(c["title"]), c["blurb"]))
    for c in chapters:
        out += ["", "---", "", "## " + c["title"], "", "In the game: `atut %s`" % c["key"]]
        for n, l in enumerate(c["lessons"], 1):
            out += ["", "### %d. %s" % (n, l["title"])]
            for t in l["text"]:
                out += ["", md(t)]
            for t in l["warn"]:
                out += ["", "> **Caution:** " + md(t)]
            if l["steps"]:
                out += ["", "**Do this now**", ""]
                out += ["%d. `%s` - %s" % (i, brackets(r["cmd"]), md(r["what"])) for i, r in enumerate(l["steps"], 1)]
            if l["cmds"]:
                out += ["", "| Command | What it does |", "|---|---|"]
                out += ["| `%s` | %s |" % (brackets(r["cmd"]).replace("|", "\\|"), cell(r["what"])) for r in l["cmds"]]
            if l["check"]:
                out += ["", "You are ready for the next lesson when:", ""]
                out += ["- " + md(t) for t in l["check"]]
    return "\n".join(out) + "\n"


def main(argv):
    if argv[1:] and argv[1] not in ("--check", "--which"):
        # Until 2026-12-03 it wrote the page for --help and for a typing error, in a tree where somebody only looked.
        print(__doc__)
        return 0 if argv[1] in ("-h", "--help") else 2
    if len(argv) > 2 and argv[1] == "--which":
        aliases = active_aliases()
        for line in argv[2:]:
            found = takers(line, aliases)
            print("%s" % line)
            for text, path in found:
                print("    %s    %s" % (text, path))
            if not found:
                print("    NO ACTIVE ALIAS")
        return 0
    chapters = load_lessons()
    aliases = active_aliases()
    if not aliases:
        not_run("the converter found no alias")
    bad = findings(chapters, aliases) + old_names()
    text = page(chapters)
    if "--check" in argv:
        current = open(OUT, encoding="utf-8").read() if os.path.exists(OUT) else None
        if current != text:
            bad.append("docs/tutorial.md is not what the lessons give: run python tools/tutorial_pages.py")
    else:
        with open(OUT, "w", encoding="utf-8", newline="\n") as fh:
            fh.write(text)
        print("wrote docs/tutorial.md")
    for b in bad:
        print("  " + b)
    lessons = sum(len(c["lessons"]) for c in chapters)
    commands = sum(len(lesson_commands(l)) for c in chapters for l in c["lessons"])
    print("tutorial: %d chapters, %d lessons, %d commands against %d active aliases: %s"
          % (len(chapters), lessons, commands, len(aliases), "%d finding(s)" % len(bad) if bad else "clean"))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
