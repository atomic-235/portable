#!/usr/bin/env bash
# shellcheck source=tests/lib.sh
source "$TESTS_DIR/lib.sh"

commands=(
  nvim tmux opencode starship btop lazygit yazi khal git delta bat eza fd rg
  fzf zoxide direnv sops age age-keygen git-crypt gitleaks typst tinymist
  python3 bun go gcc tree-sitter clingo rust-analyzer rustc cargo
  basedpyright-langserver gopls nixd lua-language-server yaml-language-server
  marksman markdown-oxide vtsls svelteserver nixfmt ruff shfmt stylua prettier
  ai-commit tmux-sessionizer with-jail nvim-ai-complete jq gzip
)
for cmd in "${commands[@]}"; do
  assert_cmd "$cmd"
done

files=(
  "$HOME/.bashrc"
  "$HOME/.profile"
  "$HOME/.config/starship.toml"
  "$HOME/.config/btop/btop.conf"
  "$HOME/.config/lazygit/config.yml"
  "$HOME/.config/tmux/tmux.conf"
  "$HOME/.config/yazi/yazi.toml"
  "$HOME/.config/opencode/opencode.json"
  "$HOME/.config/opencode/cli.json"
  "$HOME/.config/khal/config"
  "$HOME/.config/ai/models"
  "/etc/localtime"
  "/etc/timezone"
  "/etc/ssl/certs/ca-certificates.crt"
)
for f in "${files[@]}"; do
  assert_file "$f"
done

assert_eq "$(readlink -f "$HOME/.config/nvim")" \
  "/root/portable/submodules/shared/nvim" "nvim config symlink target"
[[ -w "$HOME/.config/nvim/lua" ]] || fail "nvim config should be writable"

for link in "$HOME/.bashrc" "$HOME/.profile" "$HOME/.config/starship.toml"; do
  [[ -L "$link" ]] || fail "expected managed symlink: $link"
  [[ -e "$link" ]] || fail "dangling symlink: $link"
done

jq -e '.model == "example/example-model"' \
  "$HOME/.config/opencode/opencode.json" >/dev/null || fail "unexpected opencode model"
jq -e '.provider["example"].options.headers.Authorization
  == "Bearer {env:EXAMPLE_LLM_TOKEN}"' \
  "$HOME/.config/opencode/opencode.json" >/dev/null || fail "opencode auth header missing"
assert_contains "$(cat "$HOME/.config/ai/models")" 'AI_MODEL_FAST='

login_env="$(bash -lc 'printf "%s|%s|%s|%s" "$EDITOR" "$VISUAL" "$AI_MODEL_DEFAULT" "$XDG_CONFIG_HOME"' 2>/tmp/login.err)" ||
  fail "login shell failed: $(cat /tmp/login.err)"
if [[ -s /tmp/login.err ]]; then
  fail "login shell wrote to stderr: $(cat /tmp/login.err)"
fi
assert_eq "$login_env" \
  "nvim|nvim|example/example-model|/root/.config" \
  "login shell environment"

pass "environment layout and shell init"
