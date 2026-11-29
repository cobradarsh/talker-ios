"""Checks App/Resources/library.json: every id unique, every line short enough to send, nothing empty.

python tools/lib_check.py            (exit code 1 when something is wrong)
"""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PATH = os.path.join(ROOT, "App", "Resources", "library.json")
LIMIT = 220


def main():
    with open(PATH, encoding="utf-8") as f:
        lib = json.load(f)
    problems = []
    ids = set()

    def seen(i):
        if i in ids:
            problems.append("duplicate id " + i)
        ids.add(i)

    def line(s, where):
        if not s.strip():
            problems.append("empty line in " + where)
        if len(s) > LIMIT:
            problems.append("line over %d characters in %s: %s" % (LIMIT, where, s[:50]))
        if "\n" in s:
            problems.append("line break in " + where)
        if "—" in s or "–" in s:
            problems.append("dash used as punctuation in %s: %s" % (where, s[:50]))
        if s.count("[") != s.count("]"):
            problems.append("unbalanced [slot] in %s: %s" % (where, s[:50]))

    threads = 0
    for deck in lib["decks"]:
        seen(deck["id"])
        if len(deck["threads"]) < 4:
            problems.append("deck %s has only %d threads" % (deck["id"], len(deck["threads"])))
        if not deck["keywords"]:
            problems.append("deck %s has no keywords" % deck["id"])
        for t in deck["threads"]:
            threads += 1
            seen(t["id"])
            for field in ("title", "say", "why"):
                line(t[field], t["id"])
            if len(t["branches"]) < 2:
                problems.append(t["id"] + " needs at least two branches")
            for b in t["branches"]:
                line(b["if"], t["id"])
                line(b["then"], t["id"])
            if t.get("share"):
                line(t["share"], t["id"])
    for group in ("games", "openers", "rescues", "plans"):
        for item in lib[group]:
            seen(item["id"])
            if len(item["lines"]) < 3:
                problems.append("%s has fewer than three lines" % item["id"])
            for s in item["lines"]:
                line(s, item["id"])
    for s in lib["followups"]:
        line(s, "followups")
    for p in problems:
        print("PROBLEM:", p)
    print("%d decks, %d threads, %d games, %d opener cues, %d rescues, %d plans, %d follow-ups: %s" % (
        len(lib["decks"]), threads, len(lib["games"]), len(lib["openers"]), len(lib["rescues"]), len(lib["plans"]),
        len(lib["followups"]), "ok" if not problems else "%d problems" % len(problems)))
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
