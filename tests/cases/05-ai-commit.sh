#!/usr/bin/env bash
# shellcheck source=tests/lib.sh
source "$TESTS_DIR/lib.sh"

unset_proxies
T="$(mktemp -d)"
trap 'stop_mock_llm; rm -rf "$T"' EXIT

port=18081
MOCK_REPLY="feat(test): mock e2e commit"
export MOCK_ANTHROPIC_TOKEN=test-token
export MOCK_ANTHROPIC_REPLY="$MOCK_REPLY"
start_mock_llm "$port" "$T/requests.jsonl"

mkdir -p "$T/bin" "$T/repo"
printf '#!/bin/sh\nshift\nexec "$@"\n' >"$T/bin/with-nono"
chmod +x "$T/bin/with-nono"
export PATH="$T/bin:$PATH"
export EXAMPLE_LLM_BASE_URL="http://127.0.0.1:$port"
export EXAMPLE_LLM_TOKEN="test-token"

cd "$T/repo" || fail "cannot cd to test repo"
git init -q
git config user.email test@example.invalid
git config user.name "Portable Test"
echo "hello" >file.txt
git add file.txt
git commit -qm init
echo "world" >>file.txt
git add file.txt

out="$(timeout 90 ai-commit 2>"$T/err")" || fail "ai-commit failed: $(cat "$T/err")"
assert_eq "$out" "$MOCK_REPLY" "ai-commit generated message"
if [[ -s "$T/err" ]]; then
  fail "ai-commit wrote to stderr: $(cat "$T/err")"
fi

jq -s -e 'any(.[]; .method == "POST"
  and (.path | endswith("/serving-endpoints/anthropic/v1/messages"))
  and .headers.authorization == "Bearer test-token"
  and .body.model == "example-model")' \
  "$T/requests.jsonl" >/dev/null ||
  fail "ai-commit did not send the expected model request"

pass "ai-commit with mock opencode e2e"
