#!/usr/bin/env bash
# Run every tests/cases/*.sh case in its own tmux window.
# Each case gets a clean pty, a log file, a status file and a final screen
# capture under $TEST_LOG_DIR so failures can be grepped or parsed.
set -euo pipefail

TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export TESTS_DIR
LOG_DIR="${TEST_LOG_DIR:-/tmp/portable-tests}"
export LOG_DIR

rm -rf "$LOG_DIR"
mkdir -p "$LOG_DIR"

SOCK="portable-tests-$$"
SESSION="tests"
TMUX_CONF="$LOG_DIR/tmux.conf"
cat >"$TMUX_CONF" <<'EOF'
set -g default-terminal "tmux-256color"
set-window-option -g remain-on-exit on
EOF

tmux -L "$SOCK" -f "$TMUX_CONF" new-session -d -s "$SESSION" -n driver "sleep infinity"

mapfile -t cases < <(find "$TESTS_DIR/cases" -maxdepth 1 -name '*.sh' | sort)
if ((${#cases[@]} == 0)); then
  echo "no test cases found under $TESTS_DIR/cases" >&2
  exit 1
fi

summary="$LOG_DIR/summary.tsv"
: >"$summary"
failed=0

for case_file in "${cases[@]}"; do
  name="$(basename "$case_file" .sh)"
  log="$LOG_DIR/$name.log"
  status_file="$LOG_DIR/$name.status"
  screen="$LOG_DIR/$name.screen"
  echo "=== RUN $name ==="
  tmux -L "$SOCK" new-window -d -t "$SESSION" -n "$name" \
    "TESTS_DIR='$TESTS_DIR' bash '$case_file' >'$log' 2>&1; echo \$? >'$status_file'; sleep 2"
  for _ in $(seq 1 36000); do
    [[ -f "$status_file" ]] && break
    sleep 0.25
  done
  if [[ ! -f "$status_file" ]]; then
    rc=99
    echo "case timed out" >>"$log"
  else
    rc="$(cat "$status_file")"
  fi
  tmux -L "$SOCK" capture-pane -p -t "$SESSION:$name" -S - >"$screen" 2>/dev/null || true
  printf '%s\t%s\t%s\n' "$name" "$rc" "$log" >>"$summary"
  if [[ "$rc" == "0" ]]; then
    echo "PASS $name"
  else
    echo "FAIL $name (exit $rc)"
    tail -40 "$log" || true
    failed=1
  fi
done

tmux -L "$SOCK" kill-server 2>/dev/null || true
echo "logs: $LOG_DIR"

if ((failed)); then
  echo "FAILED: see $summary"
  exit 1
fi
echo "ALL TESTS PASSED"
