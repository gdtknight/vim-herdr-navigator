// Herdr TUI (tmux-style Ctrl+a) prefix leader & resize mode overlay for Herdr Desktop.
import { View, div } from "gpui-kit";
import { h_flex } from "gpui-base";
import { run, props, focused, closeOverlay, theme, checking } from "herdr";

const MODIFIER_KEYS = new Set([
  "shift",
  "control",
  "ctrl",
  "alt",
  "option",
  "cmd",
  "command",
  "platform",
  "meta",
  "super",
  "capslock",
  "fn",
]);

const RESIZE_PX = 40;
const RESIZE_LARGE_PX = 80;

export default class TmuxPrefix extends View {
  init(_props, cx) {
    this.mode = "prefix";
    const f = checking() ? null : focused();
    this.targetPane = f && f.pane ? f.pane : null;
    this.targetTerminal = f && f.terminal ? f.terminal : null;
    this.handle = cx.focus_handle();
    if (!checking()) {
      this.handle.focus();
      cx.timer.after(20, () => this.handle.focus());
    }
  }

  close() {
    const p = props();
    if (p && p.overlay) closeOverlay(p.overlay);
  }

  execAndClose(cmd, args) {
    this.close();
    run(cmd, args || {});
  }

  paneArgs(extra) {
    const args = { ...(extra || {}) };
    if (this.targetPane) args.pane = this.targetPane;
    return args;
  }

  handleResizeKey(e, cx) {
    const k = (e.key || "").toLowerCase();
    const ks = (e.keystroke || "").toLowerCase();
    if (MODIFIER_KEYS.has(k)) return;

    if (k === "escape" || k === "enter" || ks === "q" || ks === "ctrl-[") {
      this.close();
      cx.stop_propagation();
      return;
    }

    const dirMap = {
      h: "left",
      left: "left",
      j: "down",
      down: "down",
      k: "up",
      up: "up",
      l: "right",
      right: "right",
    };
    const dir = dirMap[k];
    if (dir) {
      const px = e.modifiers && e.modifiers.shift ? RESIZE_LARGE_PX : RESIZE_PX;
      run("pane.resize", this.paneArgs({ direction: dir, px }));
      cx.stop_propagation();
      return;
    }

    this.close();
    cx.stop_propagation();
  }

  handlePrefixKey(e, cx) {
    const k = (e.key || "").toLowerCase();
    const ks = (e.keystroke || "").toLowerCase();
    const ch = e.key_char || "";
    if (MODIFIER_KEYS.has(k)) return;

    cx.stop_propagation();

    if (k === "escape" || ks === "ctrl-[") {
      this.close();
      return;
    }

    // Pass literal Ctrl+a through to the focused terminal
    if (ks === "ctrl-a") {
      const args = { keys: "ctrl-a" };
      if (this.targetTerminal) args.terminal = this.targetTerminal;
      this.execAndClose("terminal.send_key", args);
      return;
    }

    // Pane split (| vertical -> right, - horizontal -> down)
    if (ch === "|" || ks === "shift-\\" || k === "|") {
      this.execAndClose("pane.split", this.paneArgs({ direction: "right" }));
      return;
    }
    if (ch === "-" || ks === "-") {
      this.execAndClose("pane.split", this.paneArgs({ direction: "down" }));
      return;
    }

    // Pane zoom (m)
    if (ks === "m") {
      this.execAndClose("pane.zoom", this.paneArgs());
      return;
    }

    // Pane resize mode (Shift+R)
    if (ks === "shift-r" || ch === "R") {
      this.mode = "resize";
      cx.notify();
      return;
    }

    // One-shot pane resize (Shift+H/J/K/L)
    const resizeMap = {
      "shift-h": "left",
      "shift-j": "down",
      "shift-k": "up",
      "shift-l": "right",
    };
    const rDir = resizeMap[ks] || ({ H: "left", J: "down", K: "up", L: "right" })[ch];
    if (rDir) {
      this.execAndClose("pane.resize", this.paneArgs({ direction: rDir, px: RESIZE_PX }));
      return;
    }

    // Tab reorder & rename (<, >, ,)
    if (ch === "<" || ks === "shift-,") {
      this.execAndClose("tab.move", { by: -1 });
      return;
    }
    if (ch === ">" || ks === "shift-.") {
      this.execAndClose("tab.move", { by: 1 });
      return;
    }
    if (ch === "," || ks === ",") {
      this.execAndClose("tab.rename", {});
      return;
    }

    // Standard tmux extras: c (new tab), x (close pane)
    if (ks === "c") {
      this.execAndClose("tab.new", {});
      return;
    }
    if (ks === "x") {
      this.execAndClose("pane.close", this.paneArgs());
      return;
    }

    // Unknown key cancels prefix cleanly
    this.close();
  }

  onKey(e, cx) {
    if (this.mode === "resize") {
      this.handleResizeKey(e, cx);
    } else {
      this.handlePrefixKey(e, cx);
    }
  }

  render() {
    const t = theme();
    const isResize = this.mode === "resize";
    const badge = isResize ? "RESIZE" : "PREFIX";
    const hint = isResize
      ? "h/j/k/l resize (Shift: 2x)  ·  Esc/Enter done"
      : "| split-v  - split-h  m zoom  H/J/K/L resize  R mode  < > , tab  c new  x close";

    return h_flex()
      .id("tmux-prefix")
      .track_focus(this.handle)
      .on_key_down((e, cx) => this.onKey(e, cx))
      .size_full()
      .px(12)
      .gap(10)
      .items_center()
      .rounded(8)
      .border_1()
      .border_color(t.accent)
      .bg(t.popover)
      .text_color(t.foreground)
      .child(
        div()
          .px(6)
          .py(2)
          .rounded(4)
          .bg(t.accent)
          .text_color(t.accent_foreground)
          .text_size(11)
          .font_semibold()
          .child(badge)
      )
      .child(div().flex_1().text_size(11.5).text_color(t.muted).child(hint));
  }
}
