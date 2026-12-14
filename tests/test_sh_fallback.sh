#!/bin/sh
set -eu

unset HERDR_ENV HERDR_PANE_ID HERDR_ACTIVE_PANE_ID HERDR_SOCKET_PATH HERDR_BIN_PATH HERDR_NAV_PASSTHROUGH_RE HERDR_NAV_ZOOM_BEHAVIOR HERDR_NAV_AT_EDGE

TMPDIR_TEST=$(mktemp -d)
trap 'rm -rf "$TMPDIR_TEST"' EXIT

SH_ROUTER="./bin/herdr-nav.sh"
MOCK_BIN_DIR="$TMPDIR_TEST/mockbin"
MOCK_HERDR="$MOCK_BIN_DIR/herdr"
LOG_FILE="$TMPDIR_TEST/calls.log"
mkdir -p "$MOCK_BIN_DIR"

fail() {
  printf '[FAIL] %s\n' "$1" >&2
  exit 1
}

pass() {
  printf '[PASS] sh: %s\n' "$1"
}

cat <<'EOF' > "$MOCK_HERDR"
#!/bin/sh
printf '%s\n' "$*" >> "$MOCK_LOG"
if [ "$1" = "pane" ] && [ "$2" = "process-info" ]; then
  printf '%s\n' "$MOCK_PI_JSON"
  exit 0
fi
if [ "$1" = "pane" ] && [ "$2" = "layout" ]; then
  if [ "${MOCK_LAYOUT_FAIL:-0}" = "1" ]; then
    exit 1
  fi
  printf '%s\n' "${MOCK_LAYOUT_JSON:-}"
  exit 0
fi
if [ "$1" = "pane" ] && [ "$2" = "zoom" ]; then
  if [ "${MOCK_ZOOM_FAIL:-0}" = "1" ]; then
    exit 1
  fi
  printf '{"id":"z","result":{"type":"pane_zoom","zoom":{"changed":true,"zoomed":false}}}\n'
  exit 0
fi
if [ "$1" = "pane" ] && [ "$2" = "focus" ]; then
  if [ "${MOCK_WRAP_STALL:-0}" = "1" ]; then
    dir_arg="$4"
    if [ "$dir_arg" = "left" ]; then
      printf '{"id":"f","result":{"type":"pane_focus_direction","focus":{"changed":false,"reason":"no_neighbor","focused_pane_id":"w1:p1"}}}\n'
    else
      printf '{"id":"f","result":{"type":"pane_focus_direction","focus":{"changed":true,"focused_pane_id":"w1:p1"}}}\n'
    fi
    exit 0
  fi
  if [ "${MOCK_WRAP_SIM:-0}" = "1" ]; then
    # 3-pane horizontal strip: w1:p1 <-> w1:p2 <-> w1:p3
    dir_arg="$4"
    pane_arg="$6"
    if [ "$dir_arg" = "left" ] && [ "$pane_arg" = "w1:p1" ]; then
      printf '{"id":"f","result":{"type":"pane_focus_direction","focus":{"changed":false,"reason":"no_neighbor","focused_pane_id":"w1:p1"}}}\n'
    elif [ "$dir_arg" = "right" ] && [ "$pane_arg" = "w1:p1" ]; then
      printf '{"id":"f","result":{"type":"pane_focus_direction","focus":{"changed":true,"focused_pane_id":"w1:p2"}}}\n'
    elif [ "$dir_arg" = "right" ] && [ "$pane_arg" = "w1:p2" ]; then
      printf '{"id":"f","result":{"type":"pane_focus_direction","focus":{"changed":true,"focused_pane_id":"w1:p3"}}}\n'
    else
      printf '{"id":"f","result":{"type":"pane_focus_direction","focus":{"changed":false,"reason":"no_neighbor","focused_pane_id":"w1:p3"}}}\n'
    fi
    exit 0
  fi
  printf '{"id":"f","result":{"type":"pane_focus_direction","focus":{"changed":true,"focused_pane_id":"w1:p2"}}}\n'
  exit 0
fi
if [ "$1" = "pane" ] && [ "$2" = "resize" ]; then
  printf '{"id":"r","result":{"type":"pane_resize","resize":{"changed":true,"pane_id":"w1:p1"}}}\n'
  exit 0
fi
if [ "$1" = "pane" ] && [ "$2" = "swap" ]; then
  printf '{"id":"s","result":{"type":"pane_swap","swap":{"changed":true,"source_pane_id":"w1:p1","target_pane_id":"w1:p2"}}}\n'
  exit 0
