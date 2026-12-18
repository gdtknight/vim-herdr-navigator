#!/bin/sh
set -eu

REPO_ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
SETUP_SH="$REPO_ROOT/bin/herdr-desktop-setup.sh"

TMP_HOME=$(mktemp -d)
cleanup() {
  rm -rf "$TMP_HOME"
}
trap cleanup EXIT INT TERM

fail() {
  printf '[FAIL] desktop-setup: %s\n' "$1" >&2
  exit 1
}

pass() {
  printf '[PASS] desktop-setup: %s\n' "$1"
}

seed_home() {
  rm -rf "$TMP_HOME/mods" "$TMP_HOME/layouts" "$TMP_HOME/keys.json" "$TMP_HOME"/keys.json.bak-*
  mkdir -p "$TMP_HOME/mods" "$TMP_HOME/layouts"
  cat >"$TMP_HOME/layouts/main.json" <<'EOF'
{
  "id": "root",
  "type": "row",
  "children": [
    {
      "id": "work",
      "type": "column",
      "children": [
        {
          "id": "work-bottom",
          "type": "row",
          "size": { "px": 8 },
          "children": []
        }
      ]
    }
  ]
}
EOF
  cat >"$TMP_HOME/keys.json" <<'EOF'
{
  "global": {
    "cmd-d": "pane.split:right",
    "cmd-t": "tab.new"
  },
  "terminal": {
    "cmd-c": "terminal.copy"
  }
}
EOF
}

# 1. Invalid arguments rejected with exit 2
set +e
sh "$SETUP_SH" --layout main --home "$TMP_HOME" >/dev/null 2>&1
rc_shipped=$?
sh "$SETUP_SH" --layout ../evil --home "$TMP_HOME" >/dev/null 2>&1
rc_trav=$?
sh "$SETUP_SH" --resize-px 0 --home "$TMP_HOME" >/dev/null 2>&1
rc_px=$?
sh "$SETUP_SH" --key-left "ctrl h" --home "$TMP_HOME" >/dev/null 2>&1
rc_key=$?
set -e
[ "$rc_shipped" -eq 2 ] || fail "shipped layout 'main' should exit 2 (got $rc_shipped)"
[ "$rc_trav" -eq 2 ] || fail "path traversal layout should exit 2 (got $rc_trav)"
[ "$rc_px" -eq 2 ] || fail "invalid --resize-px should exit 2 (got $rc_px)"
[ "$rc_key" -eq 2 ] || fail "invalid key with space should exit 2 (got $rc_key)"
pass "rejects shipped layouts, path traversal, and invalid flags with exit 2"

# 2. --dry-run leaves filesystem untouched
seed_home
sh "$SETUP_SH" --home "$TMP_HOME" --with-prefix --dry-run --no-verify --no-switch >/dev/null
[ ! -d "$TMP_HOME/mods/vim-nav" ] || fail "dry-run must not create vim-nav"
[ ! -d "$TMP_HOME/mods/tmux-prefix" ] || fail "dry-run must not create tmux-prefix"
[ ! -f "$TMP_HOME/layouts/main-vim-nav.json" ] || fail "dry-run must not create cloned layout"
pass "--dry-run modifies zero files"

# 3. Default install (vim-nav only) + backup + idempotency + shipped layout preserved
seed_home
sh "$SETUP_SH" --home "$TMP_HOME" --no-verify --no-switch >/dev/null
[ -f "$TMP_HOME/mods/vim-nav/main.js" ] || fail "vim-nav/main.js missing"
[ -f "$TMP_HOME/mods/vim-nav/config.js" ] || fail "vim-nav/config.js missing"
[ ! -d "$TMP_HOME/mods/tmux-prefix" ] || fail "tmux-prefix should not be installed without --with-prefix"
[ -f "$TMP_HOME/layouts/main-vim-nav.json" ] || fail "cloned layout main-vim-nav.json missing"
sh "$SETUP_SH" --home "$TMP_HOME" --no-verify --no-switch >/dev/null

TMP_HOME="$TMP_HOME" python3 - <<'PY'
import glob, json, os, sys

home = os.environ["TMP_HOME"]
with open(os.path.join(home, "layouts", "main.json"), encoding="utf-8") as f:
    main_l = json.load(f)
assert main_l["children"][0]["children"][0]["children"] == [], "shipped main.json was mutated"

with open(os.path.join(home, "layouts", "main-vim-nav.json"), encoding="utf-8") as f:
    cloned = json.load(f)
wb_children = cloned["children"][0]["children"][0]["children"]
assert len(wb_children) == 1 and wb_children[0]["content"]["mod"] == "vim-nav", f"idempotency failed: {wb_children}"

