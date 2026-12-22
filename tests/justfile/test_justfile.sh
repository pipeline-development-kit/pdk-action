#!/bin/sh
# Checks the justfile provides the standard recipes (pdk spec, "Standard commands").
set -u
. "$(dirname -- "$0")/../lib.sh"

J="$REPO_ROOT/justfile"

justfile_exists() {
  [ -f "$J" ] || fail "justfile missing"
}

justfile_defines_every_standard_recipe() {
  recipes=" $(just --justfile "$J" --summary) "
  for r in bootstrap test test-all golden e2e mutants lint ci sync-spec; do
    case "$recipes" in
      *" $r "*) ;;
      *) fail "recipe '$r' missing (have:$recipes)" ;;
    esac
  done
}

ci_runs_lint_then_test_all_and_never_bootstrap() {
  # CI installs tools with `just bootstrap` as its own step, then runs exactly `just ci`.
  show=$(just --justfile "$J" --show ci)
  first=$(printf '%s\n' "$show" | grep -E '^ci:')
  [ "$first" = "ci: lint test-all" ] || fail "expected 'ci: lint test-all', got: $first"
  if printf '%s\n' "$show" | grep -q bootstrap; then fail "ci mentions bootstrap: $show"; fi
}

bootstrap_installs_the_pinned_dev_requirements() {
  just --justfile "$J" --show bootstrap | grep -q 'python3 -m pip install -r requirements-dev.txt' \
    || fail "bootstrap does not install requirements-dev.txt: $(just --justfile "$J" --show bootstrap)"
}

placeholder_recipes_print_and_exit_zero() {
  for r in e2e mutants golden; do
    out=$(cd "$REPO_ROOT" && just "$r" 2>&1) || fail "just $r exited non-zero: $out"
    printf '%s\n' "$out" | grep -q "nothing to .* yet" || fail "just $r did not say it has nothing to do: $out"
  done
}

sync_spec_recipe_runs_the_script() {
  out=$(cd "$REPO_ROOT" && just sync-spec 2>&1) || fail "just sync-spec exited non-zero: $out"
  [ "$out" = "spec.lock is unpinned; nothing to sync" ] || fail "unexpected output: $out"
}

test_recipe_runs_the_shell_suites() {
  just --justfile "$J" --show test | grep -q 'sh tests/run.sh' || fail "test does not run tests/run.sh"
}

run_case justfile_exists
run_case justfile_defines_every_standard_recipe
run_case ci_runs_lint_then_test_all_and_never_bootstrap
run_case bootstrap_installs_the_pinned_dev_requirements
run_case placeholder_recipes_print_and_exit_zero
run_case sync_spec_recipe_runs_the_script
run_case test_recipe_runs_the_shell_suites
finish
