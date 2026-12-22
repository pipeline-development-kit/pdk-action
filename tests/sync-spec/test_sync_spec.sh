#!/bin/sh
# Tests for scripts/sync-spec.sh (the spec.lock / sync-spec contract, pdk-spec ADR 015).
# No network: a fake curl is first on PATH in every case. It records its arguments
# and fails, so a test can assert either that it was never called or exactly how.
#
# scripts/sync-spec.sh is a byte-identical copy of pdk-cli's; change it there first.
set -u
. "$(dirname -- "$0")/../lib.sh"

FIXTURE="$REPO_ROOT/tests/sync-spec/fixture"

# SHA-256 of pdk-cli's scripts/sync-spec.sh at main 6729eda (the canonical copy).
CANONICAL_SYNC_SPEC_SHA256=0b85078b6df51e6d9217218825893426880502be9e19e851c16bd6898b8a6699

# setup: builds a throwaway repo layout in $WORK with the script, a stale
# vendor/spec/ and a fixture tarball at $WORK/pdk-spec-0.1.0.tar.gz.
setup() {
  WORK=$(new_tmpdir)
  mkdir -p "$WORK/repo/scripts" "$WORK/repo/vendor/spec" "$WORK/bin"
  cp "$REPO_ROOT/scripts/sync-spec.sh" "$WORK/repo/scripts/sync-spec.sh"
  printf 'stale\n' > "$WORK/repo/vendor/spec/STALE"
  TARBALL="$WORK/pdk-spec-0.1.0.tar.gz"
  (cd "$FIXTURE" && COPYFILE_DISABLE=1 tar -cf - schema conformance) | gzip -c > "$TARBALL"
  CURL_LOG="$WORK/curl.args"
  # One argument per line; the file only exists if curl was called.
  cat > "$WORK/bin/curl" <<EOF
#!/bin/sh
for a in "\$@"; do printf '%s\n' "\$a"; done >> "$CURL_LOG"
echo "fake curl: network is not available in tests" >&2
exit 22
EOF
  chmod +x "$WORK/bin/curl"
  BEFORE=$(tree_listing "$WORK/repo/vendor/spec")
}

write_lock() {
  printf '%s\n' "$1" > "$WORK/repo/spec.lock"
}

