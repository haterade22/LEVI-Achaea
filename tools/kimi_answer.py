#!/usr/bin/env python
"""Write the final answer of a Kimi `--output-format stream-json` run to a file.

    python tools/kimi_answer.py <stream file> <report file>

The stream holds one JSON event per line, tool calls included. The answer is the last event whose role
is "assistant" and whose content is not empty. Exit codes: 0 written; 2 wrong arguments; 3 no answer.
"""
import json
import sys
from pathlib import Path


def last_answer(raw):
    last = ""
    for line in raw.splitlines():
        try:
            event = json.loads(line)
        except ValueError:
            continue
        if isinstance(event, dict) and event.get("role") == "assistant" and str(event.get("content") or "").strip():
            last = str(event["content"])
    return last


def main(argv):
    if len(argv) != 2:
        print(__doc__)
        return 2
    answer = last_answer(Path(argv[0]).read_text(encoding="utf-8", errors="replace"))
    if not answer:
        print(f"INVALID: no assistant answer in {argv[0]}")
        return 3
    Path(argv[1]).parent.mkdir(parents=True, exist_ok=True)
    Path(argv[1]).write_text(answer, encoding="utf-8")
    print(f"{argv[1]}: ok ({len(answer)} characters)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
