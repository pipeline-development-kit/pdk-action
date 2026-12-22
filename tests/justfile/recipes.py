"""Answers questions about a justfile from `just --dump --dump-format json` on stdin.

Usage:
  just --dump --dump-format json | python3 recipes.py deps RECIPE
      direct dependencies of RECIPE, one per line, in order
  just --dump --dump-format json | python3 recipes.py closure RECIPE
      RECIPE and every recipe it reaches through dependencies, one per line
  just --dump --dump-format json | python3 recipes.py body RECIPE
      the body lines of RECIPE (interpolations shown as {{...}})
  just --dump --dump-format json | python3 recipes.py all-bodies
      "<recipe>: <line>" for every body line of every recipe
"""

import json
import sys


def render(line):
    parts = []
    for fragment in line:
        parts.append(fragment if isinstance(fragment, str) else "{{" + json.dumps(fragment) + "}}")
    return "".join(parts)


def closure(recipes, name):
    seen, todo = [], [name]
    while todo:
        current = todo.pop(0)
        if current in seen:
            continue
        seen.append(current)
        todo.extend(dep["recipe"] for dep in recipes[current]["dependencies"])
    return seen


def main(mode, name=None):
    recipes = json.load(sys.stdin)["recipes"]
    if mode == "deps":
        out = [dep["recipe"] for dep in recipes[name]["dependencies"]]
    elif mode == "closure":
        out = closure(recipes, name)
    elif mode == "body":
        out = [render(line) for line in recipes[name]["body"]]
    elif mode == "all-bodies":
        out = [f"{r}: {render(line)}" for r in sorted(recipes) for line in recipes[r]["body"]]
    else:
        sys.exit(f"unknown mode: {mode}")
    for line in out:
        print(line)


if __name__ == "__main__":
    main(*sys.argv[1:])
