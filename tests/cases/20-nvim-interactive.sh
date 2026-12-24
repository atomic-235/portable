#!/usr/bin/env bash
# Drive real interactive Neovim sessions inside tmux panes and inspect the
# user-visible state (notifications, messages, buffer contents, neo-tree).
# shellcheck source=tests/lib.sh
source "$TESTS_DIR/lib.sh"

SOCK="nvim-interactive-$$"
TMUX_CONF="$(mktemp)"
STATE_DIR="$(mktemp -d)"
PROJECT="$(mktemp -d)"
MARKER="/tmp/nvim-transient-window.marker"

cleanup() {
  tmux -L "$SOCK" kill-server 2>/dev/null || true
  rm -f "$TMUX_CONF" "$MARKER"
  rm -rf "$STATE_DIR" "$PROJECT"
}
trap cleanup EXIT

cat >"$TMUX_CONF" <<'EOF'
set -g default-terminal "tmux-256color"
EOF
tmux -L "$SOCK" -f "$TMUX_CONF" new-session -d -s tests -n driver "sleep infinity"

for project in file dir repro; do
  mkdir -p "$PROJECT/$project"
  printf '# Hello\n\nhello world\n' >"$PROJECT/$project/note.md"
done
# User-usage checks run without the old Obsidian vault directory present.
rm -rf "$HOME/projects/personal/notes"

start_nvim() {
  local name=$1
  local workdir=$2
  local state=$3
  shift 3
  local runner="$STATE_DIR/run-$name.sh"
  {
    printf '#!/usr/bin/env bash\n'
    printf 'cd %q || exit 1\n' "$workdir"
    printf 'export NVIM_TEST_STATE=%q\n' "$state"
    printf 'nvim'
    local arg
    for arg in "$@"; do
      printf ' %q' "$arg"
    done
    printf '\n'
    printf '%s\n' 'rc=$?'
    printf 'printf "%%s\\n" "$rc" > %q\n' "$STATE_DIR/$name.exit"
    printf 'sleep 30\n'
  } >"$runner"
  chmod +x "$runner"
  tmux -L "$SOCK" new-window -d -t tests -n "$name" "$runner"
}

pane_text() {
  tmux -L "$SOCK" capture-pane -p -t "tests:$1" -S - 2>/dev/null || true
}

wait_pane() {
  local name=$1
  local pattern=$2
  local _
  for _ in $(seq 1 120); do
    if grep -qE -- "$pattern" <<<"$(pane_text "$name")"; then
      return 0
    fi
    sleep 0.5
  done
  fail "timed out waiting for pane $name to show /$pattern/: $(pane_text "$name" | tail -30)"
}

run_probe() {
  local name=$1
  local state=$2
  local _
  rm -f "$state"
  tmux -L "$SOCK" send-keys -t "tests:$name" Escape
  sleep 0.2
  tmux -L "$SOCK" send-keys -t "tests:$name" -l ":lua vim.env.NVIM_TEST_STATE='$state'; dofile('$TESTS_DIR/nvim/interactive_probe.lua')"
  sleep 0.2
  tmux -L "$SOCK" send-keys -t "tests:$name" Enter
  for _ in $(seq 1 40); do
    if [[ -s "$state" ]]; then
      return 0
    fi
    sleep 0.25
  done
  fail "interactive probe did not write state for $name: $(pane_text "$name" | tail -30)"
}