fi
printf '{"id":"ok","result":{"type":"ok"}}\n'
EOF
chmod +x "$MOCK_HERDR"

reset_log() {
  : > "$LOG_FILE"
}

# 1. nvim forwards send-keys
reset_log
MOCK_LOG="$LOG_FILE" \
MOCK_PI_JSON='{"id":"1","result":{"type":"pane_process_info","process_info":{"pane_id":"w1:p1","foreground_processes":[{"pid":1,"name":"nvim","argv0":"nvim"}]}}}' \
HERDR_BIN_PATH="$MOCK_HERDR" HERDR_PANE_ID="w1:p1" \
  "$SH_ROUTER" left
grep -Fq "pane send-keys w1:p1 ctrl+h" "$LOG_FILE" || fail "expected send-keys for nvim"
pass "nvim forwards pane send-keys ctrl+h"

# 2. cmdline/cwd containing "nvim" does not false-positive
reset_log
MOCK_LOG="$LOG_FILE" \
MOCK_PI_JSON='{"id":"1","result":{"type":"pane_process_info","process_info":{"pane_id":"w1:p1","foreground_processes":[{"pid":2,"name":"grep","argv0":"/usr/bin/grep","cmdline":"grep \"name\":\"nvim\" foo","cwd":"/tmp/nvim-dir"}]}}}' \
HERDR_BIN_PATH="$MOCK_HERDR" HERDR_ACTIVE_PANE_ID="w1:p1" \
  "$SH_ROUTER" right
grep -Fq "pane focus --direction right --pane w1:p1" "$LOG_FILE" || fail "false positive on cmdline/cwd"
pass "cmdline/cwd containing nvim does not false-positive"

# 3. Stale HERDR_BIN_PATH falls back to PATH
reset_log
MOCK_LOG="$LOG_FILE" \
MOCK_PI_JSON='{"id":"1","result":{"type":"pane_process_info","process_info":{"pane_id":"w1:p1","foreground_processes":[{"pid":3,"name":"zsh","argv0":"-zsh"}]}}}' \
HERDR_BIN_PATH="$TMPDIR_TEST/deleted-herdr" PATH="$MOCK_BIN_DIR:$PATH" HERDR_PANE_ID="w1:p1" \
  "$SH_ROUTER" up
grep -Fq "pane focus --direction up --pane w1:p1" "$LOG_FILE" || fail "stale HERDR_BIN_PATH fallback failed"
pass "stale HERDR_BIN_PATH falls back to PATH"

# 4. HERDR_NAV_PASSTHROUGH_RE + --key custom key
reset_log
MOCK_LOG="$LOG_FILE" \
MOCK_PI_JSON='{"id":"1","result":{"type":"pane_process_info","process_info":{"pane_id":"w1:p1","foreground_processes":[{"pid":4,"name":"lazygit","argv0":"lazygit"}]}}}' \
HERDR_BIN_PATH="$MOCK_HERDR" HERDR_PANE_ID="w1:p1" HERDR_NAV_PASSTHROUGH_RE='^(LazyGit|k9s)$' \
  "$SH_ROUTER" --key alt+j down
grep -Fq "pane send-keys w1:p1 alt+j" "$LOG_FILE" || fail "passthrough + --key failed"
pass "HERDR_NAV_PASSTHROUGH_RE + --key works"

# 5. Invalid HERDR_NAV_PASSTHROUGH_RE isolated (no awk crash)
reset_log
err_out=$(
  MOCK_LOG="$LOG_FILE" \
  MOCK_PI_JSON='{"id":"1","result":{"type":"pane_process_info","process_info":{"pane_id":"w1:p1","foreground_processes":[{"pid":5,"name":"nvim","argv0":"nvim"}]}}}' \
  HERDR_BIN_PATH="$MOCK_HERDR" HERDR_PANE_ID="w1:p1" HERDR_NAV_PASSTHROUGH_RE='[invalid' \
    "$SH_ROUTER" left 2>&1
)
grep -Fq "pane send-keys w1:p1 ctrl+h" "$LOG_FILE" || fail "invalid passthrough regex broke nvim matching"
case "$err_out" in
  *"ignoring invalid HERDR_NAV_PASSTHROUGH_RE"*) ;;
  *) fail "expected warning for invalid regex, got: $err_out" ;;
esac
pass "invalid HERDR_NAV_PASSTHROUGH_RE isolated without awk crash"

