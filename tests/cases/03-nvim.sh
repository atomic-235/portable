#!/usr/bin/env bash
# shellcheck source=tests/lib.sh
source "$TESTS_DIR/lib.sh"

start_log="$(mktemp)"
health_log="$(mktemp)"
health_file="$(mktemp)"
trap 'rm -f "$start_log" "$health_log" "$health_file" "$health_file.filtered"' EXIT

timeout 600 nvim --headless +qa </dev/null >"$start_log" 2>&1 ||
  fail "nvim headless startup failed: $(tail -30 "$start_log")"
if grep -qE 'Error|E[0-9]+:|Failed to clone|Could not load' "$start_log"; then
  fail "nvim startup log has errors: $(grep -nE 'Error|E[0-9]+:|Failed to clone|Could not load' "$start_log" | head -20)"
fi

plugin_count="$(find "$HOME/.local/share/nvim/lazy" -mindepth 1 -maxdepth 1 -type d | wc -l)"
[[ "$plugin_count" -ge 50 ]] || fail "expected nvim plugins installed, found $plugin_count"

env -u TMUX TERM=xterm-256color timeout 120 nvim --headless \
  -c 'doautocmd User VeryLazy' \
  -c 'checkhealth lazyvim vim.health' \
  -c "silent write! $health_file" \
  -c 'qa!' >"$health_log" 2>&1 ||
  fail "nvim checkhealth failed: $(tail -30 "$health_log")"
cp "$health_file" /tmp/nvim-health.txt
if grep -qE '(^|[[:space:]])ERROR([[:space:]]|:)|^ *- ERROR' "$health_file"; then
  fail "nvim checkhealth errors: $(grep -nE 'ERROR' "$health_file" | head -20)"
fi
# Neovim's own release check talks to GitHub; an upstream release notice is not
# a problem with this environment, so ignore that single warning line.
grep -vE 'Nvim [0-9.]+ is available \(current:' "$health_file" >"$health_file.filtered"
if grep -qE '(^|[[:space:]])WARNING([[:space:]]|:)|^ *- WARNING' "$health_file.filtered"; then
  fail "nvim checkhealth warnings: $(grep -nE 'WARNING' "$health_file.filtered" | head -20)"
fi
if grep -qE 'Error|E[0-9]+:' "$health_log"; then
  fail "nvim checkhealth log has errors: $(grep -nE 'Error|E[0-9]+:' "$health_log" | head -20)"
fi

pass "nvim starts with config and checkhealth is clean ($plugin_count plugins)"
