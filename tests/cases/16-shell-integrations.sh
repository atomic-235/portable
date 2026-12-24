#!/usr/bin/env bash
# shellcheck source=tests/lib.sh
source "$TESTS_DIR/lib.sh"

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT

# Interactive bash loads shared aliases, functions and shell hooks.
interactive="$(bash -ic 'alias ls; type tm; type tms; type yy; type lg; type __zoxide_hook' 2>/dev/null)" ||
  fail "interactive bash rc failed: $interactive"
assert_contains "$interactive" "eza" "ls alias uses eza"
assert_contains "$interactive" "tm is a function" "tm helper defined"
assert_contains "$interactive" "tms is a function" "tms helper defined"
assert_contains "$interactive" "yy is a function" "yy helper defined"
assert_contains "$interactive" "lg is a function" "lg helper defined"
assert_contains "$interactive" "__zoxide_hook is a function" "zoxide bash hook loaded"

rc="$(cat "$HOME/.bashrc")"
assert_contains "$rc" "starship init bash" "starship bash hook configured"
assert_contains "$rc" "zoxide init bash" "zoxide init configured"
assert_contains "$rc" "direnv hook bash" "direnv hook configured"
assert_contains "$rc" "bash_completion" "bash completion configured"

# AI model file is sourceable by non-HOME-config consumers.
models="$(bash -lc 'source "$HOME/.config/ai/models"; printf "%s|%s" "$AI_MODEL_FAST" "$AI_MODEL_DEFAULT"' 2>&1)" ||
  fail "sourcing ai/models failed: $models"
assert_eq "$models" \
  "example/example-model|example/example-model" \
  "AI model env file"

# Starship prompt in a git repo with a branch.
mkdir -p "$T/repo"
git -C "$T/repo" init -q
git -C "$T/repo" config user.email test@example.invalid
git -C "$T/repo" config user.name "Portable Test"
git -C "$T/repo" checkout -qb feature/prompt-test
echo x >"$T/repo/file"
git -C "$T/repo" add file
git -C "$T/repo" commit -qm init
prompt="$(cd "$T/repo" && starship prompt 2>&1)" || fail "starship prompt failed: $prompt"
assert_contains "$prompt" "repo" "starship prompt shows directory"
assert_contains "$prompt" "feature/prompt-test" "starship prompt shows git branch"
assert_no_match "$prompt" 'error|warning|failed' "starship prompt reported problem"

# Zoxide records and queries directories.
mkdir -p "$T/zoxide-target"
zoxide add "$T/zoxide-target" || fail "zoxide add failed"
zout="$(zoxide query zoxide-target 2>&1)" || fail "zoxide query failed: $zout"
assert_contains "$zout" "$T/zoxide-target" "zoxide query returns added directory"

# fzf filters stdin.
fzf_out="$(printf 'alpha\nbeta\ngamma\n' | fzf --filter=bet 2>&1)" ||
  fail "fzf filter failed: $fzf_out"
assert_eq "$fzf_out" "beta" "fzf filters input"

# direnv loads a project env.
mkdir -p "$T/direnv-proj"
printf 'export TESTVAR=from-direnv\n' >"$T/direnv-proj/.envrc"
(cd "$T/direnv-proj" && direnv allow .) >/dev/null 2>&1 || fail "direnv allow failed"
dout="$(cd "$T/direnv-proj" && direnv exec . bash -c 'printf %s "$TESTVAR"' 2>/dev/null)" ||
  fail "direnv exec failed"
assert_eq "$dout" "from-direnv" "direnv exports .envrc variables"

# fd and rg find files and content in a tree.
mkdir -p "$T/search/sub"
printf 'needle here\n' >"$T/search/sub/target.txt"
printf 'nothing\n' >"$T/search/other.txt"
fd_out="$(fd --base-directory "$T/search" '^target\.txt$' 2>&1)" || fail "fd failed"
assert_contains "$fd_out" "sub/target.txt" "fd finds matching file"
rg_out="$(rg -n needle "$T/search" 2>&1)" || fail "rg failed"
assert_contains "$rg_out" "target.txt" "rg finds file content"

pass "interactive bash, prompt, directory tools and direnv"
