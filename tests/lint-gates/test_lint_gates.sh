#!/bin/sh
# Proves the lint gates are active: `just lint` passes on a copy of the tree and
# fails, naming the file, when that copy gains malformed YAML (.yml or .yaml, any
# document of a multi-document file), malformed JSON or a shell syntax error,
# wherever in the tree the file sits. clippy, rustfmt and eslint do not apply here
# (no Rust or TypeScript); shellcheck is not used, so `sh -n` is the shell gate.
set -u
. "$(dirname -- "$0")/../lib.sh"

FIXTURES="$REPO_ROOT/tests/lint-gates/fixtures"

# copy_tree: sets WS to a fresh copy of the working tree.
copy_tree() {
  WS=$(copy_repo)
}

lint() {
  (cd "$WS" && just lint) > "$WS.out" 2>&1
}

# probe FIXTURE RELATIVE_PATH: puts FIXTURE at RELATIVE_PATH in a fresh copy and
# asserts `just lint` fails and names that path.
probe() {
  copy_tree
  mkdir -p "$WS/$(dirname -- "$2")"
  cp "$FIXTURES/$1" "$WS/$2"
  if lint; then fail "just lint passed despite a broken $2"; fi
  grep -qF -- "$2" "$WS.out" || fail "failure does not name $2: $(tail -20 "$WS.out")"
}

clean_tree_passes_lint() {
  copy_tree
  lint || fail "just lint failed on a clean copy: $(tail -20 "$WS.out")"
}

malformed_yaml_fails_lint() {
  probe bad.yml .github/workflows/probe.yml
}

malformed_yaml_with_yaml_extension_fails_lint() {
  probe bad.yml .github/workflows/probe.yaml
}

malformed_second_yaml_document_fails_lint() {
  probe bad-multidoc.yml config/multi.yml
}

malformed_json_fails_lint() {
  probe bad.json probe.json
}

malformed_json_under_vendor_fails_lint() {
  probe bad.json vendor/spec/x/probe.json
}

malformed_json_under_docs_fails_lint() {
  probe bad.json docs/x/probe.json
}

malformed_yaml_under_tests_fails_lint() {
  probe bad.yml tests/x/probe.yml
}

malformed_file_in_a_path_with_spaces_fails_lint() {
  probe bad.json "dir with spaces/probe file.json"
}

well_formed_files_in_a_path_with_spaces_pass_lint() {
  copy_tree
  mkdir -p "$WS/dir with spaces"
  cp "$FIXTURES/good.yml" "$WS/dir with spaces/good file.yml"
  printf '#!/bin/sh\necho fine\n' > "$WS/dir with spaces/good script.sh"
  lint || fail "just lint failed on well-formed files in a path with spaces: $(tail -20 "$WS.out")"
}

malformed_spec_lock_fails_lint() {
  copy_tree
  printf '{"version": null, "sha256": null\n' > "$WS/spec.lock"
  if lint; then fail "just lint passed despite a malformed spec.lock"; fi
  grep -q 'spec.lock' "$WS.out" || fail "failure does not name spec.lock: $(tail -20 "$WS.out")"
}

shell_syntax_error_fails_lint() {
  probe bad.sh scripts/probe.sh
}

shell_syntax_error_under_tests_fails_lint() {
  probe bad.sh tests/x/probe.sh
}

well_formed_yaml_passes_the_checker() {
  python3 "$REPO_ROOT/scripts/check_wellformed.py" "$FIXTURES/good.yml" "$FIXTURES/good-multidoc.yml" \
    || fail "checker rejected well-formed YAML"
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

lint_script_has_no_shellcheck_suppressions() {
  if grep -n 'shellcheck disable' "$REPO_ROOT/scripts/lint.sh"; then
    fail "scripts/lint.sh suppresses shellcheck; fix the code instead"
  fi
}

run_case clean_tree_passes_lint
run_case malformed_yaml_fails_lint
run_case malformed_yaml_with_yaml_extension_fails_lint
run_case malformed_second_yaml_document_fails_lint
run_case malformed_json_fails_lint
run_case malformed_json_under_vendor_fails_lint
run_case malformed_json_under_docs_fails_lint
run_case malformed_yaml_under_tests_fails_lint
run_case malformed_file_in_a_path_with_spaces_fails_lint
run_case well_formed_files_in_a_path_with_spaces_pass_lint
run_case malformed_spec_lock_fails_lint
run_case shell_syntax_error_fails_lint
run_case shell_syntax_error_under_tests_fails_lint
run_case well_formed_yaml_passes_the_checker
run_case missing_pyyaml_fails_with_bootstrap_hint
run_case lint_script_has_no_shellcheck_suppressions
finish
