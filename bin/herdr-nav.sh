#!/bin/sh
set -eu

HERDR_NAV_VERSION="0.1.0"
FOCUS_ONLY=0
ACTION="focus"
AMOUNT=""
KEY_OVERRIDE=""
ZOOM_MODE="${HERDR_NAV_ZOOM_BEHAVIOR:-preserve}"
AT_EDGE="${HERDR_NAV_AT_EDGE:-stop}"
DIRECTION=""

usage() {
  printf 'Usage: herdr-nav [--focus-only] [--action <focus|resize|swap>] [--amount <float>] [--key <key>] [--zoom <preserve|disable|unzoom>] [--at-edge <stop|wrap>] <left|down|up|right>\n'
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --version|-V)
      printf 'herdr-nav %s (sh)\n' "$HERDR_NAV_VERSION"
      exit 0
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    --focus-only)
      FOCUS_ONLY=1
      shift
      ;;
    --action)
      if [ "$#" -lt 2 ]; then
        printf 'herdr-nav: --action requires a value\n' >&2
        exit 2
      fi
      ACTION="$2"
      shift 2
      ;;
    --amount)
      if [ "$#" -lt 2 ] || [ -z "$2" ]; then
        printf 'herdr-nav: --amount requires a non-empty value\n' >&2
        exit 2
      fi
      AMOUNT="$2"
      shift 2
      ;;
    --key)
      if [ "$#" -lt 2 ] || [ -z "$2" ]; then
        printf 'herdr-nav: --key requires a non-empty value\n' >&2
        exit 2
      fi
      KEY_OVERRIDE="$2"
      shift 2
      ;;
    --zoom)
      if [ "$#" -lt 2 ]; then
        printf 'herdr-nav: --zoom requires a value\n' >&2
        exit 2
      fi
      ZOOM_MODE="$2"
      shift 2
      ;;
    --at-edge)
      if [ "$#" -lt 2 ]; then
        printf 'herdr-nav: --at-edge requires a value\n' >&2
        exit 2
      fi
      AT_EDGE="$2"
      shift 2
      ;;
    -*)
      printf 'herdr-nav: unknown option: %s\n' "$1" >&2
      exit 2
      ;;
    *)
      if [ -n "$DIRECTION" ]; then
        printf 'herdr-nav: unexpected extra argument: %s\n' "$1" >&2
        exit 2
      fi
      DIRECTION="$1"
      shift
      ;;
  esac
done

case "$DIRECTION" in
  left)  DEFAULT_KEY="ctrl+h" ;;
  down)  DEFAULT_KEY="ctrl+j" ;;
  up)    DEFAULT_KEY="ctrl+k" ;;
  right) DEFAULT_KEY="ctrl+l" ;;
  *)
    printf 'herdr-nav: invalid or missing direction\n' >&2
    usage >&2
    exit 2
    ;;
esac

case "$ZOOM_MODE" in
  preserve|disable|unzoom) ;;
  *)
    printf 'herdr-nav: invalid zoom mode: %s\n' "$ZOOM_MODE" >&2
    exit 2
    ;;
esac

case "$AT_EDGE" in
  stop|wrap) ;;
  *)
    printf 'herdr-nav: invalid at-edge mode: %s\n' "$AT_EDGE" >&2
    exit 2
    ;;
esac

case "$ACTION" in
  focus|resize|swap) ;;
  *)
    printf 'herdr-nav: invalid action: %s\n' "$ACTION" >&2
    exit 2
    ;;
esac

if [ -n "$AMOUNT" ]; then
  if [ "${#AMOUNT}" -gt 32 ] || ! HERDR_NAV_AWK_AMOUNT="$AMOUNT" awk 'BEGIN { a = ENVIRON["HERDR_NAV_AWK_AMOUNT"]; if (a !~ /^(0\.[0-9]+|[1-9][0-9]*(\.[0-9]+)?)$/) exit 1; v = a + 0; if (!(v > 0 && v <= 100)) exit 1 }' </dev/null; then
    printf 'herdr-nav: invalid amount: %s\n' "$AMOUNT" >&2
    exit 2
  fi
fi

opposite_dir() {
  case "$1" in
    left)  printf 'right' ;;
    right) printf 'left' ;;
    up)    printf 'down' ;;
    down)  printf 'up' ;;
  esac
}

if [ "$ACTION" = "focus" ]; then
  KEY="${KEY_OVERRIDE:-$DEFAULT_KEY}"
else
  KEY="$KEY_OVERRIDE"
fi

