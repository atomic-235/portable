#!/usr/bin/env bash
# shellcheck source=tests/lib.sh
source "$TESTS_DIR/lib.sh"

list_out="$(khal printcalendars 2>&1)" || fail "khal printcalendars failed: $list_out"
assert_contains "$list_out" "personal"
assert_no_match "$list_out" 'warning|error|traceback' "khal printcalendars warning"

today_out="$(khal list today 2>&1)" || fail "khal list today failed: $today_out"
assert_no_match "$today_out" 'warning|error|traceback' "khal list warning"
[[ -d "$HOME/.local/share/khal/calendars/personal" ]] ||
  fail "khal calendar directory missing"

pass "khal config and queries"
