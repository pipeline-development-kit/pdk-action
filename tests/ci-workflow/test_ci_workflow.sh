#!/bin/sh
# Checks the shape of the bootstrap CI workflow (parsed with PyYAML).
set -u
. "$(dirname -- "$0")/../lib.sh"

WF="$REPO_ROOT/.github/workflows/ci.yml"

facts() {
  python3 "$REPO_ROOT/tests/ci-workflow/workflow_facts.py" "$WF" || fail "could not parse $WF"
}

workflow_exists() {
  [ -f "$WF" ] || fail "$WF does not exist"
}

triggers_on_pull_request_and_push_to_main() {
  f=$(facts)
  printf '%s\n' "$f" | grep -qx 'trigger pull_request' || fail "no pull_request trigger: $f"
  printf '%s\n' "$f" | grep -qx 'trigger push main' || fail "push trigger is not exactly main: $f"
}

job_id_is_exactly_ci() {
  jobs=$(facts | sed -n 's/^job //p')
  [ "$jobs" = "ci" ] || fail "expected exactly one job 'ci', got: $jobs"
}

runs_bootstrap_then_exactly_just_ci() {
  runs=$(facts | sed -n 's/^run ci //p' | paste -sd'|' -)
  [ "$runs" = "just bootstrap|just ci" ] \
    || fail "expected run steps 'just bootstrap' then 'just ci', got: $runs"
}

permissions_are_read_only() {
  perms=$(facts | sed -n 's/^permission //p')
  [ "$perms" = "contents read" ] || fail "expected only 'contents: read', got: $perms"
}

third_party_actions_are_pinned_to_full_shas_with_version_comments() {
  refs=$(facts | sed -n 's/^uses ci //p')
  [ -n "$refs" ] || fail "no actions used"
  for ref in $refs; do
    printf '%s\n' "$ref" | grep -Eq '^[^@ ]+@[0-9a-f]{40}$' || fail "not pinned to a full SHA: $ref"
    grep -Eq "uses: $ref # v[0-9]+\.[0-9]+\.[0-9]+\$" "$WF" || fail "no exact version comment for $ref"
  done
}

installed_tool_versions_are_pinned_exactly() {
  f=$(facts)
  printf '%s\n' "$f" | grep -Eqx 'with ci extractions/setup-just just-version [0-9]+\.[0-9]+\.[0-9]+' \
    || fail "setup-just does not pin an exact just-version: $(printf '%s\n' "$f" | grep setup-just)"
  printf '%s\n' "$f" | grep -Eqx 'with ci actions/setup-python python-version [0-9]+\.[0-9]+\.[0-9]+' \
    || fail "setup-python does not pin an exact python-version: $(printf '%s\n' "$f" | grep setup-python)"
}

steps_are_exactly_install_then_bootstrap_then_ci() {
  # Compared by uses and run together, in order, with nothing after `just ci`.
  steps=$(facts | sed -n 's/^step ci [0-9]* //p')
  expected='uses actions/checkout
uses actions/setup-python
uses extractions/setup-just
run just bootstrap
run just ci'
  [ "$steps" = "$expected" ] || fail "step sequence differs; expected:
$expected
got:
$steps"
}

ci_step_cannot_be_skipped_or_ignored() {
  f=$(facts)
  idx=$(printf '%s\n' "$f" | sed -n 's/^step ci \([0-9]*\) run just ci$/\1/p')
  [ -n "$idx" ] || fail "no 'just ci' step"
  keys=$(printf '%s\n' "$f" | sed -n "s/^stepkey ci $idx //p")
  [ -z "$keys" ] || fail "the 'just ci' step has extra keys: $keys"
  jobkeys=$(printf '%s\n' "$f" | sed -n 's/^jobkey ci //p' | grep -Ex 'if|continue-on-error|strategy' || true)
  [ -z "$jobkeys" ] || fail "job ci has keys that can skip or ignore it: $jobkeys"
  stepkeys=$(printf '%s\n' "$f" | grep -E '^stepkey ci [0-9]+ (if|continue-on-error)$' || true)
  [ -z "$stepkeys" ] || fail "a step can be skipped or ignored: $stepkeys"
}

run_case workflow_exists
run_case triggers_on_pull_request_and_push_to_main
run_case job_id_is_exactly_ci
run_case runs_bootstrap_then_exactly_just_ci
run_case permissions_are_read_only
run_case third_party_actions_are_pinned_to_full_shas_with_version_comments
run_case installed_tool_versions_are_pinned_exactly
run_case steps_are_exactly_install_then_bootstrap_then_ci
run_case ci_step_cannot_be_skipped_or_ignored
finish