with open(os.path.join(home, "keys.json"), encoding="utf-8") as f:
    keys = json.load(f)
assert keys["global"]["cmd-d"] == "pane.split:right"
assert keys["terminal"]["cmd-c"] == "terminal.copy"
assert keys["terminal"]["ctrl-h"] == "vim-nav.left"
assert keys["terminal"]["ctrl-j"] == "vim-nav.down"
assert keys["terminal"]["ctrl-k"] == "vim-nav.up"
assert keys["terminal"]["ctrl-l"] == "vim-nav.right"
assert "ctrl-a" not in keys["terminal"]

backups = glob.glob(os.path.join(home, "keys.json.bak-*"))
assert len(backups) == 1, f"expected exactly 1 backup across idempotent runs, got {len(backups)}"
PY
pass "default install mounts vim-nav idempotently, preserves main.json, backs up keys.json"

# 4. --with-prefix + custom keys + resize-px + passthrough
seed_home
sh "$SETUP_SH" \
  --home "$TMP_HOME" \
  --with-prefix \
  --layout custom-nav \
  --key-left alt-h \
  --key-down alt-j \
  --key-up alt-k \
  --key-right alt-l \
  --resize-px 64 \
  --passthrough "lazygit,k9s" \
  --no-verify \
  --no-switch >/dev/null

[ -f "$TMP_HOME/mods/tmux-prefix/main.js" ] || fail "tmux-prefix/main.js missing"
TMP_HOME="$TMP_HOME" python3 - <<'PY'
import json, os

home = os.environ["TMP_HOME"]
with open(os.path.join(home, "keys.json"), encoding="utf-8") as f:
    keys = json.load(f)
assert keys["terminal"]["alt-h"] == "vim-nav.left"
assert keys["terminal"]["alt-l"] == "vim-nav.right"
assert keys["terminal"]["ctrl-a"] == "mod.open:tmux-prefix"
assert keys["global"]["ctrl-alt-h"] == "tab.prev"
assert keys["global"]["ctrl-alt-l"] == "tab.next"
assert keys["global"]["ctrl-alt-x"] == "tab.close"

with open(os.path.join(home, "mods", "vim-nav", "config.js"), encoding="utf-8") as f:
    cfg = f.read()
assert '"left": "alt-h"' in cfg
assert "export const RESIZE_PX = 64;" in cfg
assert '["lazygit", "k9s"]' in cfg
PY
pass "--with-prefix, custom keys, --resize-px, and --passthrough applied accurately"

# 5. If herdr-app is installed locally, verify installed copies in TMP_HOME with `herdr-app check`
#    (never run `herdr-app check` directly on $REPO_ROOT/herdr-desktop/mods/ because it writes gpui-kit.d.ts/jsconfig.json)
if command -v herdr-app >/dev/null 2>&1; then
  HERDR_APP_HOME="$TMP_HOME" herdr-app check "$TMP_HOME/mods/vim-nav" >/dev/null
  HERDR_APP_HOME="$TMP_HOME" herdr-app check "$TMP_HOME/mods/tmux-prefix" >/dev/null
  pass "herdr-app check passed for installed vim-nav and tmux-prefix copies"
fi

# 6. --uninstall removes managed mods, layout block, and keys while keeping user bindings
sh "$SETUP_SH" --home "$TMP_HOME" --layout custom-nav --with-prefix --uninstall --no-switch >/dev/null
[ ! -d "$TMP_HOME/mods/vim-nav" ] || fail "vim-nav not removed on uninstall"
[ ! -d "$TMP_HOME/mods/tmux-prefix" ] || fail "tmux-prefix not removed on uninstall"
TMP_HOME="$TMP_HOME" python3 - <<'PY'
import json, os

home = os.environ["TMP_HOME"]
with open(os.path.join(home, "layouts", "custom-nav.json"), encoding="utf-8") as f:
    cloned = json.load(f)
assert cloned["children"][0]["children"][0]["children"] == [], "vim-nav block remained after uninstall"

with open(os.path.join(home, "keys.json"), encoding="utf-8") as f:
    keys = json.load(f)
assert keys["global"]["cmd-d"] == "pane.split:right"
assert keys["terminal"]["cmd-c"] == "terminal.copy"
for k in ("alt-h", "alt-j", "alt-k", "alt-l", "ctrl-a"):
    assert k not in keys["terminal"], f"{k} leaked after uninstall"
for k in ("ctrl-alt-h", "ctrl-alt-l", "ctrl-alt-x"):
    assert k not in keys["global"], f"{k} leaked after uninstall"
PY
pass "--uninstall cleanly removes mods, layout block, and managed keys while preserving user keys"

printf '[OK] All Herdr Desktop setup tests passed.\n'
