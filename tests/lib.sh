# shellcheck shell=bash
# Shared helpers for the portable smoke tests.

fail() {
  printf 'FAIL: %s\n' "$*" >&2
  exit 1
}

pass() {
  printf 'PASS: %s\n' "$*"
}

info() {
  printf 'INFO: %s\n' "$*"
}

assert_cmd() {
  command -v "$1" >/dev/null 2>&1 || fail "command not found: $1"
}

assert_file() {
  [[ -e "$1" ]] || fail "missing: $1"
}

assert_contains() {
  local haystack=$1
  local needle=$2
  local message=${3:-"missing expected text: $needle"}
  grep -qF -- "$needle" <<<"$haystack" || fail "$message"
}

assert_not_contains() {
  local haystack=$1
  local needle=$2
  local message=${3:-"unexpected text: $needle"}
  if grep -qF -- "$needle" <<<"$haystack"; then
    fail "$message"
  fi
}

assert_eq() {
  [[ "$1" == "$2" ]] || fail "${3:-value mismatch}: got [$1] want [$2]"
}

assert_no_match() {
  local haystack=$1
  local pattern=$2
  local message=${3:-"unexpected match: $pattern"}
  if grep -qiE -- "$pattern" <<<"$haystack"; then
    fail "$message"
  fi
}

unset_proxies() {
  unset http_proxy https_proxy HTTP_PROXY HTTPS_PROXY all_proxy ALL_PROXY \
    no_proxy NO_PROXY
}

wait_tcp() {
  local port=$1
  local _
  for _ in $(seq 1 100); do
    if (echo >/dev/tcp/127.0.0.1/"$port") 2>/dev/null; then
      return 0
    fi
    sleep 0.1
  done
  fail "port $port did not open"
}

start_mock_llm() {
  local port=$1
  local log=$2
  shift 2
  MOCK_LOG="$log" python3 "$TESTS_DIR/mocks/mock_llm.py" "$port" "$@" \
    >"$log.server" 2>&1 &
  MOCK_PID=$!
  wait_tcp "$port"
}

stop_mock_llm() {
  if [[ -n "${MOCK_PID:-}" ]]; then
    kill "$MOCK_PID" 2>/dev/null || true
    wait "$MOCK_PID" 2>/dev/null || true
    unset MOCK_PID
  fi
}
