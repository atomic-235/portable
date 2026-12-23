#!/usr/bin/env bash
# shellcheck source=tests/lib.sh
source "$TESTS_DIR/lib.sh"

unset_proxies
T="$(mktemp -d)"
trap 'stop_mock_llm; rm -rf "$T"' EXIT

port=18080
export MOCK_ANTHROPIC_TOKEN=test-token
export MOCK_ANTHROPIC_REPLY=OK
start_mock_llm "$port" "$T/requests.jsonl"

export EXAMPLE_LLM_BASE_URL="http://127.0.0.1:$port"
export EXAMPLE_LLM_TOKEN="test-token"

config_out="$(timeout 60 opencode debug config --standalone 2>"$T/config.err")" ||
  fail "opencode debug config failed: $(cat "$T/config.err")"
jq -e . >/dev/null <<<"$config_out" || fail "opencode debug config is not JSON"
assert_contains "$config_out" '"example"'
assert_contains "$config_out" '"example-model"'

models_out="$(timeout 60 opencode models --standalone 2>"$T/models.err")" ||
  fail "opencode models failed: $(cat "$T/models.err")"
assert_contains "$models_out" "example/example-model"

run_out="$(timeout 120 opencode run --standalone --format json \
  -m example/example-model \
  "Reply with exactly: OK" 2>"$T/run.err")" ||
  fail "opencode run failed: $(cat "$T/run.err")"
echo "$run_out"
assert_contains "$run_out" '"type":"text"'
assert_contains "$run_out" '"text":"OK"'
if [[ -s "$T/run.err" ]]; then
  fail "opencode run wrote to stderr: $(cat "$T/run.err")"
fi

jq -s -e 'map(select(.method == "POST"
  and (.path | endswith("/serving-endpoints/anthropic/v1/messages"))))
  | length >= 1' "$T/requests.jsonl" >/dev/null ||
  fail "mock server did not receive the anthropic messages request"
jq -s -e 'all(.[] | select(.method == "POST");
  .headers.authorization == "Bearer test-token")' "$T/requests.jsonl" >/dev/null ||
  fail "opencode did not send the configured bearer token"
jq -s -e 'any(.[]; .method == "POST"
  and .body.model == "example-model"
  and .body.stream == true)' "$T/requests.jsonl" >/dev/null ||
  fail "opencode did not send streaming request for configured model"

pass "opencode config, models and mock LLM e2e"
