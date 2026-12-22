#!/bin/sh
# Property test for scripts/sync-spec.sh:
#
#   vendor/spec/ changes if and only if spec.lock is fully pinned (a semver
#   version and a 64-character lowercase-hex SHA-256; uppercase is rejected) matching an
#   existing tarball that holds schema/ and conformance/ at its root. When it
#   changes, it holds exactly that archive's contents and the script exits 0;
#   otherwise the script exits non-zero and vendor/spec/ is byte-for-byte untouched.
#
# Inputs are generated from a fixed seed so every run checks the same cases.
# No network: a stub curl that fails is first on PATH.
set -u
. "$(dirname -- "$0")/../lib.sh"

SEED=20261222
CASES=80
FIXTURE="$REPO_ROOT/tests/sync-spec/fixture"

SHARED=$(new_tmpdir)
mkdir -p "$SHARED/bin" "$SHARED/noschema"
cat > "$SHARED/bin/curl" <<EOF
#!/bin/sh
printf '%s\n' "\$*" >> "$SHARED/curl.args"
exit 22
EOF
chmod +x "$SHARED/bin/curl"

# Tarballs: a good one, one without schema/, and a truncated (corrupt) copy of the good one.
(cd "$FIXTURE" && COPYFILE_DISABLE=1 tar -cf - schema conformance) | gzip -c > "$SHARED/good.tar.gz"
cp -R "$FIXTURE/conformance" "$SHARED/noschema/conformance"
(cd "$SHARED/noschema" && COPYFILE_DISABLE=1 tar -cf - conformance) | gzip -c > "$SHARED/noschema.tar.gz"
size=$(wc -c < "$SHARED/good.tar.gz" | tr -d ' ')
head -c $((size / 2)) "$SHARED/good.tar.gz" > "$SHARED/corrupt.tar.gz"

NEAR_MISSES=11

# One generated case per line: version-choice sha-choice tarball-choice random-hex.
generate() {
  awk -v seed="$SEED" -v n="$CASES" 'BEGIN {
    srand(seed)
    for (i = 0; i < n; i++) {
      hex = ""
      for (j = 0; j < 64; j++) hex = hex substr("0123456789abcdef", int(rand() * 16) + 1, 1)
      # Bias towards the valid choice (0) for sha and tarball so both outcomes are common.
      v = int(rand() * 5)
      s = int(rand() * 8); s = (s < 3) ? 0 : s - 2
      t = int(rand() * 6); t = (t < 3) ? 0 : t - 2
      printf "%d %d %d %s\n", v, s, t, hex
    }
    # Near misses: every invalid choice once with the other two valid, so each
    # rejection path is exercised whatever the seed produces.
    for (v = 2; v <= 4; v++) printf "%d 0 0 %s\n", v, hex
    for (s = 1; s <= 5; s++) printf "0 %d 0 %s\n", s, hex
    for (t = 1; t <= 3; t++) printf "0 0 %d %s\n", t, hex
  }'
}

# version_json CHOICE: prints the version member (or nothing when missing); sets VERSION_OK.
version_json() {
  case "$1" in
    0) VERSION_OK=1; printf '"version": "0.1.0"' ;;
    1) VERSION_OK=1; printf '"version": "1.2.3-rc.1+build.5"' ;;
    2) VERSION_OK=0; printf '"version": null' ;;
    3) VERSION_OK=0; printf '"version": "v0.1"' ;;
    4) VERSION_OK=0 ;;
  esac
}

# sha_json CHOICE TARBALL RANDOM_HEX: prints the sha256 member (or nothing); sets SHA_OK.
sha_json() {
  real=""
  [ -f "$2" ] && real=$(sha256_of "$2")
  case "$1" in
    0) SHA_OK=$([ -n "$real" ] && echo 1 || echo 0); printf '"sha256": "%s"' "${real:-$3}" ;;
    1) SHA_OK=0
       printf '"sha256": "%s"' "$(printf '%s' "${real:-$3}" | tr 'a-f' 'A-F')" ;;
    2) SHA_OK=0; printf '"sha256": "%s"' "$3" ;;
    3) SHA_OK=0; printf '"sha256": null' ;;
    4) SHA_OK=0; printf '"sha256": "%s"' "$(printf '%s' "${real:-$3}" | cut -c1-63)" ;;
    5) SHA_OK=0 ;;
  esac
}

