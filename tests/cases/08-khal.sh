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

event_out="$(khal new "2030-01-02 10:00" "11:00" "Deep Test Event" 2>&1)" ||
  fail "khal new failed: $event_out"
assert_no_match "$event_out" 'warning|error|traceback' "khal new warning"

list_day="$(khal list 2030-01-02 2>&1)" || fail "khal list day failed: $list_day"
assert_contains "$list_day" "10:00-11:00 Deep Test Event" "khal stores and lists new event"
assert_no_match "$list_day" 'warning|error|traceback' "khal list day warning"

ics_count="$(find "$HOME/.local/share/khal/calendars/personal" -name '*.ics' | wc -l)"
[[ "$ics_count" -ge 1 ]] || fail "khal did not write an ics file"

pass "khal config, queries, event creation and storage"