# Stale HERDR_BIN_PATH guard (handles `herdr update` deleted binary inode)
HERDR_BIN="${HERDR_BIN_PATH:-}"
if [ -z "$HERDR_BIN" ] || [ ! -x "$HERDR_BIN" ]; then
  HERDR_BIN="$(command -v herdr 2>/dev/null || true)"
fi
if [ -z "$HERDR_BIN" ]; then
  printf 'herdr-nav: no usable herdr binary found\n' >&2
  exit 127
fi

PANE_ID="${HERDR_PANE_ID:-${HERDR_ACTIVE_PANE_ID:-}}"

# Validate optional HERDR_NAV_PASSTHROUGH_RE without crashing awk
# Pass regex via ENVIRON (not `awk -v`) so backslashes like `\.` are preserved verbatim.
PASS_RE="${HERDR_NAV_PASSTHROUGH_RE:-}"
if [ -n "$PASS_RE" ]; then
  if ! HERDR_NAV_AWK_PASS_RE="$PASS_RE" awk 'BEGIN { r = tolower(ENVIRON["HERDR_NAV_AWK_PASS_RE"]); if ("" ~ r) {} }' </dev/null 2>/dev/null; then
    printf 'herdr-nav: ignoring invalid HERDR_NAV_PASSTHROUGH_RE regex\n' >&2
    PASS_RE=""
  fi
fi

