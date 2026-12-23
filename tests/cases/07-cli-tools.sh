#!/usr/bin/env bash
# shellcheck source=tests/lib.sh
source "$TESTS_DIR/lib.sh"

# CLI tools that do not need a TUI.
for cmd in git delta bat eza fd rg jq fzf zoxide direnv typst tinymist \
  python3 bun go gcc tree-sitter clingo rust-analyzer rustc cargo nixfmt ruff \
  shfmt stylua prettier shellcheck actionlint; do
  assert_cmd "$cmd"
done

diff_out="$(printf 'a\nb\n' | delta --side-by-side --paging=never 2>&1)" ||
  fail "delta failed"
assert_contains "$diff_out" "a"

bat_out="$(bat --style=plain --paging=never --color=never /root/.bashrc 2>&1)" ||
  fail "bat failed"
assert_contains "$bat_out" "EDITOR"

eza_out="$(eza -1 /root/portable 2>&1)" || fail "eza failed"
assert_contains "$eza_out" "flake.nix"

direnv_out="$(direnv hook bash 2>&1)" || fail "direnv hook failed"
assert_contains "$direnv_out" "direnv"

hook_out="$(bash -ic 'type __zoxide_hook >/dev/null && echo ok' 2>/dev/null)" ||
  fail "zoxide bash hook not loaded: $hook_out"
assert_contains "$hook_out" "ok"

pass "CLI tools smoke"
