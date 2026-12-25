#!/usr/bin/env bash
# shellcheck source=tests/lib.sh
source "$TESTS_DIR/lib.sh"

opencode_json="$HOME/.config/opencode/opencode.json"
assert_file "$opencode_json"
jq -e . "$HOME/.config/opencode/cli.json" >/dev/null || fail "cli.json is not valid JSON"

jq -e '
  .model == "example/example-model"
  and ((.enabled_providers | sort) == ["example", "opencode"])
  and (has("mcp") | not)
  and (.provider | has("myprovider") | not)
  and (.permission | has("ai_venice_web_search") | not)
  and (.permission.bash != null)
  and (.provider["example"].options.headers.Authorization
       == "Bearer {env:EXAMPLE_LLM_TOKEN}")
  and (.provider["example"].options | has("authToken") | not)
  and ((.provider["example"].models | keys | length) >= 1)
  and ((.lsp | keys | length) >= 5)
' "$opencode_json" >/dev/null || fail "opencode.json structure is incomplete or unsafe"

research_agents="$(find "$HOME/.config/opencode/agents" -maxdepth 1 -name 'research-*.md' | wc -l)"
[[ "$research_agents" -ge 25 ]] || fail "expected research agents, found $research_agents"
skills="$(find "$HOME/.config/opencode/skills" -mindepth 1 -maxdepth 1 -type d | wc -l)"
[[ "$skills" -ge 25 ]] || fail "expected opencode skills, found $skills"
assert_contains "$(cat "$HOME/.config/opencode/agents/research-red-team.md")" "mode: subagent"
assert_contains "$(cat "$HOME/.config/opencode/agents/research-red-team.md")" "bash: deny"

T="$(mktemp -d)"
trap 'stop_mock_llm; rm -rf "$T"' EXIT

# Auth failure is surfaced as a provider error event.
unset_proxies
port=18084
export MOCK_ANTHROPIC_TOKEN=test-token
export MOCK_ANTHROPIC_REPLY=OK
start_mock_llm "$port" "$T/requests.jsonl"
export EXAMPLE_LLM_BASE_URL="http://127.0.0.1:$port/v1"
export EXAMPLE_LLM_TOKEN="wrong-token"
if auth_out="$(timeout 30 opencode run --standalone --format json \
  -m example/example-model "hi" 2>&1)"; then
  fail "opencode run should fail with invalid token"
fi
assert_contains "$auth_out" '"type":"error"' "opencode reports provider auth error event"
assert_contains "$auth_out" "401" "opencode reports HTTP 401"
jq -s -e 'any(.[]; .method == "POST"
  and .headers.authorization == "Bearer wrong-token")' \
  "$T/requests.jsonl" >/dev/null || fail "opencode did not send the configured bad token"

pass "opencode config, agents/skills and auth failure handling"
