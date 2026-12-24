#!/usr/bin/env bash
# shellcheck source=tests/lib.sh
source "$TESTS_DIR/lib.sh"

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT

# Gitleaks detects a planted fake token and stays quiet on a clean tree.
mkdir -p "$T/clean"
printf 'hello world\n' >"$T/clean/file.txt"
clean_out="$(gitleaks dir "$T/clean" --redact 2>&1)" || fail "gitleaks failed on clean tree"
assert_contains "$clean_out" "no leaks found" "gitleaks clean scan"

mkdir -p "$T/leak"
# Build the fake token from pieces so GitHub push protection does not treat
# this test fixture as a real leaked credential.
slack_token="xoxb-$(printf '%s' 123456789012)-$(printf '%s' 123456789012)-$(printf '%s' abcdefghijklmnopqrstuvwx)"
printf 'slack = %s\n' "$slack_token" >"$T/leak/config.txt"
if leak_out="$(gitleaks dir "$T/leak" --redact 2>&1)"; then
  fail "gitleaks did not detect planted token: $leak_out"
fi
assert_contains "$leak_out" "leaks found: 1" "gitleaks reports planted leak"

# Ephemeral age keys for multi-recipient encryption.
age-keygen -o "$T/key1.txt" 2>/dev/null
age-keygen -o "$T/key2.txt" 2>/dev/null
pub1="$(sed -n 's/^# public key: //p' "$T/key1.txt")"
pub2="$(sed -n 's/^# public key: //p' "$T/key2.txt")"
printf 'multi-recipient secret\n' >"$T/plain.txt"
age -r "$pub1" -r "$pub2" -o "$T/enc.age" "$T/plain.txt" || fail "age multi-recipient encrypt failed"
age -d -i "$T/key1.txt" -o "$T/dec1.txt" "$T/enc.age" || fail "age decrypt key1 failed"
age -d -i "$T/key2.txt" -o "$T/dec2.txt" "$T/enc.age" || fail "age decrypt key2 failed"
cmp -s "$T/plain.txt" "$T/dec1.txt" || fail "age decrypt key1 mismatch"
cmp -s "$T/plain.txt" "$T/dec2.txt" || fail "age decrypt key2 mismatch"

# .sops.yaml creation rules, in-place encryption, decrypt and exec-env.
mkdir -p "$T/sops"
cd "$T/sops" || fail "cannot cd to sops dir"
pub="$(sed -n 's/^# public key: //p' "$T/key1.txt")"
printf 'creation_rules:\n  - path_regex: .*\\.yaml$\n    age: %s\n' "$pub" >.sops.yaml
printf 'secret: topsecret\n' >secret.yaml
SOPS_AGE_KEY_FILE="$T/key1.txt" sops --encrypt --in-place secret.yaml ||
  fail "sops encrypt with .sops.yaml failed"
assert_contains "$(cat secret.yaml)" 'ENC['
assert_not_contains "$(cat secret.yaml)" "topsecret"
decrypted="$(SOPS_AGE_KEY_FILE="$T/key1.txt" sops --decrypt secret.yaml 2>&1)" ||
  fail "sops decrypt failed: $decrypted"
assert_eq "$decrypted" "secret: topsecret" "sops decrypt matches plaintext"
execenv="$(SOPS_AGE_KEY_FILE="$T/key1.txt" sops exec-env secret.yaml 'printf %s "$secret"' 2>&1)" ||
  fail "sops exec-env failed: $execenv"
assert_eq "$execenv" "topsecret" "sops exec-env exposes secret env"

pass "gitleaks detection, age recipients and sops creation rules"
