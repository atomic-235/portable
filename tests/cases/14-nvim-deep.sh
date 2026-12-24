#!/usr/bin/env bash
# shellcheck source=tests/lib.sh
source "$TESTS_DIR/lib.sh"

md_dir="$(mktemp -d)"
printf '# Note\n\nhello\n' >"$md_dir/note.md"

out="$(mktemp)"
health_file="$(mktemp)"
health_log="$(mktemp)"
prewarm_log="$(mktemp)"
trap 'rm -rf "$md_dir"; rm -f "$out" "$health_file" "$health_log" "$prewarm_log"' EXIT

# Install configured tree-sitter parsers before running the deep suite so the
# test never loads a parser while nvim-treesitter is still copying it.
env -u TMUX TERM=xterm-256color timeout 300 nvim --headless \
  -c "luafile $TESTS_DIR/nvim/prewarm_parsers.lua" \
  -c 'qa!' >"$prewarm_log" 2>&1 ||
  fail "tree-sitter parser prewarm failed: $(tail -30 "$prewarm_log")"

env -u TMUX TERM=xterm-256color timeout 120 nvim --headless \
  -c "luafile $TESTS_DIR/nvim/deep.lua" \
  -c 'qa!' >"$out" 2>&1
rc=$?
cat "$out"

if [[ $rc -ne 0 ]]; then
  fail "nvim deep tests failed (exit $rc): $(grep '^NVIM_DEEP_FAIL' "$out" | head -20)"
fi
if grep -q '^FAIL: ' "$out"; then
  fail "nvim deep tests reported failures: $(grep '^FAIL: ' "$out" | head -20)"
fi
grep -q '^== nvim deep summary:' "$out" ||
  fail "nvim deep tests did not run to completion"

env -u TMUX TERM=xterm-256color timeout 90 nvim --headless \
  -c 'doautocmd User VeryLazy' \
  -c "cd $md_dir" \
  -c "edit $md_dir/note.md" \
  -c 'lua require("lazy").load({plugins={"render-markdown.nvim","venv-selector.nvim","sqmeow.nvim"}}, {wait=true})' \
  -c 'checkhealth lazyvim telescope which-key vim.deprecated vim.health vim.pack vim.treesitter render-markdown venv-selector sqmeow' \
  -c "silent write! $health_file" \
  -c 'qa!' >"$health_log" 2>&1 ||
  fail "nvim health check failed: $(tail -20 "$health_log")"

bad_health="$(grep -nE 'ERROR|WARNING([^S]|$)' "$health_file" \
  | grep -vE 'Nvim [0-9.]+ is available \(current:|sql Tree-sitter parser is missing' || true)"
if [[ -n "$bad_health" ]]; then
  fail "nvim health checks reported problems: $bad_health"
fi
for section in lazyvim telescope which-key vim.health vim.pack vim.treesitter render-markdown venv-selector sqmeow; do
  grep -q "^${section}:" "$health_file" || fail "health section missing: $section"
done

pass "nvim plugin, treesitter, LSP, formatting and integration checks"