# 6. zoom_behavior=disable blocks focus and prints JSON in --focus-only
reset_log
out=$(
  MOCK_LOG="$LOG_FILE" \
  MOCK_LAYOUT_JSON='{"id":"l","result":{"type":"pane_layout","layout":{"zoomed":true}}}' \
  HERDR_BIN_PATH="$MOCK_HERDR" HERDR_PANE_ID="w1:p1" \
    "$SH_ROUTER" --focus-only --zoom disable left
)
if grep -Fq "pane focus" "$LOG_FILE"; then
  fail "zoom disable should not call pane focus"
fi
case "$out" in
  *'"changed":false'*'"reason":"zoomed"'*) ;;
  *) fail "unexpected --focus-only zoom disable JSON: $out" ;;
esac
pass "zoom disable blocks focus and prints changed=false JSON"

# 7. zoom_behavior=unzoom calls pane zoom --off before focus
reset_log
out=$(
  MOCK_LOG="$LOG_FILE" \
  MOCK_LAYOUT_JSON='{"id":"l","result":{"type":"pane_layout","layout":{"zoomed":true}}}' \
  HERDR_BIN_PATH="$MOCK_HERDR" HERDR_PANE_ID="w1:p1" \
    "$SH_ROUTER" --focus-only --zoom unzoom right
)
grep -Fq "pane zoom --pane w1:p1 --off" "$LOG_FILE" || fail "expected pane zoom --off"
grep -Fq "pane focus --direction right --pane w1:p1" "$LOG_FILE" || fail "expected pane focus after unzoom"
case "$out" in
  *'"changed":true'*) ;;
  *) fail "expected changed=true JSON stdout, got: $out" ;;
esac
pass "zoom unzoom calls pane zoom --off then pane focus with JSON stdout"

# 8. null HERDR_PANE_ID recovers pane_id from process-info JSON
reset_log
MOCK_LOG="$LOG_FILE" \
MOCK_PI_JSON='{"id":"1","result":{"type":"pane_process_info","process_info":{"pane_id":"w7:p9","foreground_processes":[{"pid":6,"name":"vim","argv0":"/usr/bin/vim"}]}}}' \
HERDR_BIN_PATH="$MOCK_HERDR" \
  "$SH_ROUTER" down
grep -Fq "pane send-keys w7:p9 ctrl+j" "$LOG_FILE" || fail "failed to recover pane_id from JSON"
pass "null pane_id recovered from process-info response"

# 9. top-level layout.zoomed parity + pane layout error safely falls back to preserve
reset_log
out=$(
  MOCK_LOG="$LOG_FILE" \
  MOCK_LAYOUT_JSON='{"layout":{"zoomed":true}}' \
  HERDR_BIN_PATH="$MOCK_HERDR" HERDR_PANE_ID="w1:p1" \
    "$SH_ROUTER" --focus-only --zoom disable left
)
if grep -Fq "pane focus" "$LOG_FILE"; then
  fail "top-level layout.zoomed=true should block focus in disable mode"
fi
case "$out" in
  *'"changed":false'*'"reason":"zoomed"'*) ;;
  *) fail "unexpected top-level layout.zoomed output: $out" ;;
esac
reset_log
MOCK_LOG="$LOG_FILE" MOCK_LAYOUT_FAIL=1 \
HERDR_BIN_PATH="$MOCK_HERDR" HERDR_PANE_ID="w1:p1" \
  "$SH_ROUTER" --focus-only --zoom disable right >/dev/null
grep -Fq "pane focus --direction right --pane w1:p1" "$LOG_FILE" || fail "failed pane layout should fall back to preserve"
pass "top-level layout.zoomed parity and legacy layout failure fallback"

# 10. \uXXXX escape and long cmdline do not crash awk or false-positive
reset_log
long_pad=$(awk 'BEGIN { for (i = 0; i < 1200; i++) printf "x" }')
MOCK_LOG="$LOG_FILE" \
MOCK_PI_JSON="{\"id\":\"1\",\"result\":{\"type\":\"pane_process_info\",\"process_info\":{\"pane_id\":\"w1:p1\",\"foreground_processes\":[{\"pid\":7,\"name\":\"cat\",\"argv0\":\"/bin/cat\",\"cmdline\":\"\\u006e\\u0076\\u0069\\u006d ${long_pad}\"}]}}}" \
HERDR_BIN_PATH="$MOCK_HERDR" HERDR_PANE_ID="w1:p1" \
  "$SH_ROUTER" left