# Strict character-level POSIX/BSD awk JSON path parser.
# Mode "process": prints "MATCH <pane_id>" or "NOMATCH <pane_id>"
# Mode "zoom":    prints "ZOOMED" or "UNZOOMED"
# Mode "focus":   prints "<changed 1|0> <reason> <focused_pane_id>"
parse_json_awk() {
  HERDR_NAV_AWK_PASS_RE="$2" awk -v mode="$1" '
  BEGIN {
    vim_re = "^g?(view|l?n?vim?x?)(diff)?$"
    pass_re = tolower(ENVIRON["HERDR_NAV_AWK_PASS_RE"])
    hex_digits = "0123456789abcdef"
    matched = 0
    resolved_pane = ""
    zoomed = 0
    focus_changed = 0
    focus_reason = "-"
    focus_pane = ""
    buf = ""
  }
  {
    buf = buf $0 "\n"
  }
  function skip_ws() {
    while (pos <= n) {
      ch = substr(buf, pos, 1)
      if (ch == " " || ch == "\t" || ch == "\r" || ch == "\n") pos++
      else break
    }
  }
  function hex_val(c,    idx) {
    if (length(c) != 1) return -1
    idx = index(hex_digits, tolower(c))
    return idx > 0 ? idx - 1 : -1
  }
  function is_zoom_path() {
    if (depth == 3 && path[1] == "result" && path[2] == "layout" && path[3] == "zoomed") return 1
    if (depth == 2 && path[1] == "layout" && path[2] == "zoomed") return 1
    return 0
  }
  function parse_string(    out, ch, esc, cp, valid_u, k, hv) {
    if (substr(buf, pos, 1) != "\"") return ""
    pos++
    out = ""
    while (pos <= n) {
      ch = substr(buf, pos, 1)
      pos++
      if (ch == "\"") return out
      if (ch == "\\") {
        if (pos > n) return out
        esc = substr(buf, pos, 1)
        pos++
        if (esc == "\"" || esc == "\\" || esc == "/") out = out esc
        else if (esc == "b") out = out "\b"
        else if (esc == "f") out = out "\f"
        else if (esc == "n") out = out "\n"
        else if (esc == "r") out = out "\r"
        else if (esc == "t") out = out "\t"
        else if (esc == "u") {
          cp = 0
          valid_u = 1
          for (k = 0; k < 4; k++) {
            if (pos > n) { valid_u = 0; break }
            hv = hex_val(substr(buf, pos, 1))
            if (hv < 0) { valid_u = 0; break }
            cp = cp * 16 + hv
            pos++
          }
          if (valid_u && cp > 0 && cp < 128) out = out sprintf("%c", cp)
          else out = out "?"
        } else {
          out = out esc
        }
      } else {
        out = out ch
      }
    }
    return out
  }
  function test_candidate(raw, strip_path,    s, idx) {
    s = raw
    if (strip_path) {
      while ((idx = index(s, "/")) > 0) {
        s = substr(s, idx + 1)
      }
      while (substr(s, 1, 1) == "-") {
        s = substr(s, 2)
      }
    }
    if (s == "") return
    s = tolower(s)
    if (s ~ vim_re) matched = 1
    else if (pass_re != "" && s ~ pass_re) matched = 1
  }
  function parse_object(    k, ch) {
    pos++
    skip_ws()
    if (substr(buf, pos, 1) == "}") { pos++; return }
    while (pos <= n) {
      skip_ws()
      k = parse_string()
      skip_ws()
      if (substr(buf, pos, 1) == ":") pos++
      depth++
      path[depth] = k
      parse_value()
      depth--
      skip_ws()
      ch = substr(buf, pos, 1)
      if (ch == ",") { pos++; continue }
      if (ch == "}") { pos++; return }
      return
    }
  }
  function parse_array(    ch) {
    pos++
    skip_ws()
    if (substr(buf, pos, 1) == "]") { pos++; return }
    while (pos <= n) {
      depth++
      path[depth] = "*"
      parse_value()
      depth--
      skip_ws()
      ch = substr(buf, pos, 1)
      if (ch == ",") { pos++; continue }
      if (ch == "]") { pos++; return }
      return
    }
  }
  function parse_value(    ch, val) {
    skip_ws()
    ch = substr(buf, pos, 1)
    if (ch == "{") { parse_object(); return }
    if (ch == "[") { parse_array(); return }
    if (ch == "\"") {
      val = parse_string()
      if (mode == "process") {
        if (depth == 3 && path[1] == "result" && path[2] == "process_info" && path[3] == "pane_id") {
          resolved_pane = val
        } else if (depth == 5 && path[1] == "result" && path[2] == "process_info" && path[3] == "foreground_processes" && path[4] == "*") {
          if (path[5] == "name") test_candidate(val, 0)
          else if (path[5] == "argv0") test_candidate(val, 1)
        }
      } else if (mode == "focus" && depth == 3 && path[1] == "result" && path[2] == "focus") {
        if (path[3] == "reason" && val != "") focus_reason = val
        else if (path[3] == "focused_pane_id") focus_pane = val
      }
      return
    }
    if (substr(buf, pos, 4) == "true") {
      pos += 4
      if (mode == "zoom" && is_zoom_path()) {
        zoomed = 1
      } else if (mode == "focus" && depth == 3 && path[1] == "result" && path[2] == "focus" && path[3] == "changed") {
        focus_changed = 1
      }
      return
    }
    if (substr(buf, pos, 5) == "false") {
      pos += 5
      return
    }
    if (substr(buf, pos, 4) == "null") {
      pos += 4
      return
    }
    while (pos <= n) {
      ch = substr(buf, pos, 1)
      if (ch == "," || ch == "}" || ch == "]" || ch == " " || ch == "\t" || ch == "\r" || ch == "\n") break
      pos++
    }
  }
  END {
    n = length(buf)
    pos = 1
    depth = 0
    parse_value()
    if (mode == "process") {
      printf "%s %s\n", (matched ? "MATCH" : "NOMATCH"), resolved_pane
    } else if (mode == "zoom") {
      printf "%s\n", (zoomed ? "ZOOMED" : "UNZOOMED")
    } else if (mode == "focus") {
      gsub(/[ \t\r\n]+/, "_", focus_reason)
      printf "%d %s %s\n", focus_changed, focus_reason, focus_pane
    }
  }
  '
}

