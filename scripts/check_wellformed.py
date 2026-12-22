"""Fails if any given YAML or JSON file is malformed. Used by `just lint`.

Usage: python3 scripts/check_wellformed.py FILE...
Files ending in .yml or .yaml are parsed as YAML (PyYAML, pinned in
requirements-dev.txt); everything else is parsed as JSON. Every malformed file
is reported as "<path>: <error>" and the exit status is 1.
"""

import json
import sys

try:
    import yaml
except ImportError:
    sys.exit("PyYAML is not installed; run `just bootstrap`")


def check(path):
    with open(path, encoding="utf-8") as fh:
        if path.endswith((".yml", ".yaml")):
            list(yaml.safe_load_all(fh))
        else:
            json.load(fh)


def main(paths):
    failed = False
    for path in paths:
        try:
            check(path)
        except (OSError, UnicodeDecodeError, ValueError, yaml.YAMLError) as err:
            print(f"{path}: {err}", file=sys.stderr)
            failed = True
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
