#!/bin/sh
set -eu

SCRIPT_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
REPO_ROOT=$(CDPATH='' cd -- "$SCRIPT_DIR/.." && pwd)
MODS_SRC="$REPO_ROOT/herdr-desktop/mods"

APP_HOME="${HERDR_APP_HOME:-$HOME/.config/herdr-app}"
LAYOUT_NAME="main-vim-nav"
SOURCE_LAYOUT="main"
WITH_PREFIX=0
UNINSTALL=0
DRY_RUN=0
NO_VERIFY=0
NO_SWITCH=0

KEY_LEFT="ctrl-h"
KEY_DOWN="ctrl-j"
KEY_UP="ctrl-k"
KEY_RIGHT="ctrl-l"
RESIZE_PX="40"
PASSTHROUGH=""

usage() {
  cat <<'EOF'
Usage: herdr-desktop-setup.sh [options]

Install or uninstall Herdr Desktop (herdr-app) bidirectional navigation mods
and keybindings for vim-herdr-navigator.

Options:
  --with-prefix           Also install tmux-prefix (Ctrl+a split/zoom/resize/tab HUD)
                          and bind ctrl-alt-h/l/x tab shortcuts
  --uninstall             Remove installed mods, vim-nav layout block, and added keybindings
  --dry-run               Preview changes without modifying any files
  --home <dir>            Target Herdr Desktop config dir (default: $HERDR_APP_HOME or ~/.config/herdr-app)
  --layout <name>         Personal layout clone name (default: main-vim-nav; must not be main/terminals/win98)
  --source-layout <name>  Shipped/existing layout to clone from (default: main)
  --key-left <key>        Herdr Desktop key for left  (default: ctrl-h)
  --key-down <key>        Herdr Desktop key for down  (default: ctrl-j)
  --key-up <key>          Herdr Desktop key for up    (default: ctrl-k)
  --key-right <key>       Herdr Desktop key for right (default: ctrl-l)
  --resize-px <int>       Default pane.resize pixel step for vim-nav (1..2000, default: 40)
  --passthrough <list>    Comma-separated extra programs to forward keys to (e.g. lazygit,k9s)
  --no-verify             Skip `herdr-app check` verification
  --no-switch             Do not invoke `herdr-app do layout.switch`
  -h, --help              Show this help
EOF
}

die() {
  printf '[herdr-desktop-setup] ERROR: %s\n' "$1" >&2
  exit 2
}

