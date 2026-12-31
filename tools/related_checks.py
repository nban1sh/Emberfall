#!/usr/bin/env python3
"""Which checks a change needs. Prints "<check>  <why>" lines; tools/check.sh runs them.

    tools/related_checks.py [what to compare with, origin/main without one]

A check is picked when it was changed itself, when it reads or names a changed file, or when it shares the
file's first word (party_moves.gd: party_*_check). Files that nearly every check names (main.gd, hud.gd, ...) are
narrowed to the functions, and data files to the entries, that changed. It reads names, not meaning, so add a
check yourself when you know it matters. Changed files that no check names are listed on stderr.
"""
import json
import os
import re
import subprocess
import sys

ALWAYS = ["character_slots_check", "deep_saves_check", "quit_to_title_check"]  # start the game, load a save
MANY = 8         # a file named by more checks than this is narrowed to what changed inside it
COMMON = 12      # a function or entry named by more checks than this says nothing
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))


def git(*a):
    return subprocess.run(["git", *a], capture_output=True, text=True, check=True).stdout


def main():
    ref = sys.argv[1] if len(sys.argv) > 1 else "origin/main"
    base = git("merge-base", ref, "HEAD").strip()
    changed = git("diff", "--name-only", "--no-renames", base).split("\n")
    changed += git("ls-files", "--others", "--exclude-standard").split("\n")
    changed = sorted({f for f in changed if f})
    checks = {}
    for f in sorted(os.listdir("tests")):
        if f.endswith("_check.gd"):
            checks[f[:-3]] = open("tests/" + f, encoding="utf-8").read()
    words = {t: set(re.findall(r"[A-Za-z_]\w*", s)) for t, s in checks.items()}
    why = {}

    def pick(t, reason):
        if t in checks:
            why.setdefault(t, [])
            if reason not in why[t]:
                why[t].append(reason)

    def by_word(w):
        return [t for t in checks if w in words[t]]

    nothing = []
    for f in changed:
        name, ext = os.path.splitext(os.path.basename(f))
        if ext in (".uid", ".import"):
            continue
        if f.startswith("tests/"):
            if name in checks:
                pick(name, "changed itself")
            else:   # a helper other checks load
                for t in checks:
                    if os.path.basename(f) in checks[t]:
                        pick(t, "uses " + f)
            continue
        if f.startswith("data/whats_new/"):
            pick("whats_new_check", "a new player note")
            continue
        if not f.startswith(("scripts/", "data/", "scenes/", "assets/", "shaders/")) and f != "project.godot":
            continue
        found = set()
        for t in checks:
            if f in checks[t]:
                found.add(t)
        if f.startswith("scripts/") or f.startswith("data/"):
            found.update(by_word(name))
        first = name.split("_")[0]
        family = {t for t in checks if t.split("_")[0] in (first, first + "s", first.rstrip("s"))}
        if len(found) > MANY:
            inside = set()
            for w in names_changed(f, ext, base):
                hit = by_word(w)
                if 0 < len(hit) <= COMMON:
                    for t in hit:
                        pick(t, "%s in %s" % (w, name + ext))
                        inside.add(t)
            for t in family if len(family) <= MANY else ():
                pick(t, "named like " + f)
                inside.add(t)
            found = inside
        else:
            for t in found:
                pick(t, f)
            for t in family:
                pick(t, "named like " + f)
            found |= family
        if not found and ext in (".gd", ".json", ".tscn", ".gdshader"):
            nothing.append(f)
    if any(f.startswith(("scripts/", "data/", "scenes/", "assets/")) or f == "project.godot" for f in changed):
        for t in ALWAYS:
            pick(t, "starts the game and loads a save")
    for t in sorted(why):
        more = why[t][3:]
        print("%-28s %s%s" % (t, "; ".join(why[t][:3]), " and %d more" % len(more) if more else ""))
    if nothing:
        print("No check names what changed in: " + ", ".join(nothing), file=sys.stderr)


def names_changed(f, ext, base):
    """Functions (scripts) or entry names (data) that a change touched."""
    out = set()
    if ext == ".json":
        return json_changed(f, base)
    old = subprocess.run(["git", "show", base + ":" + f], capture_output=True, text=True).stdout.split("\n")
    try:
        new = open(f, encoding="utf-8").read().split("\n")
    except OSError:
        new = []
    diff = git("diff", "--no-renames", "-U0", base, "--", f)
    for m in re.finditer(r"^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@", diff, re.M):
        a, an, b, bn = (int(x) if x is not None else 1 for x in m.groups())
        for lines, at, n in ((old, a, an), (new, b, bn)):
            for i in range(at - 1, min(at - 1 + n, len(lines))):
                for j in range(i, -1, -1):
                    d = re.match(r"(?:static )?(?:func|var|const|signal) (\w+)", lines[j].lstrip("\t") if j == i else lines[j])
                    if d:
                        out.add(d.group(1))
                        break
    return out - {"_ready", "_process", "_init", "_input", "_unhandled_input", "i", "k", "n", "t", "p", "d", "e", "s"}


def json_changed(f, base):
    old = subprocess.run(["git", "show", base + ":" + f], capture_output=True, text=True).stdout
    try:
        a = json.loads(old) if old else {}
        b = json.load(open(f, encoding="utf-8")) if os.path.exists(f) else {}
    except ValueError:
        return set()
    out = set()

    def walk(x, y, path):
        if x == y:
            return
        if isinstance(x, dict) and isinstance(y, dict):
            for k in set(x) | set(y):
                if x.get(k) != y.get(k):
                    walk(x.get(k), y.get(k), path + [k])
        elif isinstance(x, list) and isinstance(y, list):
            ids = lambda l: {str(e["id"]): e for e in l if isinstance(e, dict) and "id" in e}
            p, q = ids(x), ids(y)
            if p or q:
                for k in set(p) | set(q):
                    if p.get(k) != q.get(k):
                        walk(p.get(k), q.get(k), path + [k])
            else:
                out.update(path)
        else:
            out.update(path)
    walk(a, b, [])
    return {w for w in out if len(w) > 3 and w not in ("name", "desc", "text", "data", "type", "icon", "level", "items")}


main()