# tarball_for CHOICE: prints the tarball path; sets ARCHIVE_OK.
tarball_for() {
  case "$1" in
    0) ARCHIVE_OK=1; printf '%s' "$SHARED/good.tar.gz" ;;
    1) ARCHIVE_OK=0; printf '%s' "$SHARED/noschema.tar.gz" ;;
    2) ARCHIVE_OK=0; printf '%s' "$SHARED/corrupt.tar.gz" ;;
    3) ARCHIVE_OK=0; printf '%s' "$SHARED/does-not-exist.tar.gz" ;;
  esac
}

vendor_changes_iff_lock_matches_a_valid_tarball() {
  i=0
  generate > "$SHARED/cases"
  while read -r vc sc tc hex; do
    i=$((i + 1))
    work=$(new_tmpdir)
    mkdir -p "$work/repo/scripts" "$work/repo/vendor/spec/schema"
    cp "$REPO_ROOT/scripts/sync-spec.sh" "$work/repo/scripts/sync-spec.sh"
    printf 'stale\n' > "$work/repo/vendor/spec/STALE"
    printf 'old\n' > "$work/repo/vendor/spec/schema/old.json"
    before=$(tree_listing "$work/repo/vendor/spec")

    tarball=$(tarball_for "$tc")
    # Command substitution runs in a subshell, so recompute the flags here.
    tarball_for "$tc" > /dev/null
    v=$(version_json "$vc"); version_json "$vc" > /dev/null
    s=$(sha_json "$sc" "$tarball" "$hex"); sha_json "$sc" "$tarball" "$hex" > /dev/null
    members=$(printf '%s\n%s\n' "$v" "$s" | sed '/^$/d' | paste -sd, -)
    printf '{%s}\n' "$members" > "$work/repo/spec.lock"

    expect_ok=$((VERSION_OK * SHA_OK * ARCHIVE_OK))
    label="case $i (version=$vc sha=$sc tarball=$tc): $(cat "$work/repo/spec.lock")"

    if PDK_SPEC_TARBALL="$tarball" PATH="$SHARED/bin:$PATH" \
        sh "$work/repo/scripts/sync-spec.sh" > "$work/out" 2> "$work/err"; then
      status=0
    else
      status=1
    fi
    [ ! -e "$SHARED/curl.args" ] || fail "$label: curl was called with: $(cat "$SHARED/curl.args")"

    # A lock with both fields null is the documented no-op; it never counts as pinned.
    if [ "$expect_ok" -eq 1 ]; then
      [ "$status" -eq 0 ] || fail "$label: expected success, got: $(cat "$work/err")"
      diff -r "$FIXTURE" "$work/repo/vendor/spec" > /dev/null \
        || fail "$label: vendor/spec/ is not exactly the archive contents"
    else
      if [ "$vc" -eq 2 ] && [ "$sc" -eq 3 ]; then
        [ "$status" -eq 0 ] || fail "$label: unpinned lock should be a no-op"
      else
        [ "$status" -ne 0 ] || fail "$label: expected failure, got exit 0"
      fi
      [ "$(tree_listing "$work/repo/vendor/spec")" = "$before" ] \
        || fail "$label: vendor/spec/ changed"
    fi
    [ -z "$(find "$work/repo/vendor" -name '.sync-spec.*')" ] \
      || fail "$label: temporary directory left behind"
    rm -rf "$work"
  done < "$SHARED/cases"
  [ "$i" -eq $((CASES + NEAR_MISSES)) ] || fail "generated $i cases, expected $((CASES + NEAR_MISSES))"
}

generated_cases_cover_both_outcomes() {
  # Guards the generator: a seed that only produced failures would prove nothing.
  generate > "$SHARED/cases"
  ok=$(awk '$1 <= 1 && $2 == 0 && $3 == 0' "$SHARED/cases" | wc -l | tr -d ' ')
  [ "$ok" -ge 3 ] || fail "only $ok generated cases expect success"
  [ "$ok" -le $((CASES - 10)) ] || fail "only $((CASES - ok)) generated cases expect failure"
  for miss in '2 0 0' '3 0 0' '4 0 0' '0 1 0' '0 2 0' '0 3 0' '0 4 0' '0 5 0' '0 0 1' '0 0 2' '0 0 3'; do
    grep -q "^$miss " "$SHARED/cases" || fail "near miss '$miss' not generated"
  done
}

run_case generated_cases_cover_both_outcomes
run_case vendor_changes_iff_lock_matches_a_valid_tarball
finish
