#!/bin/sh
# Lint gates for pdk-action (WP-01), run by `just lint`:
# - every YAML and JSON file (and spec.lock) is well-formed (scripts/check_wellformed.py);
# - every shell script passes `sh -n`.
# Files are found with find(1), not git, so the gates also run on a plain copy of the tree.
# tests/lint-gates/fixtures/ holds deliberately broken files and is skipped.
set -eu
root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"

list() {
  find . \( -path ./.git -o -path ./tests/lint-gates/fixtures \) -prune -o -type f \( "$@" \) -print \
    | LC_ALL=C sort
}

status=0

data=$(list -name '*.yml' -o -name '*.yaml' -o -name '*.json' -o -name spec.lock)
if [ -n "$data" ]; then
  # Paths contain no newlines or spaces in this repository; word splitting is intended.
  # shellcheck disable=SC2086
  python3 scripts/check_wellformed.py $data || status=1
fi

for f in $(list -name '*.sh'); do
  sh -n "$f" || { echo "$f: shell syntax error" >&2; status=1; }
done

[ "$status" -eq 0 ] && echo "lint: YAML, JSON and shell syntax gates passed"
exit "$status"
