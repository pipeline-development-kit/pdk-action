# Shared helpers for the shell test suites. POSIX sh; source, do not execute.

TESTS_FAILED=0
TESTS_RUN=0

# Absolute path of the repository root.
REPO_ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/../.." && pwd)

# fail MESSAGE: reports an assertion failure and ends the current case.
# Cases run in a subshell (see run_case), so exit only ends that case.
fail() {
  printf '    assertion failed: %s\n' "$*" >&2
  exit 1
}

# run_case NAME: runs the shell function NAME in a subshell and records the result.
run_case() {
  TESTS_RUN=$((TESTS_RUN + 1))
  # Not inside `if`: the shell ignores set -e in a condition context.
  (set -e; "$1")
  if [ $? -eq 0 ]; then
    printf 'ok     %s\n' "$1"
  else
    printf 'FAILED %s\n' "$1"
    TESTS_FAILED=$((TESTS_FAILED + 1))
  fi
}

finish() {
  printf '%s: %d run, %d failed\n' "$(basename -- "$0")" "$TESTS_RUN" "$TESTS_FAILED"
  [ "$TESTS_FAILED" -eq 0 ]
}

# sha256_of FILE: prints the lowercase hex SHA-256 of FILE.
sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | cut -d' ' -f1
  else
    shasum -a 256 "$1" | cut -d' ' -f1
  fi
}

# tree_listing DIR: prints a stable listing of every path and file hash under DIR.
tree_listing() {
  (
    cd "$1" || exit 1
    find . -print | LC_ALL=C sort | while IFS= read -r p; do
      if [ -f "$p" ]; then
        printf '%s %s\n' "$p" "$(sha256_of "$p")"
      else
        printf '%s\n' "$p"
      fi
    done
  )
}

# All temporary directories live under TEST_TMP, which is removed on exit.
TEST_TMP=$(mktemp -d "${TMPDIR:-/tmp}/pdk-test.XXXXXX")
trap 'rm -rf "$TEST_TMP"' EXIT

# new_tmpdir: prints a fresh temporary directory under TEST_TMP.
new_tmpdir() {
  mktemp -d "$TEST_TMP/case.XXXXXX"
}

# copy_repo: copies the working tree (without .git) into a fresh directory under
# TEST_TMP and prints its path. Tests that change files work on such a copy.
copy_repo() {
  _dest=$(new_tmpdir)/repo
  mkdir -p "$_dest"
  (cd "$REPO_ROOT" && tar -cf - --exclude ./.git .) | (cd "$_dest" && tar -xf -)
  printf '%s\n' "$_dest"
}

# fixture_tarball DEST: writes a pdk-spec release tarball built from the sync-spec fixture.
fixture_tarball() {
  (cd "$REPO_ROOT/tests/sync-spec/fixture" && COPYFILE_DISABLE=1 tar -cf - schema conformance) \
    | gzip -c > "$1"
}

# fake_curl DIR LOG: writes a curl into DIR that appends its arguments to LOG and fails.
fake_curl() {
  {
    printf '#!/bin/sh\n'
    printf 'for a in "$@"; do printf "%%s\\n" "$a"; done >> "%s"\n' "$2"
    printf 'echo "fake curl: network is not available in tests" >&2\n'
    printf 'exit 22\n'
  } > "$1/curl"
  chmod +x "$1/curl"
}
