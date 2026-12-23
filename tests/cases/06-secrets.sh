#!/usr/bin/env bash
# shellcheck source=tests/lib.sh
source "$TESTS_DIR/lib.sh"

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT

# age + sops round-trip with an ephemeral key, no real secrets involved.
age-keygen -o "$T/age.key" 2>"$T/age.log"
pub="$(sed -n 's/^# public key: //p' "$T/age.key")"
[[ -n "$pub" ]] || fail "age-keygen did not emit a public key"

printf 'secret: hello\n' >"$T/plain.yaml"
sops --encrypt --age "$pub" --input-type yaml --output-type yaml \
  "$T/plain.yaml" >"$T/enc.yaml" || fail "sops encrypt failed"
assert_contains "$(cat "$T/enc.yaml")" 'ENC['
SOPS_AGE_KEY_FILE="$T/age.key" sops --decrypt "$T/enc.yaml" >"$T/dec.yaml" ||
  fail "sops decrypt failed"
cmp -s "$T/plain.yaml" "$T/dec.yaml" || fail "sops round-trip mismatch"

age -r "$pub" -o "$T/age.enc" "$T/plain.yaml" || fail "age encrypt failed"
age -d -i "$T/age.key" -o "$T/age.dec" "$T/age.enc" || fail "age decrypt failed"
cmp -s "$T/plain.yaml" "$T/age.dec" || fail "age round-trip mismatch"

# git-crypt round-trip with a generated symmetric key.
mkdir -p "$T/repo"
cd "$T/repo" || fail "cannot cd to test repo"
git init -q
git config user.email test@example.invalid
git config user.name "Portable Test"
git-crypt init >/dev/null 2>&1 || fail "git-crypt init failed"
git-crypt export-key "$T/gitcrypt.key" || fail "git-crypt export-key failed"
printf 'secret.txt filter=git-crypt diff=git-crypt\n' >.gitattributes
printf 'topsecret\n' >secret.txt
git add .gitattributes secret.txt
git commit -qm init
git-crypt lock || fail "git-crypt lock failed"
if grep -q topsecret secret.txt; then
  fail "git-crypt did not encrypt secret.txt"
fi
git-crypt unlock "$T/gitcrypt.key" || fail "git-crypt unlock failed"
assert_eq "$(cat secret.txt)" "topsecret" "git-crypt decrypted contents"

# gitleaks runs cleanly on a clean tree.
mkdir -p "$T/clean"
echo "hello world" >"$T/clean/file.txt"
leaks_out="$(gitleaks detect --no-git --source "$T/clean" --redact 2>&1)" ||
  fail "gitleaks failed on clean tree: $leaks_out"
assert_contains "$leaks_out" "no leaks found"

pass "age, sops, git-crypt and gitleaks round-trips"