check_state() {
  local state=$1
  local scenario=$2
  python3 - "$state" "$scenario" <<'PY' || fail "interactive nvim state checks failed for $scenario"
import json
import sys

state = json.load(open(sys.argv[1]))
scenario = sys.argv[2]
failures = []


def fail(message):
    failures.append(message)


notifications = state.get("notifications") or []
if notifications:
    rendered = "; ".join(
        f"{n.get('level')}: {n.get('title')}: {n.get('msg')}" for n in notifications
    )
    fail(f"nvim notification errors: {rendered}")

messages = state.get("messages") or ""
for needle in ("Invalid window id", "Failed to run `config`", "Error executing", "ERROR"):
    if needle in messages:
        fail(f"nvim messages contain {needle!r}: {messages[:600]}")

if "obsidian.nvim" in (state.get("loaded") or []) or state.get("obsidian_command") != 0:
    fail(
        "obsidian plugin is still configured/loaded: "
        f"loaded={state.get('loaded')} cmd={state.get('obsidian_command')}"
    )

if scenario in ("file", "opened"):
    if state.get("filetype") != "markdown":
        fail(f"expected markdown filetype, got {state.get('filetype')!r}")
    if not (state.get("path") or "").endswith("/note.md"):
        fail(f"expected note.md buffer, got {state.get('path')!r}")
    content = "\n".join(state.get("lines") or [])
    if "hello world" not in content:
        fail("note.md buffer does not contain the file content")
elif scenario in ("dir", "repro"):
    if not state.get("neo_tree") or state.get("filetype") != "neo-tree":
        fail(
            "neo-tree did not take over the directory buffer: "
            f"filetype={state.get('filetype')!r} neo_tree={state.get('neo_tree')}"
        )
    if not any((w.get("path") or "").endswith("/note.md") or w.get("filetype") == "neo-tree" for w in state.get("wins") or []):
        fail(f"unexpected windows: {state.get('wins')}")

if failures:
    for message in failures:
        print(f"FAIL: {message}", file=sys.stderr)
    sys.exit(1)
PY
}

check_screen_clean() {
  local name=$1
  local screen
  screen="$(pane_text "$name")"
  if grep -qE 'Invalid window id|Failed to run `config`|Error executing|E5108|ERROR' <<<"$screen"; then
    fail "pane $name shows a Neovim error: $(grep -nE 'Invalid window id|Failed to run `config`|Error executing|E5108|ERROR' <<<"$screen" | head -10)"
  fi
}

wait_files_settled() {
  sleep 2
}

# 1. Open a markdown file outside any vault in a real interactive nvim.
start_nvim file "$PROJECT/file" "$STATE_DIR/file.json" note.md
wait_pane file 'NORMAL'
wait_files_settled
run_probe file "$STATE_DIR/file.json"
check_state "$STATE_DIR/file.json" file
check_screen_clean file

# 2. Open a directory interactively: neo-tree hijacks it, then open note.md
#    from the tree with normal keybindings.
start_nvim dir "$PROJECT/dir" "$STATE_DIR/dir.json" .
wait_pane dir 'note\.md'
wait_files_settled
run_probe dir "$STATE_DIR/dir.json"
check_state "$STATE_DIR/dir.json" dir
check_screen_clean dir
tmux -L "$SOCK" send-keys -t tests:dir j
sleep 0.3
tmux -L "$SOCK" send-keys -t tests:dir Enter
wait_pane dir 'hello world'
sleep 1
run_probe dir "$STATE_DIR/dir-opened.json"
check_state "$STATE_DIR/dir-opened.json" opened
check_screen_clean dir

# 3. Regression: a transient startup window steals focus during netrw hijack
#    and closes before the directory scan finishes.
start_nvim repro "$PROJECT/repro" "$STATE_DIR/repro.json" . --cmd "luafile $TESTS_DIR/nvim/transient_window.lua"
wait_pane repro 'note\.md'
wait_files_settled
if [[ ! -f "$MARKER" ]] || [[ "$(cat "$MARKER")" != "closed" ]]; then
  fail "transient startup window fixture did not run: $(cat "$MARKER" 2>/dev/null || echo missing)"
fi
run_probe repro "$STATE_DIR/repro.json"
check_state "$STATE_DIR/repro.json" repro
check_screen_clean repro

pass "interactive nvim starts cleanly, opens markdown files and directories, and survives transient startup windows"