grep -Fq "pane focus --direction left --pane w1:p1" "$LOG_FILE" || fail "long cmdline with unicode escape caused false positive"
pass "\\uXXXX escape and >1KB cmdline parsed without false positive"

# 11. \u00XX ASCII escape in argv0 alone matches nvim, and \b/\f/malformed \u are handled safely (C99 parity)
reset_log
MOCK_LOG="$LOG_FILE" \
MOCK_PI_JSON='{"id":"1","result":{"type":"pane_process_info","process_info":{"pane_id":"w1:p1","foreground_processes":[{"pid":8,"name":"wrapper","argv0":"/usr/bin/-\u004e\u0056\u0049\u004d"}]}}}' \
HERDR_BIN_PATH="$MOCK_HERDR" HERDR_PANE_ID="w1:p1" \
  "$SH_ROUTER" left
grep -Fq "pane send-keys w1:p1 ctrl+h" "$LOG_FILE" || fail "unicode-escaped nvim in argv0 should forward send-keys"

reset_log
MOCK_LOG="$LOG_FILE" \
MOCK_PI_JSON='{"id":"1","result":{"type":"pane_process_info","process_info":{"pane_id":"w1:p1","foreground_processes":[{"pid":9,"name":"vi\bm","argv0":"vi\fm","cmdline":"broken \\u12 escape"}]}}}' \
HERDR_BIN_PATH="$MOCK_HERDR" HERDR_PANE_ID="w1:p1" \
  "$SH_ROUTER" right
grep -Fq "pane focus --direction right --pane w1:p1" "$LOG_FILE" || fail "\\b/\\f/malformed \\u should not false-match vim"
pass "\\u00XX argv0 matching and \\b/\\f/malformed \\u handling (C99 parity)"

# 12. Regex backslash escaping via ENVIRON (`\.` matches literal dot only) and zoom --off failure tolerance
reset_log
MOCK_LOG="$LOG_FILE" \
MOCK_PI_JSON='{"id":"1","result":{"type":"pane_process_info","process_info":{"pane_id":"w1:p1","foreground_processes":[{"pid":10,"name":"fooxbar","argv0":"fooxbar"}]}}}' \
HERDR_BIN_PATH="$MOCK_HERDR" HERDR_PANE_ID="w1:p1" HERDR_NAV_PASSTHROUGH_RE='^foo\.bar$' \
  "$SH_ROUTER" left
grep -Fq "pane focus --direction left --pane w1:p1" "$LOG_FILE" || fail "escaped dot in regex must not match arbitrary char"

reset_log
MOCK_LOG="$LOG_FILE" \
MOCK_PI_JSON='{"id":"1","result":{"type":"pane_process_info","process_info":{"pane_id":"w1:p1","foreground_processes":[{"pid":11,"name":"foo.bar","argv0":"foo.bar"}]}}}' \
HERDR_BIN_PATH="$MOCK_HERDR" HERDR_PANE_ID="w1:p1" HERDR_NAV_PASSTHROUGH_RE='^foo\.bar$' \
  "$SH_ROUTER" left
grep -Fq "pane send-keys w1:p1 ctrl+h" "$LOG_FILE" || fail "escaped dot in regex must match literal dot"

reset_log
MOCK_LOG="$LOG_FILE" MOCK_ZOOM_FAIL=1 \
MOCK_LAYOUT_JSON='{"id":"l","result":{"type":"pane_layout","layout":{"zoomed":true}}}' \
HERDR_BIN_PATH="$MOCK_HERDR" HERDR_PANE_ID="w1:p1" \
  "$SH_ROUTER" --focus-only --zoom unzoom right >/dev/null
grep -Fq "pane focus --direction right --pane w1:p1" "$LOG_FILE" || fail "zoom --off failure should still proceed to pane focus"
pass "ENVIRON regex backslash preservation and zoom --off failure tolerance"

# 13. --at-edge wrap traverses opposite direction to far edge on no_neighbor
reset_log
out=$(
  MOCK_LOG="$LOG_FILE" MOCK_WRAP_SIM=1 \
  HERDR_BIN_PATH="$MOCK_HERDR" HERDR_PANE_ID="w1:p1" \
    "$SH_ROUTER" --focus-only --at-edge wrap left
)
grep -Fq "pane focus --direction right --pane w1:p1" "$LOG_FILE" || fail "wrap should step right from w1:p1"
grep -Fq "pane focus --direction right --pane w1:p2" "$LOG_FILE" || fail "wrap should step right from w1:p2"
case "$out" in
  *'"changed":true'*'"focused_pane_id":"w1:p3"'*) ;;
  *) fail "unexpected wrap focus JSON output: $out" ;;
