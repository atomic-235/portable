#!/usr/bin/env bash
# shellcheck source=tests/lib.sh
source "$TESTS_DIR/lib.sh"

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/repo"
cd "$T/repo" || fail "cannot cd to test repo"
git init -q
git config user.email test@example.invalid
git config user.name "Portable Test"
echo "hello" >file.txt
git add file.txt
git commit -qm init
echo "change" >>file.txt

sock="lazygit-probe-$$"
env -u TMUX tmux -L "$sock" -f /dev/null \
  new-session -d -s probe -x 140 -y 40 \
  "bash -lc 'cd $T/repo && lazygit --debug; sleep 5'" ||
  fail "could not start lazygit probe session"

sleep 3
screen="$(tmux -L "$sock" capture-pane -p -t probe -S - 2>&1)"
tmux -L "$sock" kill-server 2>/dev/null || true
echo "$screen"

assert_contains "$screen" "Status" "lazygit did not render status panel"
assert_contains "$screen" "file.txt" "lazygit did not render repository files"
assert_no_match "$screen" 'error|panic|failed to load' "lazygit rendered an error"

devlog="$HOME/.local/state/lazygit/development.log"
assert_file "$devlog"
if grep -qiE 'level=(error|fatal)|error loading config|failed to (load|parse)' "$devlog"; then
  fail "lazygit development log has errors: $(grep -iE 'level=(error|fatal)|error loading config|failed to (load|parse)' "$devlog" | tail -10)"
fi

pass "lazygit launches with config and renders repository"
