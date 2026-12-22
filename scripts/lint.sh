#!/bin/sh
# Lint gates for pdk-action (WP-01), run by `just lint`:
# - every YAML and JSON file (and spec.lock) is well-formed (scripts/check_wellformed.py);
# - every shell script passes `sh -n`;
# - `just ci` really runs the test suites (scripts/check_entrypoints.py).
# Files are found with find(1), not git, so the gates also run on a plain copy of the
# tree, and are passed with -exec so paths with spaces are safe.
# tests/lint-gates/fixtures/ holds deliberately broken files and is skipped.
set -eu
root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"

status=0

find . \( -path ./.git -o -path ./tests/lint-gates/fixtures \) -prune -o -type f \
  \( -name '*.yml' -o -name '*.yaml' -o -name '*.json' -o -name spec.lock \) \
  -exec python3 scripts/check_wellformed.py {} + || status=1

find . \( -path ./.git -o -path ./tests/lint-gates/fixtures \) -prune -o -type f -name '*.sh' \
  -exec sh -c 'rc=0; for f; do sh -n "$f" || { echo "$f: shell syntax error" >&2; rc=1; }; done; exit "$rc"' sh {} + \
  || status=1

python3 scripts/check_entrypoints.py || status=1

if [ "$status" -eq 0 ]; then
  echo "lint: YAML, JSON, shell syntax and entry point gates passed"
fi
exit "$status"
