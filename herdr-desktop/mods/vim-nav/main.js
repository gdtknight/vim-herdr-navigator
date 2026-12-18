// Smart Ctrl+h/j/k/l (and optional resize/swap) router for Herdr Desktop.
// Forwards keys to Neovim/Vim panes; runs pane.go / pane.resize / pane.swap on shells/agents.
import { View, div } from "gpui-kit";
import { panes, focused, run, nextCommand, checking } from "herdr";
import {
  NAV_KEYS,
  RESIZE_KEYS,
  SWAP_KEYS,
  RESIZE_PX,
  PASSTHROUGH_PROGRAMS,
} from "./config.js";

const VIM_RE = /^g?(view|l?n?vim?x?)(diff)?$/i;
const VALID_DIRS = new Set(["left", "down", "up", "right"]);

function normalizeBase(name) {
  if (typeof name !== "string" || !name) return "";
  return name.split("/").pop().replace(/^-+/, "").trim();
}

function shouldPassthrough(pane) {
  if (!pane || !pane.program) return false;
  const key = normalizeBase(pane.program.key || "");
  const name = normalizeBase(pane.program.name || "");
  const keyLower = key.toLowerCase();
  const nameLower = name.toLowerCase();

  if (keyLower === "nvim" || keyLower === "vim" || VIM_RE.test(key)) return true;
  if (nameLower === "neovim" || VIM_RE.test(name)) return true;

  if (Array.isArray(PASSTHROUGH_PROGRAMS) && PASSTHROUGH_PROGRAMS.length > 0) {
    for (const entry of PASSTHROUGH_PROGRAMS) {
      if (typeof entry !== "string" || !entry) continue;
      const target = entry.toLowerCase();
      if (keyLower === target || nameLower === target) return true;
    }
  }
  return false;
}

function activePaneInfo() {
  const list = panes() || [];
  const f = focused();
  const active =
    (f && f.pane ? list.find((p) => p.pane === f.pane) : null) ||
    list.find((p) => p.focused) ||
    null;
  return { f, active };
}

function forwardKey(keys, f) {
  if (!keys) return;
  const args = { keys };
  if (f && f.terminal) args.terminal = f.terminal;
  run("terminal.send_key", args);
}

function dispatch(cmd) {
  if (typeof cmd !== "string" || !cmd) return;

  let action = "nav";
  let dir = cmd;
  if (cmd.startsWith("resize_")) {
    action = "resize";
    dir = cmd.slice("resize_".length);
  } else if (cmd.startsWith("swap_")) {
    action = "swap";
    dir = cmd.slice("swap_".length);
  }
  if (!VALID_DIRS.has(dir)) return;

  const { f, active } = activePaneInfo();
  if (shouldPassthrough(active)) {
    const keyMap =
      action === "resize" ? RESIZE_KEYS : action === "swap" ? SWAP_KEYS : NAV_KEYS;
    forwardKey(keyMap[dir], f);
    return;
  }

  if (action === "resize") {
    const px =
      typeof RESIZE_PX === "number" && RESIZE_PX >= 1 && RESIZE_PX <= 2000
        ? Math.floor(RESIZE_PX)
        : 40;
    run("pane.resize", { direction: dir, px });
    return;
  }
  if (action === "swap") {
    run("pane.swap", { direction: dir });
    return;
  }
  run("pane.go", { direction: dir });
}

export default class VimNav extends View {
  init(_props, cx) {
    if (checking()) return;
    cx.spawn(async () => {
      for (;;) {
        const cmd = await nextCommand();
        if (!cmd) break;
        dispatch(cmd);
      }
    });
  }

  render() {
    return div().id("vim-nav-slot").size_full();
  }
}
