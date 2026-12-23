#!/usr/bin/env bash
# shellcheck source=tests/lib.sh
source "$TESTS_DIR/lib.sh"

sock="yazi-probe-$$"
env -u TMUX tmux -L "$sock" -f /dev/null \
  new-session -d -s probe -x 120 -y 35 \
  "bash -lc 'cd /root/portable && yazi; sleep 5'" ||
  fail "could not start yazi probe session"

sleep 2
screen="$(tmux -L "$sock" capture-pane -p -t probe -S - 2>&1)"
tmux -L "$sock" kill-server 2>/dev/null || true
echo "$screen"

assert_contains "$screen" "portable" "yazi did not render the project directory"
assert_no_match "$screen" 'error:|parse error|panicked|failed to' \
  "yazi rendered an error"

pass "yazi launches with config and renders directory"
