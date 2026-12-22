#!/bin/sh
# Checks the justfile provides the standard recipes (pdk spec, "Standard commands").
set -u
. "$(dirname -- "$0")/../lib.sh"

J="$REPO_ROOT/justfile"
RECIPES="$REPO_ROOT/tests/justfile/recipes.py"

# recipes MODE [RECIPE]: queries the justfile's JSON dump (see recipes.py).
recipes() {
  just --justfile "$J" --dump --dump-format json | python3 "$RECIPES" "$@"
}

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

ci_closure_never_reaches_bootstrap_or_pip() {
  closure=$(recipes closure ci)
  [ -n "$closure" ] || fail "could not read the dependency closure of ci"
  for r in $closure; do
    [ "$r" != bootstrap ] || fail "ci reaches bootstrap through its dependencies: $(echo $closure)"
    body=$(recipes body "$r")
    if printf '%s\n' "$body" | grep -Eq 'bootstrap|pip'; then
      fail "recipe '$r' (reached from ci) calls bootstrap or pip: $body"
    fi
  done
}

# Guards the `lint` line from the `test` path: the lint gates cannot report their own silencing.
lint_recipe_is_exactly_the_lint_script() {
  body=$(recipes body lint)
  [ "$body" = "sh scripts/lint.sh" ] || fail "lint body is not exactly 'sh scripts/lint.sh': $body"
  deps=$(recipes deps lint)
  [ -z "$deps" ] || fail "lint has dependencies: $deps"
}

lint_script_runs_the_entry_point_check() {
  grep -Eq '^python3 scripts/check_entrypoints.py( |$)' "$REPO_ROOT/scripts/lint.sh" \
    || fail "scripts/lint.sh does not run scripts/check_entrypoints.py unconditionally"
}

test_all_depends_on_test() {
  deps=$(recipes deps test-all)
  printf '%s\n' "$deps" | grep -qx test || fail "test-all does not depend on test (deps: $deps)"
}

no_recipe_swallows_failures() {
  # `|| ...`, `; true`, `exit 0` or a leading `-` (just's ignore-errors prefix) can hide a failure.
  bad=$(recipes all-bodies | grep -E '\|\||; *true|exit 0|^[a-z-]+: @?-' || true)
  [ -z "$bad" ] || fail "a recipe body can hide a failure: $bad"
}

sync_spec_recipe_invokes_the_script() {
  body=$(recipes body sync-spec)
  [ "$body" = "@sh scripts/sync-spec.sh" ] || fail "sync-spec body is not exactly '@sh scripts/sync-spec.sh': $body"
}

sync_spec_recipe_vendors_a_pinned_release() {
  copy=$(copy_repo)
  bin=$(new_tmpdir)
  tarball="$bin/pdk-spec-0.1.0.tar.gz"
  fixture_tarball "$tarball"
  fake_curl "$bin" "$bin/curl.args"
  printf '{"version": "0.1.0", "sha256": "%s"}\n' "$(sha256_of "$tarball")" > "$copy/spec.lock"
  out=$(cd "$copy" && PDK_SPEC_TARBALL="$tarball" PATH="$bin:$PATH" just sync-spec 2>&1) \
    || fail "just sync-spec failed: $out"
  diff -r "$REPO_ROOT/tests/sync-spec/fixture" "$copy/vendor/spec" > /dev/null \
    || fail "vendor/spec/ in the copy is not the fixture release"
  [ ! -e "$bin/curl.args" ] || fail "curl was called"
}

# copy_with_only_suite BODY: prints a copy of the tree whose only test suite is
# tests/zz/test_probe.sh with BODY. Removing the real suites avoids recursion.
copy_with_only_suite() {
  copy=$(copy_repo)
  for d in "$copy"/tests/*/; do rm -rf "$d"; done
  mkdir -p "$copy/tests/zz"
  printf '#!/bin/sh\n%s\n' "$1" > "$copy/tests/zz/test_probe.sh"
  printf '%s\n' "$copy"
}

failing_suite_fails_test_all_and_ci() {
  copy=$(copy_with_only_suite 'echo "probe suite fails"; exit 1')
  if (cd "$copy" && just test-all) > /dev/null 2>&1; then fail "just test-all passed with a failing suite"; fi
  if (cd "$copy" && just ci) > /dev/null 2>&1; then fail "just ci passed with a failing suite"; fi
}

passing_suite_is_actually_run_by_ci() {
  copy=$(copy_with_only_suite 'echo "probe suite ran"; exit 0')
  out=$(cd "$copy" && just ci 2>&1) || fail "just ci failed with only a passing suite: $out"
  printf '%s\n' "$out" | grep -q 'probe suite ran' || fail "just ci did not run the suite: $out"
}

run_case justfile_exists
run_case justfile_defines_every_standard_recipe
run_case ci_runs_lint_then_test_all_and_never_bootstrap
run_case bootstrap_installs_the_pinned_dev_requirements
run_case placeholder_recipes_print_and_exit_zero
run_case sync_spec_recipe_runs_the_script
run_case test_recipe_runs_the_shell_suites
run_case ci_closure_never_reaches_bootstrap_or_pip
run_case lint_recipe_is_exactly_the_lint_script
run_case lint_script_runs_the_entry_point_check
run_case test_all_depends_on_test
run_case no_recipe_swallows_failures
run_case sync_spec_recipe_invokes_the_script
run_case sync_spec_recipe_vendors_a_pinned_release
run_case failing_suite_fails_test_all_and_ci
run_case passing_suite_is_actually_run_by_ci
finish
