#!/bin/sh
# Proves the lint gates are active: `just lint` passes on a copy of the tree and
# fails, naming the file, when that copy gains malformed YAML, malformed JSON or a
# shell script with a syntax error. clippy, rustfmt and eslint do not apply here
# (no Rust or TypeScript); shellcheck is not used, so `sh -n` is the shell gate.
set -u
. "$(dirname -- "$0")/../lib.sh"

FIXTURES="$REPO_ROOT/tests/lint-gates/fixtures"

# copy_tree: copies the working tree (without .git) to a fresh $WS.
copy_tree() {
  WS=$(new_tmpdir)/ws
  mkdir -p "$WS"
  (cd "$REPO_ROOT" && tar -cf - --exclude ./.git .) | (cd "$WS" && tar -xf -)
}

lint() {
  (cd "$WS" && just lint) > "$WS.out" 2>&1
}

clean_tree_passes_lint() {
  copy_tree
  lint || fail "just lint failed on a clean copy: $(tail -20 "$WS.out")"
}

malformed_yaml_fails_lint() {
  copy_tree
  mkdir -p "$WS/.github/workflows"
  cp "$FIXTURES/bad.yml" "$WS/.github/workflows/probe.yml"
  if lint; then fail "just lint passed despite malformed YAML"; fi
  grep -q 'probe.yml' "$WS.out" || fail "failure does not name the file: $(tail -20 "$WS.out")"
}

malformed_json_fails_lint() {
  copy_tree
  cp "$FIXTURES/bad.json" "$WS/probe.json"
  if lint; then fail "just lint passed despite malformed JSON"; fi
  grep -q 'probe.json' "$WS.out" || fail "failure does not name the file: $(tail -20 "$WS.out")"
}

malformed_spec_lock_fails_lint() {
  copy_tree
  printf '{"version": null, "sha256": null\n' > "$WS/spec.lock"
  if lint; then fail "just lint passed despite a malformed spec.lock"; fi
  grep -q 'spec.lock' "$WS.out" || fail "failure does not name spec.lock: $(tail -20 "$WS.out")"
}

shell_syntax_error_fails_lint() {
  copy_tree
  cp "$FIXTURES/bad.sh" "$WS/scripts/probe.sh"
  if lint; then fail "just lint passed despite a shell syntax error"; fi
  grep -q 'probe.sh' "$WS.out" || fail "failure does not name the file: $(tail -20 "$WS.out")"
}

well_formed_yaml_passes_the_checker() {
  python3 "$REPO_ROOT/scripts/check_wellformed.py" "$FIXTURES/good.yml" \
    || fail "checker rejected a well-formed YAML file"
}

missing_pyyaml_fails_with_bootstrap_hint() {
  # A yaml module that fails to import stands in for an environment without PyYAML.
  shadow=$(new_tmpdir)
  printf 'raise ImportError("simulated: PyYAML not installed")\n' > "$shadow/yaml.py"
  if out=$(PYTHONPATH="$shadow" python3 "$REPO_ROOT/scripts/check_wellformed.py" "$FIXTURES/good.yml" 2>&1); then
    fail "checker passed without PyYAML"
  fi
  printf '%s\n' "$out" | grep -qF 'PyYAML is not installed; run `just bootstrap`' \
    || fail "no bootstrap hint: $out"
}

run_case clean_tree_passes_lint
run_case malformed_yaml_fails_lint
run_case malformed_json_fails_lint
run_case malformed_spec_lock_fails_lint
run_case shell_syntax_error_fails_lint
run_case well_formed_yaml_passes_the_checker
run_case missing_pyyaml_fails_with_bootstrap_hint
finish
