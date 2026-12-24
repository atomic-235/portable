#!/usr/bin/env bash
# shellcheck source=tests/lib.sh
source "$TESTS_DIR/lib.sh"

sock="tmux-config-$$"
out="$(env -u TMUX tmux -L "$sock" new-session -d -s check "sleep 60" 2>&1)" ||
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
assert_eq "$(tmux -L "$sock" show-options -g -v status)" "off" "tmux status bar off"
assert_eq "$(tmux -L "$sock" show-options -g -v extended-keys)" "always" "tmux extended-keys"
assert_eq "$(tmux -L "$sock" show-options -g -v extended-keys-format)" "csi-u" \
  "tmux extended-keys-format"
assert_eq "$(tmux -L "$sock" show-options -s -v escape-time)" "0" "tmux escape-time"

keys="$(tmux -L "$sock" list-keys 2>&1)"
assert_contains "$keys" "copy-pipe-and-cancel" "tmux copy-mode yank binding exists"
assert_contains "$keys" "tmux-sessionizer" "tmux project sessionizer binding exists"
assert_contains "$keys" "choose-tree" "tmux window chooser binding exists"
assert_contains "$keys" "source-file" "tmux manual .tmux source binding exists"
assert_contains "$keys" "send-keys -H 1b 5b 39 3b 36 75" "tmux Ctrl-Tab csi-u binding exists"

probe="$(mktemp)"
trap 'rm -f "$probe"; tmux -L "$sock" kill-server 2>/dev/null || true' EXIT
tmux -L "$sock" new-window -d -t check -n probe "printf probe-ok > '$probe'; sleep 5"
for _ in $(seq 1 50); do
  [[ -s "$probe" ]] && break
  sleep 0.1
done
assert_eq "$(cat "$probe" 2>/dev/null)" "probe-ok" "tmux spawns configured window command"

pass "tmux config, keybindings and window spawning"
