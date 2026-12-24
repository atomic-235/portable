#!/usr/bin/env bash
# shellcheck source=tests/lib.sh
source "$TESTS_DIR/lib.sh"

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
cd "$T" || fail "cannot cd to temp dir"

# Python and SQLite library wiring.
out="$(python3 -c 'import sqlite3; c=sqlite3.connect(":memory:"); c.execute("create table t(x)"); c.execute("insert into t values (42)"); print(c.execute("select x from t").fetchone()[0])')" ||
  fail "python3 sqlite3 test failed"
assert_eq "$out" "42" "python3 executes with sqlite3"
[[ -n "${LIBSQLITE:-}" && -r "$LIBSQLITE" ]] || fail "LIBSQLITE is not a readable file: ${LIBSQLITE:-unset}"

# Go.
printf 'package main\nimport "fmt"\nfunc main(){fmt.Println("go-ok")}\n' >main.go
out="$(timeout 90 go run main.go 2>&1)" || fail "go run failed: $out"
assert_eq "$out" "go-ok" "go compiles and runs"

# Bun.
out="$(timeout 30 bun -e 'console.log("bun-ok")' 2>&1)" || fail "bun failed: $out"
assert_eq "$out" "bun-ok" "bun runs JavaScript"

# GCC.
printf '#include <stdio.h>\nint main(){puts("c-ok");return 0;}\n' >hello.c
gcc hello.c -o hello || fail "gcc compile failed"
out="$(./hello)" || fail "./hello failed"
assert_eq "$out" "c-ok" "gcc compiles and runs C"

# Rust.
printf 'fn main(){println!("rust-ok");}\n' >hello.rs
rustc --edition=2021 hello.rs -o hello_rs || fail "rustc compile failed"
out="$(./hello_rs)" || fail "./hello_rs failed"
assert_eq "$out" "rust-ok" "rustc compiles and runs Rust"

# Clingo solver.
printf 'a(1).\nb :- a.\n#show b/0.\n' >program.lp
out="$(timeout 30 clingo --quiet=1 program.lp 2>&1 || true)"
assert_contains "$out" "SATISFIABLE" "clingo solves ASP program"
assert_contains "$out" "Answer: 1" "clingo reports answer set"

# Typst document build.
printf '= Hi\n\nTest\n' >doc.typ
typst compile doc.typ doc.pdf || fail "typst compile failed"
assert_eq "$(head -c 4 doc.pdf)" "%PDF" "typst produces PDF"

# OpenSSL round-trip.
printf 'openssl-data' >plain.txt
openssl enc -aes-256-cbc -pbkdf2 -salt -pass pass:test-secret -in plain.txt -out enc.bin ||
  fail "openssl encrypt failed"
openssl enc -d -aes-256-cbc -pbkdf2 -pass pass:test-secret -in enc.bin -out dec.txt ||
  fail "openssl decrypt failed"
assert_eq "$(cat dec.txt)" "openssl-data" "openssl encrypt/decrypt round-trip"

# jq transformation.
out="$(printf '{"a":2}' | jq -r '.a')" || fail "jq failed"
assert_eq "$out" "2" "jq extracts JSON field"

# Linters accept good code and reject bad code.
printf '#!/bin/bash\nset -euo pipefail\necho "hi"\n' >sc_good.sh
shellcheck -S warning sc_good.sh || fail "shellcheck rejected valid script"
printf '#!/bin/bash\necho $foo\n' >sc_bad.sh
if shellcheck -S warning sc_bad.sh >/dev/null 2>&1; then
  fail "shellcheck failed to flag unquoted variable"
fi

printf '{ a = 1; }\n' >good.nix
nixfmt --check good.nix || fail "nixfmt rejected formatted file"
printf '{a=1;}\n' >bad.nix
if nixfmt --check bad.nix >/dev/null 2>&1; then
  fail "nixfmt failed to flag unformatted file"
fi

printf 'import os\n\nprint(os.name)\n' >good.py
ruff check good.py || fail "ruff rejected clean python"
printf 'import os\nprint(1)\n' >bad.py
if ruff check bad.py >/dev/null 2>&1; then
  fail "ruff failed to flag unused import"
fi

printf '#!/bin/bash\necho    hi\n' >bad.sh
if shfmt -d bad.sh >/dev/null 2>&1; then
  fail "shfmt failed to flag unformatted shell"
fi
printf '#!/bin/bash\necho hi\n' >good.sh
shfmt -d good.sh >/dev/null || fail "shfmt rejected formatted shell"

printf 'local x = 1\n' >good.lua
stylua --check good.lua || fail "stylua rejected formatted lua"
printf 'local x=1\n' >bad.lua
if stylua --check bad.lua >/dev/null 2>&1; then
  fail "stylua failed to flag unformatted lua"
fi

printf '{ "a": 1 }\n' >good.json
prettier --check good.json >/dev/null || fail "prettier rejected formatted json"
printf '{"a":1}\n' >bad.json
if prettier --check bad.json >/dev/null 2>&1; then
  fail "prettier failed to flag unformatted json"
fi

actionlint /root/portable/.github/workflows/*.yml || fail "actionlint failed on repo workflows"

# Tool version probes.
assert_contains "$(tree-sitter --version 2>&1)" "tree-sitter" "tree-sitter version"
assert_contains "$(sqls --version 2>&1)" "0.2." "sqls version"
assert_contains "$(rclone version 2>&1)" "rclone" "rclone version"
assert_contains "$(restic version 2>&1)" "restic" "restic version"
assert_contains "$(cryptomator-cli --version 2>&1)" "0.6." "cryptomator-cli version"
assert_contains "$(ots --version 2>&1)" "v0." "opentimestamps version"
assert_contains "$(age-plugin-yubikey --version 2>&1)" "age-plugin-yubikey" "age-plugin-yubikey version"
assert_contains "$(gittop --version 2>&1)" "gittop" "gittop version"
assert_contains "$(nvr --version 2>&1)" "nvr" "neovim-remote version"
assert_contains "$(lnav -V 2>&1)" "lnav" "lnav version"
assert_contains "$(fastfetch --version 2>&1)" "fastfetch" "fastfetch version"
assert_contains "$(tmux-stats --help 2>&1)" "usage:" "tmux-stats script runs"
assert_contains "$(qr-secure --help 2>&1)" "Usage:" "qr-secure script runs"

pass "toolchain, formatters, linters and scripted utilities"