# Step 1: Process detection (unless --focus-only or non-focus without --key)
if [ "$FOCUS_ONLY" -eq 0 ] && [ -n "$KEY" ]; then
  if [ -n "$PANE_ID" ]; then
    pi_out=$("$HERDR_BIN" pane process-info --pane "$PANE_ID")
  else
    pi_out=$("$HERDR_BIN" pane process-info)
  fi
  parsed=$(printf '%s\n' "$pi_out" | parse_json_awk "process" "$PASS_RE")
  status_word=${parsed%% *}
  resolved_id=${parsed#* }
  if [ "$resolved_id" = "$parsed" ]; then
    resolved_id=""
  fi
  if [ "$status_word" = "MATCH" ]; then
    target_pane="${PANE_ID:-$resolved_id}"
    if [ -z "$target_pane" ]; then
      printf 'herdr-nav: cannot forward key without resolved pane_id\n' >&2
      exit 1
    fi
    "$HERDR_BIN" pane send-keys "$target_pane" "$KEY" >/dev/null
    exit 0
  fi
fi

# Step 1b: Direct resize / swap actions
if [ "$ACTION" = "resize" ]; then
  set -- pane resize --direction "$DIRECTION"
  if [ -n "$AMOUNT" ]; then
    set -- "$@" --amount "$AMOUNT"
  fi
  if [ -n "$PANE_ID" ]; then
    set -- "$@" --pane "$PANE_ID"
  else
    set -- "$@" --current
  fi
  if [ "$FOCUS_ONLY" -eq 1 ]; then
    exec "$HERDR_BIN" "$@"
  fi
  "$HERDR_BIN" "$@" >/dev/null
  exit 0
fi

if [ "$ACTION" = "swap" ]; then
  set -- pane swap --direction "$DIRECTION"
  if [ -n "$PANE_ID" ]; then
    set -- "$@" --pane "$PANE_ID"
  else
    set -- "$@" --current
  fi
  if [ "$FOCUS_ONLY" -eq 1 ]; then
    exec "$HERDR_BIN" "$@"
  fi
  "$HERDR_BIN" "$@" >/dev/null
  exit 0
fi

# Step 2: Optional zoom handling
if [ "$ZOOM_MODE" = "disable" ] || [ "$ZOOM_MODE" = "unzoom" ]; then
  layout_out=""
  if [ -n "$PANE_ID" ]; then
    layout_out=$("$HERDR_BIN" pane layout --pane "$PANE_ID" 2>/dev/null || true)
  else
    layout_out=$("$HERDR_BIN" pane layout 2>/dev/null || true)
  fi
  if [ -n "$layout_out" ]; then
    zstate=$(printf '%s\n' "$layout_out" | parse_json_awk "zoom" "")
    if [ "$zstate" = "ZOOMED" ]; then
      if [ "$ZOOM_MODE" = "disable" ]; then
        if [ "$FOCUS_ONLY" -eq 1 ]; then
          printf '{"result":{"type":"pane_focus_direction","focus":{"changed":false,"reason":"zoomed"}}}\n'
        fi
        exit 0
      fi
      if [ -n "$PANE_ID" ]; then
        "$HERDR_BIN" pane zoom --pane "$PANE_ID" --off >/dev/null 2>&1 || true
      else
        "$HERDR_BIN" pane zoom --off >/dev/null 2>&1 || true
      fi
    fi
  fi
fi

# Step 3: Focus neighboring pane (with optional at_edge=wrap)
run_pane_focus() {
  _dir="$1"
  _pid="$2"
  if [ -n "$_pid" ]; then
    "$HERDR_BIN" pane focus --direction "$_dir" --pane "$_pid"
  else
    "$HERDR_BIN" pane focus --direction "$_dir" --current
  fi
}

if [ "$AT_EDGE" = "stop" ]; then
  if [ "$FOCUS_ONLY" -eq 1 ]; then
    if [ -n "$PANE_ID" ]; then
      exec "$HERDR_BIN" pane focus --direction "$DIRECTION" --pane "$PANE_ID"
    else
      exec "$HERDR_BIN" pane focus --direction "$DIRECTION" --current
    fi
  else
    run_pane_focus "$DIRECTION" "$PANE_ID" >/dev/null
  fi
  exit 0
fi

focus_out=$(run_pane_focus "$DIRECTION" "$PANE_ID")
f_info=$(printf '%s\n' "$focus_out" | parse_json_awk "focus" "")
f_changed=${f_info%% *}
f_rest=${f_info#* }
f_reason=${f_rest%% *}

if [ "$f_changed" = "0" ] && [ "$f_reason" = "no_neighbor" ]; then
  opp=$(opposite_dir "$DIRECTION")
  cur_id="$PANE_ID"
  last_ok=""
  steps=0
  while [ "$steps" -lt 32 ]; do
    w_out=$(run_pane_focus "$opp" "$cur_id" 2>/dev/null || true)
    [ -n "$w_out" ] || break
    w_info=$(printf '%s\n' "$w_out" | parse_json_awk "focus" "")
    w_changed=${w_info%% *}
    w_rest=${w_info#* }
    w_pane=${w_rest#* }
    if [ "$w_pane" = "$w_rest" ]; then
      w_pane=""
    fi
    if [ "$w_changed" != "1" ]; then
      break
    fi
    last_ok="$w_out"
    if [ -z "$w_pane" ] || [ "$w_pane" = "$cur_id" ]; then
      break
    fi
    cur_id="$w_pane"
    steps=$((steps + 1))
  done
  if [ -n "$last_ok" ]; then
    focus_out="$last_ok"
  fi
fi

if [ "$FOCUS_ONLY" -eq 1 ]; then
  printf '%s\n' "$focus_out"
fi
