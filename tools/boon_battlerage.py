"""Generate 014's recklessness consumers from ABADMIN and the basher's send paths.

python -B tools/boon_battlerage.py --write
python -B tools/boon_battlerage.py --check
With neither option, print the full census, including unused abilities, as JSON.
Attainment is absent from abilities.json. Its captured br_<class> specialisation is
the class source; same-named wiki skills (Sear, Snare, Cataclysm) are not battlerage.
"""
import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
BASHER = ROOT / "src_new/scripts/levi_ataxia/levi/ataxia/basher"
ADVISOR = BASHER.parent / "mnemosyne/014_Boon_Advisor.lua"
BEGIN = "-- RECKLESSNESS GENERATED BEGIN by tools/boon_battlerage.py"
END = "-- RECKLESSNESS GENERATED END"


def config_blocks(config, cls):
    """The Lua tables of one class in the unfolded config: `Monk = {`, `["Blue Dragon"] = {`, `["Earth Elemental"] = {`."""
    names = [cls]
    if cls.lower().endswith(" lord"):  # the config calls an Elemental Lord by its element: ["Earth Elemental"]
        names.append(cls[:-len("lord")] + "Elemental")
    found = []
    for name in names:
        found += re.findall(r"\b" + re.escape(name) + r"[\"']?\]?\s*=\s*\{(.*?)\}", config, re.S | re.I)
    return found


def census():
    records = json.loads((ROOT / "kb/classes/abadmin.json").read_text(encoding="utf-8"))["abilities"]
    skills = json.loads((ROOT / "kb/classes/abilities.json").read_text(encoding="utf-8"))
    config = (ROOT / "src_new/scripts/_groups.yaml").read_text(encoding="utf-8")
    # Unfold YAML's quoted scalar before reading the Lua battlerage configuration.
    config = re.sub(r"\\\r?\n\s*\\", "", config)
    config = config.replace(r'\"', '"').replace(r'\n', '\n').replace(r'\t', '\t')
    basher = (BASHER / "001_Bashing_Functions.lua").read_text(encoding="utf-8")
    rows = []
    for record in records:
        extra = next((s for s in record.get("extra", [])
                      if s.lower().startswith("uses denizen afflictions:") and "recklessness" in s.lower()), None)
        if not extra:
            continue
        raw = ROOT / "kb/raw/abadmin" / record["file"]
        captured = raw.read_text(encoding="utf-8")
        if extra not in captured:
            raise ValueError("ABADMIN and captured line disagree: " + str(raw))
        spec = record.get("specialisation", "")
        if not spec.startswith("br_"):
            raise ValueError("No captured class for " + record["ability"])
        cls = spec[3:].replace("_", " ")
        key = cls.replace(" ", "")
        other = re.sub(r"^Uses denizen afflictions:\s*", "", extra, flags=re.I)
        other = next(x.strip().rstrip(".") for x in re.split(r"\s+or\s+", other, flags=re.I)
                     if x.lower().strip().rstrip(".") != "recklessness")
        syntax = record["syntax"][0]
        cmd = re.sub(r"\s*<target>\s*", " ", syntax).strip()
        match = re.search(r"function ataxiaBasher_" + key + r"Battlerage\(sp\)(.*?)(?=\nfunction |\Z)", basher, re.S | re.I)
        body = re.sub(r"--[^\n]*", "", match[1]) if match else ""
        configs = config_blocks(config, cls)
        configured = next((m for cfg in configs if (m := re.search(r"specialuse\s*=\s*([^,\n]+)", cfg))), None)
        config_syntax = ""
        if configured:
            config_syntax = " ".join("".join(re.findall(r'"([^"]*)"', configured[1])).upper().split())
        used = config_syntax == cmd and "return br.specialuse..sp" in body
        # Keep full raw class (Blue Dragon is not every Dragon colour).
        rows.append({"class": cls, "key": key, "ability": record["ability"], "other": other,
                     "syntax": syntax, "command": cmd, "used": used,
                     "source": raw.relative_to(ROOT).as_posix(),
                     "line": next(i for i, line in enumerate(captured.splitlines(), 1) if extra in line),
                     "class_source": "captured specialisation (Attainment absent from abilities.json)"
                     if record["skill"] not in skills else record["skill"],
                     "send_line": basher[:match.start()].count("\n") + 1 if used else None})
    return sorted(rows, key=lambda row: row["key"])


def lua_table(rows):
    lines = [BEGIN, "local RECKLESSNESS_CONSUMERS = {"]
    for r in rows:
        if r["used"]:
            # The send path by function name, not line: a line number goes stale at every edit of basher/001.
            lines.append('  %s = "%s", -- %s:%d; basher/001 ataxiaBasher_%sBattlerage' %
                         (r["key"], r["command"], r["source"], r["line"], r["key"]))
    return "\n".join(lines + ["}", END])


if __name__ == "__main__":
    rows = census()
    block = lua_table(rows)
    if "--write" in sys.argv or "--check" in sys.argv:
        text = ADVISOR.read_text(encoding="utf-8")
        if BEGIN not in text:
            text = text.replace("local M = ataxia.mnemosyne", "local M = ataxia.mnemosyne\n\n" + block)
        else:
            text = re.sub(re.escape(BEGIN) + r".*?" + re.escape(END), lambda _: block, text, flags=re.S)
        if "--write" in sys.argv:
            ADVISOR.write_text(text, encoding="utf-8", newline="\n")
        elif text != ADVISOR.read_text(encoding="utf-8"):
            sys.exit("014 recklessness table is stale")
    else:
        print(json.dumps(rows, indent=2))
