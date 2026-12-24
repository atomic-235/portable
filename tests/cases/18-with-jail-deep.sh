#!/usr/bin/env bash
# shellcheck source=tests/lib.sh
source "$TESTS_DIR/lib.sh"

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/proj" "$T/rw" "$T/ro" "$T/outside"
printf 'bound-rw\n' >"$T/rw/file"
printf 'bound-ro\n' >"$T/ro/file"
printf 'should-stay-hidden\n' >"$T/outside/file"
cd "$T/proj" || fail "cannot cd to project"

out="$(with-jail bash -c 'echo sandbox-ok' 2>&1)" || fail "with-jail bash failed: $out"
assert_eq "$out" "sandbox-ok" "with-jail runs bash" 

out="$(with-jail bash -c 'test ! -e "$HOME/.bashrc" && test ! -e "$HOME/.config" && echo empty-home' 2>&1)" ||
  fail "with-jail home isolation failed: $out"
assert_eq "$out" "empty-home" "with-jail hides real HOME contents"

out="$(with-jail --rw "$T/rw" bash -c "cat '$T/rw/file'" 2>&1)" ||
  fail "with-jail --rw failed: $out"
assert_eq "$out" "bound-rw" "with-jail --rw bind is readable"

out="$(with-jail --ro "$T/ro" bash -c "cat '$T/ro/file'" 2>&1)" ||
  fail "with-jail --ro failed: $out"
assert_eq "$out" "bound-ro" "with-jail --ro bind is readable"

out="$(with-jail bash -c "if [ -e '$T/outside/file' ]; then echo leaked; else echo hidden; fi" 2>&1)" ||
  fail "with-jail outside check failed: $out"
assert_eq "$out" "hidden" "with-jail does not expose unbound paths"

out="$(FOO_SECRET=leaked with-jail bash -c 'if [ -n "${FOO_SECRET:-}" ]; then echo leaked; else echo stripped; fi' 2>&1)" ||
  fail "with-jail secret env check failed: $out"
assert_eq "$out" "stripped" "with-jail strips secret-looking env vars"

out="$(FOO_SECRET=leaked with-jail --keep-env FOO_SECRET bash -c 'printf %s "$FOO_SECRET"' 2>&1)" ||
  fail "with-jail --keep-env failed: $out"
assert_eq "$out" "leaked" "with-jail --keep-env keeps selected variable"

out="$(EDITOR=nvim with-jail --clear-env bash -c 'printf %s "${EDITOR:-unset}"' 2>&1)" ||
  fail "with-jail --clear-env failed: $out"
assert_eq "$out" "unset" "with-jail --clear-env drops arbitrary variables"

out="$(with-jail --no-net bash -c "awk 'NR>2 && \$1 !~ /^lo:/ {bad=1} END {exit bad}' /proc/net/dev && echo net-isolated" 2>&1)" ||
  fail "with-jail --no-net did not isolate network: $out"
assert_eq "$out" "net-isolated" "with-jail --no-net has only loopback"

out="$(with-jail bash -c "awk 'NR>2 && \$1 !~ /^lo:/ {found=1} END {exit !found}' /proc/net/dev && echo net-shared" 2>&1)" ||
  fail "with-jail default network missing interface: $out"
assert_eq "$out" "net-shared" "with-jail default keeps network interface"

if (cd "$HOME" && with-jail true >/dev/null 2>&1); then
  fail "with-jail should refuse to bind HOME read-write"
fi

pass "with-jail filesystem, env and network isolation"
