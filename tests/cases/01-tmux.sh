#!/usr/bin/env bash
# shellcheck source=tests/lib.sh
source "$TESTS_DIR/lib.sh"

sock="tmux-config-$$"
out="$(env -u TMUX tmux -L "$sock" new-session -d -s check "sleep 3" 2>&1)" ||
  fail "tmux new-session failed: $out"

messages="$(tmux -L "$sock" show-messages 2>&1)"
echo "$messages"
if grep -qiE 'invalid option|unknown option|error|usage' <<<"$messages"; then
  tmux -L "$sock" kill-server 2>/dev/null || true
  fail "tmux config reported errors: $messages"
fi

assert_eq "$(tmux -L "$sock" show-options -g -v default-terminal)" "tmux-256color" \
  "tmux default-terminal"
assert_eq "$(tmux -L "$sock" show-options -g -v @tokyo-night-tmux_theme)" "night" \
  "tokyo-night theme"
assert_eq "$(tmux -L "$sock" show-options -g -v @tokyo-night-tmux_transparent)" "0" \
  "tokyo-night transparent default"

tmux -L "$sock" kill-server 2>/dev/null || true
pass "tmux config loads without errors"
