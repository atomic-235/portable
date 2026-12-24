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

commit_out="$(timeout 90 ai-commit --commit 2>"$T/commit.err")" ||
  fail "ai-commit --commit failed: $(cat "$T/commit.err")"
echo "$commit_out"
assert_eq "$(git log -1 --pretty=%s)" "$MOCK_REPLY" "ai-commit --commit creates commit"
assert_eq "$(git status --porcelain)" "" "ai-commit --commit leaves clean tree"

if no_stage_out="$(timeout 30 ai-commit 2>&1)"; then
  fail "ai-commit should fail when nothing is staged"
fi
assert_contains "$no_stage_out" "No staged changes" "ai-commit reports nothing staged"

pass "ai-commit generation, --commit and no-staged-changes handling"
