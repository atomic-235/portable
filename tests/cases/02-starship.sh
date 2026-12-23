#!/usr/bin/env bash
# shellcheck source=tests/lib.sh
source "$TESTS_DIR/lib.sh"

out="$(cd /tmp && starship explain 2>&1)" || fail "starship explain failed: $out"
assert_contains "$out" "breakdown of your prompt"
assert_no_match "$out" 'error|warn|failed|parse' "starship explain reported a problem"

init="$(starship init bash 2>&1)" || fail "starship init bash failed"
assert_contains "$init" "starship"
assert_no_match "$init" 'error|warning|failed' "starship init reported a problem"

pass "starship config and init"
