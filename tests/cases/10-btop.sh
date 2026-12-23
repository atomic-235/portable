#!/usr/bin/env bash
# shellcheck source=tests/lib.sh
source "$TESTS_DIR/lib.sh"

version_out="$(btop --version 2>&1)" || fail "btop --version failed"
assert_contains "$version_out" "btop"

sock="btop-probe-$$"
env -u TMUX tmux -L "$sock" -f /dev/null \
  new-session -d -s probe -x 120 -y 35 "bash -lc 'btop; sleep 5'" ||
  fail "could not start btop probe session"

sleep 2
screen="$(tmux -L "$sock" capture-pane -p -t probe -S - 2>&1)"
tmux -L "$sock" kill-server 2>/dev/null || true
echo "$screen"

assert_contains "$screen" "cpu" "btop did not render cpu panel"
assert_contains "$screen" "proc" "btop did not render process panel"
assert_no_match "$screen" 'error|unknown argument|failed' "btop rendered an error"

pass "btop launches with config and renders"