# sync [TARBALL]: runs the script; stdout/stderr go to $WORK/out and $WORK/err.
sync() {
  if [ $# -gt 0 ]; then
    PDK_SPEC_TARBALL="$1" PATH="$WORK/bin:$PATH" sh "$WORK/repo/scripts/sync-spec.sh" \
      > "$WORK/out" 2> "$WORK/err"
  else
    (unset PDK_SPEC_TARBALL; PATH="$WORK/bin:$PATH" sh "$WORK/repo/scripts/sync-spec.sh" \
      > "$WORK/out" 2> "$WORK/err")
  fi
}

assert_vendor_untouched() {
  [ "$(tree_listing "$WORK/repo/vendor/spec")" = "$BEFORE" ] || fail "vendor/spec/ changed"
}

assert_no_curl() {
  [ ! -e "$CURL_LOG" ] || fail "curl was called with: $(tr '\n' ' ' < "$CURL_LOG")"
}

# assert_stderr TEXT: stderr contains TEXT as a fixed string.
assert_stderr() {
  grep -qF -- "$1" "$WORK/err" || fail "stderr lacks '$1'; got: $(cat "$WORK/err")"
}

script_is_the_canonical_pdk_cli_copy() {
  actual=$(sha256_of "$REPO_ROOT/scripts/sync-spec.sh")
  [ "$actual" = "$CANONICAL_SYNC_SPEC_SHA256" ] \
    || fail "scripts/sync-spec.sh ($actual) is not pdk-cli's canonical copy; change it in pdk-cli first, then re-copy"
}

unpinned_lock_is_a_noop() {
  setup
  write_lock '{"version": null, "sha256": null}'
  sync || fail "expected exit 0, got $? ($(cat "$WORK/err"))"
  [ "$(cat "$WORK/out")" = "spec.lock is unpinned; nothing to sync" ] \
    || fail "unexpected stdout: $(cat "$WORK/out")"
  assert_vendor_untouched
  assert_no_curl
}

half_pinned_lock_fails_and_leaves_vendor_untouched() {
  setup
  write_lock '{"version": "0.1.0", "sha256": null}'
  if sync "$TARBALL"; then fail "expected non-zero exit with only version set"; fi
  assert_stderr 'sync-spec: spec.lock: "sha256" must be 64 lowercase hex characters when pinned (got: null)'
  assert_vendor_untouched
  write_lock "{\"version\": null, \"sha256\": \"$(sha256_of "$TARBALL")\"}"
  if sync "$TARBALL"; then fail "expected non-zero exit with only sha256 set"; fi
  assert_stderr 'sync-spec: spec.lock: "version" must be a semver string when pinned (got: null)'
  assert_vendor_untouched
  assert_no_curl
}

missing_tarball_fails_and_leaves_vendor_untouched() {
  setup
  write_lock "{\"version\": \"0.1.0\", \"sha256\": \"$(sha256_of "$TARBALL")\"}"
  if sync "$WORK/does-not-exist.tar.gz"; then fail "expected non-zero exit"; fi
  assert_stderr "sync-spec: PDK_SPEC_TARBALL does not exist: $WORK/does-not-exist.tar.gz"
  assert_vendor_untouched
  assert_no_curl
}

checksum_mismatch_fails_and_leaves_vendor_untouched() {
  setup
  wrong=0000000000000000000000000000000000000000000000000000000000000000
  write_lock "{\"version\": \"0.1.0\", \"sha256\": \"$wrong\"}"
  if sync "$TARBALL"; then fail "expected non-zero exit"; fi
  assert_stderr "sync-spec: checksum mismatch for pdk-spec 0.1.0: spec.lock expects $wrong, tarball is $(sha256_of "$TARBALL")"
  assert_vendor_untouched
  assert_no_curl
}

uppercase_sha256_is_rejected_and_leaves_vendor_untouched() {
  setup
  upper=$(sha256_of "$TARBALL" | tr 'a-f' 'A-F')
  write_lock "{\"version\": \"0.1.0\", \"sha256\": \"$upper\"}"
  if sync "$TARBALL"; then fail "expected non-zero exit for an uppercase sha256"; fi
  assert_stderr "sync-spec: spec.lock: \"sha256\" must be 64 lowercase hex characters when pinned (got: $upper)"
  assert_vendor_untouched
  assert_no_curl
}

failed_download_requests_the_release_asset_and_leaves_vendor_untouched() {
  setup
  url=https://github.com/pipeline-development-kit/pdk-spec/releases/download/v0.1.0/pdk-spec-0.1.0.tar.gz
  write_lock "{\"version\": \"0.1.0\", \"sha256\": \"$(sha256_of "$TARBALL")\"}"
  if sync; then fail "expected non-zero exit when the download fails"; fi
  [ -f "$CURL_LOG" ] || fail "curl was not called"
  grep -qxF -- "$url" "$CURL_LOG" || fail "curl was not given $url; got: $(tr '\n' ' ' < "$CURL_LOG")"
  # The only URL-like argument is the release asset.
  [ "$(grep -c '://' "$CURL_LOG")" -eq 1 ] || fail "curl got more than one URL: $(tr '\n' ' ' < "$CURL_LOG")"
  assert_stderr "sync-spec: download failed: $url"
  assert_vendor_untouched
  [ -z "$(find "$WORK/repo/vendor" -name '.sync-spec.*')" ] || fail "temporary directory left behind"
}

matching_checksum_replaces_vendor_with_archive_contents() {
  setup
  # Multi-line lock with the keys in the other order: the parser must not depend on layout.
  write_lock "{
  \"sha256\": \"$(sha256_of "$TARBALL")\",
  \"version\": \"0.1.0\"
}"
  sync "$TARBALL" || fail "expected exit 0 ($(cat "$WORK/err"))"
  [ ! -e "$WORK/repo/vendor/spec/STALE" ] || fail "stale file survived"
  diff -r "$FIXTURE" "$WORK/repo/vendor/spec" || fail "vendor/spec/ differs from the fixture"
  [ "$(cat "$WORK/out")" = "vendored pdk-spec 0.1.0 into vendor/spec/" ] \
    || fail "unexpected stdout: $(cat "$WORK/out")"
  [ -z "$(find "$WORK/repo/vendor" -name '.sync-spec.*')" ] || fail "temporary directory left behind"
  assert_no_curl
}

run_case script_is_the_canonical_pdk_cli_copy
run_case unpinned_lock_is_a_noop
run_case half_pinned_lock_fails_and_leaves_vendor_untouched
run_case missing_tarball_fails_and_leaves_vendor_untouched
run_case checksum_mismatch_fails_and_leaves_vendor_untouched
run_case uppercase_sha256_is_rejected_and_leaves_vendor_untouched
run_case failed_download_requests_the_release_asset_and_leaves_vendor_untouched
run_case matching_checksum_replaces_vendor_with_archive_contents
finish