esac
pass "--at-edge wrap steps opposite direction to far edge pane"

# 14. --at-edge wrap stops early when focused_pane_id does not advance
reset_log
out=$(
  MOCK_LOG="$LOG_FILE" MOCK_WRAP_STALL=1 \
  HERDR_BIN_PATH="$MOCK_HERDR" HERDR_PANE_ID="w1:p1" \
    "$SH_ROUTER" --focus-only --at-edge wrap left
)
call_count=$(wc -l < "$LOG_FILE" | tr -d ' ')
[ "$call_count" = "2" ] || fail "expected 2 focus calls on non-advancing wrap, got $call_count"
case "$out" in
  *'"changed":true'*) ;;
  *) fail "expected changed=true on wrap stall early exit: $out" ;;
esac
pass "--at-edge wrap exits early when focused_pane_id is unchanged"

# 15. --action resize / swap and --amount validation
reset_log
out=$(
  MOCK_LOG="$LOG_FILE" HERDR_BIN_PATH="$MOCK_HERDR" HERDR_PANE_ID="w1:p1" \
    "$SH_ROUTER" --focus-only --action resize --amount 0.05 right
)
grep -Fq "pane resize --direction right --amount 0.05 --pane w1:p1" "$LOG_FILE" || fail "expected pane resize CLI call"
case "$out" in
  *'"pane_resize"'*'"changed":true'*) ;;
  *) fail "unexpected resize JSON output: $out" ;;
esac

reset_log
MOCK_LOG="$LOG_FILE" \
MOCK_PI_JSON='{"id":"1","result":{"type":"pane_process_info","process_info":{"pane_id":"w1:p1","foreground_processes":[{"pid":1,"name":"nvim","argv0":"nvim"}]}}}' \
HERDR_BIN_PATH="$MOCK_HERDR" HERDR_PANE_ID="w1:p1" \
  "$SH_ROUTER" --action resize --key alt+l right
grep -Fq "pane send-keys w1:p1 alt+l" "$LOG_FILE" || fail "expected --key forwarding for resize in nvim"

reset_log
out_sw=$(
  MOCK_LOG="$LOG_FILE" HERDR_BIN_PATH="$MOCK_HERDR" HERDR_PANE_ID="w1:p1" \
    "$SH_ROUTER" --focus-only --action swap left
)
grep -Fq "pane swap --direction left --pane w1:p1" "$LOG_FILE" || fail "expected pane swap CLI call"
case "$out_sw" in
  *'"pane_swap"'*'"changed":true'*) ;;
  *) fail "unexpected swap JSON output: $out_sw" ;;
esac

set +e
"$SH_ROUTER" --action resize --amount "" left >/dev/null 2>&1
rc_empty=$?
"$SH_ROUTER" --action resize --amount 0 left >/dev/null 2>&1
rc_zero=$?
"$SH_ROUTER" --action resize --amount 0.000 left >/dev/null 2>&1
rc_zfrac=$?
"$SH_ROUTER" --action resize --amount 100.000000000000001 left >/dev/null 2>&1
rc_over=$?
"$SH_ROUTER" --action invalid left >/dev/null 2>&1
rc_act=$?
set -e
[ "$rc_empty" -eq 2 ] || fail "empty --amount should exit 2, got $rc_empty"
[ "$rc_zero" -eq 2 ] || fail "zero --amount should exit 2, got $rc_zero"
[ "$rc_zfrac" -eq 2 ] || fail "0.000 --amount should exit 2, got $rc_zfrac"
[ "$rc_over" -eq 2 ] || fail "100.000000000000001 --amount should exit 2, got $rc_over"
[ "$rc_act" -eq 2 ] || fail "invalid --action should exit 2, got $rc_act"

reset_log
LC_ALL=de_DE.UTF-8 MOCK_LOG="$LOG_FILE" HERDR_BIN_PATH="$MOCK_HERDR" HERDR_PANE_ID="w1:p1" \
  "$SH_ROUTER" --focus-only --action resize --amount 0.05 right >/dev/null
grep -Fq "pane resize --direction right --amount 0.05 --pane w1:p1" "$LOG_FILE" || fail "comma-decimal locale broke --amount 0.05"
pass "--action resize/swap, --key forwarding, and locale-safe --amount validation"

printf '[OK] All 15 POSIX sh fallback router tests passed.\n'
