#!/usr/bin/env bash
# shellcheck source=tests/lib.sh
source "$TESTS_DIR/lib.sh"

with-jail --help >/dev/null 2>&1 || fail "with-jail --help failed"

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/proj"
cd "$T/proj" || fail "cannot cd to test project"

out="$(timeout 30 with-jail echo jail-ok 2>&1)" || fail "with-jail failed: $out"
assert_eq "$out" "jail-ok" "with-jail command output"

out="$(FOO_SECRET=leaked timeout 30 with-jail printenv FOO_SECRET 2>&1 || true)"
assert_eq "$out" "" "with-jail should strip secret-looking env vars"

pass "with-jail sandbox runs a command and strips secrets"
