#!/bin/sh
# Checks repository-level files required by WP-01.
set -u
. "$(dirname -- "$0")/../lib.sh"

# SHA-256 of https://www.apache.org/licenses/LICENSE-2.0.txt verbatim (the file pdk-cli commits).
APACHE_2_0_SHA256=cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30

license_is_apache_2_0() {
  f="$REPO_ROOT/LICENSE"
  [ -f "$f" ] || fail "LICENSE missing"
  grep -q '^ *Apache License$' "$f" || fail "not the Apache License"
  grep -q '^ *Version 2.0, January 2004$' "$f" || fail "not version 2.0"
  [ "$(sha256_of "$f")" = "$APACHE_2_0_SHA256" ] \
    || fail "LICENSE is not the verbatim Apache-2.0 text"
}

spec_lock_is_committed_unpinned() {
  f="$REPO_ROOT/spec.lock"
  [ -f "$f" ] || fail "spec.lock missing"
  flat=$(tr -d ' \t\n\r' < "$f")
  case "$flat" in
    '{"version":null,"sha256":null}') ;;
    *) fail "spec.lock is not unpinned: $flat" ;;
  esac
}

no_action_yml_at_root() {
  # The composite action arrives in WP24; until then the repo must not look Marketplace-ready.
  for f in action.yml action.yaml; do
    [ ! -e "$REPO_ROOT/$f" ] || fail "$f exists at the repository root before WP24"
  done
}

readme_points_to_the_licence() {
  f="$REPO_ROOT/README.md"
  if grep -q 'added in work package 01' "$f"; then fail "README still says the LICENSE is to come"; fi
  grep -q '\[`LICENSE`\](LICENSE)' "$f" || fail "README does not link to LICENSE"
}

sync_spec_is_documented_as_a_copy_of_pdk_cli() {
  grep -q 'scripts/sync-spec.sh` is a byte-identical copy of pdk-cli' "$REPO_ROOT/README.md" \
    || fail "README does not say scripts/sync-spec.sh is a copy of pdk-cli's"
}

readme_states_the_supported_pdk_spec_range() {
  # The spec ("How the repositories fit together") requires each README to carry it.
  grep -qF 'Supported `pdk-spec` versions: none yet; `spec.lock` is unpinned until v0.1.0.' "$REPO_ROOT/README.md" \
    || fail "README does not state the supported pdk-spec range"
}

pyyaml_is_pinned_exactly() {
  f="$REPO_ROOT/requirements-dev.txt"
  [ -f "$f" ] || fail "requirements-dev.txt missing"
  [ "$(grep -Ev '^[[:space:]]*(#|$)' "$f")" = "PyYAML==6.0.3" ] \
    || fail "requirements-dev.txt must pin exactly PyYAML==6.0.3, got: $(cat "$f")"
}

run_case license_is_apache_2_0
run_case spec_lock_is_committed_unpinned
run_case no_action_yml_at_root
run_case readme_points_to_the_licence
run_case sync_spec_is_documented_as_a_copy_of_pdk_cli
run_case readme_states_the_supported_pdk_spec_range
run_case pyyaml_is_pinned_exactly
finish
