"""Checks, from `just lint`, that `just ci` really runs the test suites.

The shell suites cannot guard the line that runs them: `sh tests/run.sh || true`,
deleting that line, or a tests/run.sh that always exits 0 would silence the
guard together with the suites. This check runs from the `lint` line instead.
(The suites in turn check the `lint` line, so each path guards the other.)

It fails, naming each problem, unless:
- `ci` depends on exactly lint then test-all and has no body;
- `test-all` depends on exactly test and has no body;
- `test` has no dependencies and its body is exactly `sh tests/run.sh`;
- tests/run.sh, run against throwaway suites, runs every suite and exits
  non-zero when one fails and zero when all pass.

Usage: python3 scripts/check_entrypoints.py  (from anywhere in the repository)
"""

import json
import pathlib
import shutil
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
EXPECTED = {
    # recipe: (dependencies, body lines)
    "ci": (["lint", "test-all"], []),
    "test-all": (["test"], []),
    "test": ([], ["sh tests/run.sh"]),
}


def render(line):
    return "".join(f if isinstance(f, str) else "{{" + json.dumps(f) + "}}" for f in line)


def check_justfile():
    dump = subprocess.run(
        ["just", "--justfile", str(ROOT / "justfile"), "--dump", "--dump-format", "json"],
        capture_output=True, text=True, check=False,
    )
    if dump.returncode != 0:
        return [f"could not read the justfile: {dump.stderr.strip()}"]
    recipes = json.loads(dump.stdout)["recipes"]
    problems = []
    for name, (deps, body) in EXPECTED.items():
        if name not in recipes:
            problems.append(f"recipe `{name}` is missing")
            continue
        actual_deps = [d["recipe"] for d in recipes[name]["dependencies"]]
        actual_body = [render(line) for line in recipes[name]["body"]]
        if actual_deps != deps:
            problems.append(f"recipe `{name}` must depend on {deps}, not {actual_deps}")
        if actual_body != body:
            problems.append(f"recipe `{name}` body must be {body}, not {actual_body}")
    return problems


def run_runner(suites):
    """Runs a copy of tests/run.sh over SUITES ({dir: (exit code, marker)})."""
    with tempfile.TemporaryDirectory(prefix="pdk-action-entrypoints.") as tmp:
        tests = pathlib.Path(tmp) / "tests"
        tests.mkdir()
        shutil.copy(ROOT / "tests" / "run.sh", tests / "run.sh")
        for name, (code, marker) in suites.items():
            (tests / name).mkdir()
            (tests / name / "test_probe.sh").write_text(f"#!/bin/sh\necho {marker}\nexit {code}\n")
        return subprocess.run(["sh", str(tests / "run.sh")], capture_output=True, text=True, check=False)


def check_runner():
    problems = []
    mixed = run_runner({"a": (0, "probe-a-ran"), "b": (1, "probe-b-ran")})
    if mixed.returncode == 0:
        problems.append("tests/run.sh exits 0 when a suite fails")
    for marker in ("probe-a-ran", "probe-b-ran"):
        if marker not in mixed.stdout:
            problems.append(f"tests/run.sh did not run every suite ({marker} missing)")
    passing = run_runner({"a": (0, "probe-a-ran")})
    if passing.returncode != 0:
        problems.append("tests/run.sh exits non-zero when every suite passes")
    return problems


def main():
    problems = check_justfile() + check_runner()
    for problem in problems:
        print(f"check_entrypoints: {problem}", file=sys.stderr)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