validate_layout_name() {
  case "$1" in
    ''|*/*|*..*|*[!A-Za-z0-9._-]*)
      die "invalid layout name: $1"
      ;;
  esac
}

validate_key() {
  case "$1" in
    ''|*[!A-Za-z0-9+.,/_-]*)
      die "invalid Herdr Desktop key syntax: $1"
      ;;
  esac
}

validate_int_range() {
  case "$1" in
    ''|*[!0-9]*)
      die "invalid integer for $2: $1"
      ;;
  esac
  if [ "$1" -lt 1 ] || [ "$1" -gt 2000 ]; then
    die "$2 must be between 1 and 2000 (got $1)"
  fi
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --with-prefix)
      WITH_PREFIX=1
      shift
      ;;
    --uninstall)
      UNINSTALL=1
      shift
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    --no-verify)
      NO_VERIFY=1
      shift
      ;;
    --no-switch)
      NO_SWITCH=1
      shift
      ;;
    --home)
      [ "$#" -ge 2 ] || die "--home requires a directory path"
      APP_HOME="$2"
      shift 2
      ;;
    --layout)
      [ "$#" -ge 2 ] || die "--layout requires a layout name"
      LAYOUT_NAME="$2"
      shift 2
      ;;
    --source-layout)
      [ "$#" -ge 2 ] || die "--source-layout requires a layout name"
      SOURCE_LAYOUT="$2"
      shift 2
      ;;
    --key-left)
      [ "$#" -ge 2 ] || die "--key-left requires a key"
      KEY_LEFT="$2"
      shift 2
      ;;
    --key-down)
      [ "$#" -ge 2 ] || die "--key-down requires a key"
      KEY_DOWN="$2"
      shift 2
      ;;
    --key-up)
      [ "$#" -ge 2 ] || die "--key-up requires a key"
      KEY_UP="$2"
      shift 2
      ;;
    --key-right)
      [ "$#" -ge 2 ] || die "--key-right requires a key"
      KEY_RIGHT="$2"
      shift 2
      ;;
    --resize-px)
      [ "$#" -ge 2 ] || die "--resize-px requires an integer"
      RESIZE_PX="$2"
      shift 2
      ;;
    --passthrough)
      [ "$#" -ge 2 ] || die "--passthrough requires a comma-separated list"
      PASSTHROUGH="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      die "unknown option: $1"
      ;;
  esac
done

validate_layout_name "$LAYOUT_NAME"
validate_layout_name "$SOURCE_LAYOUT"
case "$LAYOUT_NAME" in
  main|terminals|win98)
    die "refusing to modify shipped layout '$LAYOUT_NAME'; choose a personal clone name (e.g. main-vim-nav)"
    ;;
esac

validate_key "$KEY_LEFT"
validate_key "$KEY_DOWN"
validate_key "$KEY_UP"
validate_key "$KEY_RIGHT"
validate_int_range "$RESIZE_PX" "--resize-px"

if ! command -v python3 >/dev/null 2>&1; then
  die "python3 is required for safe JSON merging"
fi

if [ ! -d "$APP_HOME" ]; then
  die "Herdr Desktop home '$APP_HOME' does not exist (launch herdr-app once first or pass --home)"
fi

if [ "$UNINSTALL" -eq 0 ] && [ ! -d "$MODS_SRC/vim-nav" ]; then
  die "bundled mods directory not found at '$MODS_SRC/vim-nav'"
fi

resolve_herdr_app() {
  if [ -n "${HERDR_APP_BIN_PATH:-}" ] && [ -x "${HERDR_APP_BIN_PATH}" ]; then
    printf '%s\n' "${HERDR_APP_BIN_PATH}"
    return 0
  fi
  command -v herdr-app 2>/dev/null || true
}

HERDR_APP_BIN=$(resolve_herdr_app)

# Run atomic install/uninstall file operations in Python 3.
SETUP_APP_HOME="$APP_HOME" \
SETUP_MODS_SRC="$MODS_SRC" \
SETUP_LAYOUT="$LAYOUT_NAME" \
SETUP_SOURCE_LAYOUT="$SOURCE_LAYOUT" \
SETUP_WITH_PREFIX="$WITH_PREFIX" \
SETUP_UNINSTALL="$UNINSTALL" \
SETUP_DRY_RUN="$DRY_RUN" \
SETUP_KEY_LEFT="$KEY_LEFT" \
SETUP_KEY_DOWN="$KEY_DOWN" \
SETUP_KEY_UP="$KEY_UP" \
SETUP_KEY_RIGHT="$KEY_RIGHT" \
SETUP_RESIZE_PX="$RESIZE_PX" \
SETUP_PASSTHROUGH="$PASSTHROUGH" \
python3 - <<'PY'
import datetime
import json
import os
import shutil
import sys
import tempfile

app_home = os.environ["SETUP_APP_HOME"]
mods_src = os.environ["SETUP_MODS_SRC"]
layout_name = os.environ["SETUP_LAYOUT"]
source_layout = os.environ["SETUP_SOURCE_LAYOUT"]
with_prefix = os.environ["SETUP_WITH_PREFIX"] == "1"
uninstall = os.environ["SETUP_UNINSTALL"] == "1"
dry_run = os.environ["SETUP_DRY_RUN"] == "1"
nav_keys = {
    "left": os.environ["SETUP_KEY_LEFT"],
    "down": os.environ["SETUP_KEY_DOWN"],
    "up": os.environ["SETUP_KEY_UP"],
    "right": os.environ["SETUP_KEY_RIGHT"],
}
resize_px = int(os.environ["SETUP_RESIZE_PX"])
passthrough_raw = os.environ["SETUP_PASSTHROUGH"]
passthrough = [p.strip() for p in passthrough_raw.split(",") if p.strip()]

prefix_tag = "[dry-run] " if dry_run else ""


def log(msg):
    print(f"[herdr-desktop-setup] {prefix_tag}{msg}")


def atomic_write_text(path, content):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    fd, tmp_path = tempfile.mkstemp(prefix=".tmp-", dir=os.path.dirname(path))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(content)
        os.replace(tmp_path, path)
    except Exception:
        if os.path.exists(tmp_path):
            os.unlink(tmp_path)
        raise


def load_json_object(path, allow_missing=False):
    if not os.path.exists(path):
        if allow_missing:
            return {}
        sys.stderr.write(f"[herdr-desktop-setup] ERROR: missing required file: {path}\n")
        sys.exit(1)
    with open(path, "r", encoding="utf-8") as f:
        data = json.load(f)
    if not isinstance(data, dict):
        sys.stderr.write(f"[herdr-desktop-setup] ERROR: expected JSON object in {path}\n")
        sys.exit(1)
    return data


def backup_file(path):
    if not os.path.exists(path):
        return None
    stamp = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
    bak = f"{path}.bak-{stamp}"
    suffix = 1
    while os.path.exists(bak):
        bak = f"{path}.bak-{stamp}-{suffix}"
        suffix += 1
    if not dry_run:
        shutil.copy2(path, bak)
    return bak


def has_vim_nav_block(node):
    if not isinstance(node, dict):
        return False
    content = node.get("content")
    if isinstance(content, dict) and content.get("mod") == "vim-nav":
        return True
    for child in node.get("children", []) or []:
        if has_vim_nav_block(child):
            return True
    return False


def mount_vim_nav(node):
    block = {
        "id": "vim-nav",
        "type": "block",
        "content": {"mod": "vim-nav"},
    }

    def insert_in_work_bottom(cur):
        if not isinstance(cur, dict):
            return False
        if cur.get("id") == "work-bottom" and isinstance(cur.get("children"), list):
            cur["children"].append(block)
            return True
        for child in cur.get("children", []) or []:
            if insert_in_work_bottom(child):
                return True
        return False

    if insert_in_work_bottom(node):
        return True

    children = node.get("children")
    if isinstance(children, list):
        children.append({
            "id": "vim-nav-host",
            "type": "row",
            "size": {"px": 1},
            "children": [block],
        })
        return True
    return False


def remove_vim_nav(node):
    removed = False
    if not isinstance(node, dict):
        return False
    children = node.get("children")
    if isinstance(children, list):
        kept = []
        for child in children:
            if isinstance(child, dict):
                content = child.get("content")
                if isinstance(content, dict) and content.get("mod") == "vim-nav":
                    removed = True
                    continue
                if child.get("id") == "vim-nav-host" and has_vim_nav_block(child):
                    removed = True
                    continue
                if remove_vim_nav(child):
                    removed = True
            kept.append(child)
        node["children"] = kept
    return removed


def render_vim_nav_config():
    return (
        "// Generated by vim-herdr-navigator bin/herdr-desktop-setup.sh\n"
        f"export const NAV_KEYS = {json.dumps(nav_keys, indent=2)};\n\n"
        "export const RESIZE_KEYS = {\n"
        '  "left": "alt-h",\n'
        '  "down": "alt-j",\n'
        '  "up": "alt-k",\n'
        '  "right": "alt-l"\n'
        "};\n\n"
        "export const SWAP_KEYS = {\n"
        '  "left": "alt-shift-h",\n'
        '  "down": "alt-shift-j",\n'
        '  "up": "alt-shift-k",\n'
        '  "right": "alt-shift-l"\n'
        "};\n\n"
        f"export const RESIZE_PX = {resize_px};\n\n"
        f"export const PASSTHROUGH_PROGRAMS = {json.dumps(passthrough)};\n"
    )


mods_dst = os.path.join(app_home, "mods")
layouts_dir = os.path.join(app_home, "layouts")
keys_path = os.path.join(app_home, "keys.json")
layout_path = os.path.join(layouts_dir, f"{layout_name}.json")
source_layout_path = os.path.join(layouts_dir, f"{source_layout}.json")

if uninstall:
    for mod in ("vim-nav", "tmux-prefix"):
        target = os.path.join(mods_dst, mod)
        if os.path.isdir(target):
            log(f"Remove mod directory: {target}")
            if not dry_run:
                shutil.rmtree(target)

    if os.path.exists(layout_path):
        layout_obj = load_json_object(layout_path)
        if remove_vim_nav(layout_obj):
            log(f"Remove vim-nav block from layout: {layout_path}")
            if not dry_run:
                atomic_write_text(layout_path, json.dumps(layout_obj, indent=2) + "\n")

    if os.path.exists(keys_path):
        keys_obj = load_json_object(keys_path)
        changed = False
        term = keys_obj.get("terminal")
        if isinstance(term, dict):
            for k in list(term.keys()):
                v = term[k]
                if isinstance(v, str) and (v.startswith("vim-nav.") or v == "mod.open:tmux-prefix"):
                    del term[k]
                    changed = True
        if with_prefix:
            glob = keys_obj.get("global")
            if isinstance(glob, dict):
                for k, expected in (
                    ("ctrl-alt-h", "tab.prev"),
                    ("ctrl-alt-l", "tab.next"),
                    ("ctrl-alt-x", "tab.close"),
                ):
                    if glob.get(k) == expected:
                        del glob[k]
                        changed = True
        if changed:
            bak = backup_file(keys_path)
            log(f"Update keys.json (removed vim-nav/tmux-prefix bindings; backup: {bak})")
            if not dry_run:
                atomic_write_text(keys_path, json.dumps(keys_obj, indent=2) + "\n")
        else:
            log("keys.json unchanged (no managed bindings found)")
    sys.exit(0)

# Install flow
vim_nav_dst = os.path.join(mods_dst, "vim-nav")
log(f"Install mod: {vim_nav_dst}")
if not dry_run:
    os.makedirs(vim_nav_dst, exist_ok=True)
    for fname in ("mod.json", "main.js"):
        shutil.copy2(os.path.join(mods_src, "vim-nav", fname), os.path.join(vim_nav_dst, fname))
    atomic_write_text(os.path.join(vim_nav_dst, "config.js"), render_vim_nav_config())

if with_prefix:
    prefix_dst = os.path.join(mods_dst, "tmux-prefix")
    log(f"Install mod: {prefix_dst}")
    if not dry_run:
        os.makedirs(prefix_dst, exist_ok=True)
        for fname in ("mod.json", "main.js"):
            shutil.copy2(os.path.join(mods_src, "tmux-prefix", fname), os.path.join(prefix_dst, fname))

# Layout clone & mount
if os.path.exists(layout_path):
    layout_obj = load_json_object(layout_path)
else:
    layout_obj = load_json_object(source_layout_path)
    log(f"Clone layout '{source_layout}' -> '{layout_name}' ({layout_path})")

if not has_vim_nav_block(layout_obj):
    if not mount_vim_nav(layout_obj):
        sys.stderr.write(f"[herdr-desktop-setup] ERROR: unable to mount vim-nav in layout {layout_path}\n")
        sys.exit(1)
    log(f"Mount vim-nav block into layout: {layout_path}")
    if not dry_run:
        atomic_write_text(layout_path, json.dumps(layout_obj, indent=2) + "\n")
elif not os.path.exists(layout_path):
    if not dry_run:
        atomic_write_text(layout_path, json.dumps(layout_obj, indent=2) + "\n")
else:
    log(f"Layout already mounts vim-nav: {layout_path}")

# keys.json merge
keys_obj = load_json_object(keys_path, allow_missing=True)
orig_serialized = json.dumps(keys_obj, sort_keys=True)

term = keys_obj.get("terminal")
if not isinstance(term, dict):
    term = {}
    keys_obj["terminal"] = term

for direction, key in nav_keys.items():
    term[key] = f"vim-nav.{direction}"

if with_prefix:
    term["ctrl-a"] = "mod.open:tmux-prefix"
    glob = keys_obj.get("global")
    if not isinstance(glob, dict):
        glob = {}
        keys_obj["global"] = glob
    glob["ctrl-alt-h"] = "tab.prev"
    glob["ctrl-alt-l"] = "tab.next"
    glob["ctrl-alt-x"] = "tab.close"

if json.dumps(keys_obj, sort_keys=True) != orig_serialized:
    bak = backup_file(keys_path)
    if bak:
        log(f"Backup existing keys.json -> {bak}")
    log(f"Merge keybindings into {keys_path}")
    if not dry_run:
        atomic_write_text(keys_path, json.dumps(keys_obj, indent=2) + "\n")
else:
    log(f"keys.json already up to date: {keys_path}")
PY

if [ "$DRY_RUN" -eq 1 ]; then
  printf '[herdr-desktop-setup] Dry run complete (no files modified).\n'
  exit 0
fi

if [ "$UNINSTALL" -eq 0 ] && [ "$NO_VERIFY" -eq 0 ] && [ -n "$HERDR_APP_BIN" ]; then
  HERDR_APP_HOME="$APP_HOME" "$HERDR_APP_BIN" check "$APP_HOME/mods/vim-nav"
  if [ "$WITH_PREFIX" -eq 1 ]; then
    HERDR_APP_HOME="$APP_HOME" "$HERDR_APP_BIN" check "$APP_HOME/mods/tmux-prefix"
  fi
fi

if [ "$NO_SWITCH" -eq 0 ] && [ -n "$HERDR_APP_BIN" ] && [ -S "$APP_HOME/herdr-app.sock" ]; then
  if [ "$UNINSTALL" -eq 1 ]; then
    HERDR_APP_HOME="$APP_HOME" "$HERDR_APP_BIN" "do" layout.switch --name "$SOURCE_LAYOUT" >/dev/null 2>&1 || true
    printf '[herdr-desktop-setup] Switched Herdr Desktop layout back to "%s".\n' "$SOURCE_LAYOUT"
  else
    HERDR_APP_HOME="$APP_HOME" "$HERDR_APP_BIN" "do" layout.switch --name "$LAYOUT_NAME" >/dev/null 2>&1 || true
    printf '[herdr-desktop-setup] Switched Herdr Desktop layout to "%s".\n' "$LAYOUT_NAME"
  fi
elif [ "$UNINSTALL" -eq 0 ]; then
  printf '[herdr-desktop-setup] Done. In Herdr Desktop, switch to layout "%s" (Cmd+Shift+L) if not already active.\n' "$LAYOUT_NAME"
fi
