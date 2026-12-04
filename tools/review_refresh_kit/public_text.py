"""Refuses a text that must not go into a public repository: python -B tools/review_refresh_kit/public_text.py <file> ...

tools/review_refresh.py runs it on the pull request, the commit message and the record before it commits (`[commit] checks` in config.toml). The model
that wrote them read prompts with the paths of this machine. It looks for a home folder, an email address and a login token. Exit 1: it found one.
"""
import re
import sys

PRIVATE = (("a home folder", re.compile(r"(?i)\\users\\+\w|\b[a-z]:[\\/]+users[\\/]+\w|/(?:c/users|home)/\w|(?<![\w.])/users/\w")),
           ("an email address", re.compile(r"[\w.+-]+@(?!example\.|anthropic\.com|github\.com|users\.noreply\.github\.com)[\w-]+\.[a-z]{2,}", re.I)),
           ("a login token", re.compile(r"\b(?:gh[pousr]_|github_pat_|sk-ant-)\w{8,}")))


def findings(text):
    return ["line %d: %s" % (i, what) for i, line in enumerate(text.split("\n"), 1) for what, pattern in PRIVATE if pattern.search(line)]


def main(paths):
    bad = 0
    for path in paths:
        with open(path, encoding="utf-8") as fh:
            for finding in findings(fh.read()):
                bad = 1
                print("%s %s" % (path, finding))  # never the text itself: this output can reach a log
    if not paths:
        print(__doc__)
        return 2
    return bad


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
