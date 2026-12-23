#!/usr/bin/env bash
# shellcheck source=tests/lib.sh
source "$TESTS_DIR/lib.sh"

unset_proxies
T="$(mktemp -d)"
trap 'stop_mock_llm; rm -rf "$T"' EXIT

port=18082
export MOCK_OPENAI_TOKEN=test-key
export MOCK_OPENAI_REPLY='{"items": ["return a + b"]}'
start_mock_llm "$port" "$T/requests.jsonl"

export OPENAI_BASE_URL="http://127.0.0.1:$port/v1"
export OPENAI_API_KEY="test-key"
export AI_MODEL_FAST="example/example-model"

{
  printf '%s\n' '{"op":"hello","proto":1}'
  printf '%s\n' '{"op":"complete","id":7,"before":"def add(a, b):\n    ","after":"","filetype":"python","line_prefix":"    ","node":"function_definition","deadline_ms":4000}'
  sleep 4
} | timeout 15 nvim-ai-complete >"$T/out" 2>"$T/err" ||
  fail "nvim-ai-complete failed: $(cat "$T/err")"

out="$(cat "$T/out")"
echo "$out"
assert_contains "$out" '"op":"hello"'
assert_contains "$out" '"proto":1'
assert_contains "$out" '"ev":"done"'
assert_contains "$out" 'return a + b'

jq -s -e 'any(.[]; .method == "POST"
  and (.path | endswith("/v1/chat/completions"))
  and .headers.authorization == "Bearer test-key"
  and .body.model == "example-model"
  and .body.stream == true)' "$T/requests.jsonl" >/dev/null ||
  fail "nvim-ai-complete did not send the expected OpenAI request"

pass "nvim-ai-complete daemon with mock OpenAI endpoint"
