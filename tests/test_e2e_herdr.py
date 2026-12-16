#!/usr/bin/env python3
"""Isolated end-to-end test against a real local `herdr` server and `nvim`.

Uses a temporary HOME, config.toml, and Unix socket path so the user's main
Herdr session and configuration are never touched.
"""

from __future__ import annotations

import json
import os
import shlex
import shutil
import socket
import subprocess
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ROUTER_BIN = ROOT / "bin" / "herdr-nav"


def sock_rpc(sock_path: Path, method: str, params: dict, req_id: str = "1") -> dict:
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
        s.settimeout(5.0)
        s.connect(str(sock_path))
        s.sendall((json.dumps({"id": req_id, "method": method, "params": params}) + "\n").encode("utf-8"))
        buf = b""
        while b"\n" not in buf:
            chunk = s.recv(65536)
            if not chunk:
                break
            buf += chunk
        return json.loads(buf.split(b"\n", 1)[0].decode("utf-8"))


def wait_for_server(sock_path: Path, timeout: float = 8.0) -> None:
    deadline = time.time() + timeout
    while time.time() < deadline:
        if sock_path.exists():
            try:
                res = sock_rpc(sock_path, "ping", {}, "ping")
                if res.get("result", {}).get("type") == "pong":
                    return
            except Exception:
                pass
        time.sleep(0.1)
    raise RuntimeError(f"Herdr test server did not become ready at {sock_path}")


def get_focused_pane(sock_path: Path, pane_id: str) -> str:
    res = sock_rpc(sock_path, "pane.layout", {"pane_id": pane_id}, "lay")
    return res["result"]["layout"]["focused_pane_id"]


def main() -> None:
    if not shutil.which("herdr"):
        print("[SKIP] herdr binary not found on PATH")
        return
    if not shutil.which("nvim"):
        print("[SKIP] nvim binary not found on PATH")
        return
    if not ROUTER_BIN.exists():
        raise RuntimeError("bin/herdr-nav missing; run `make build` first")

    with tempfile.TemporaryDirectory(prefix="herdr-nav-e2e-") as td:
        base = Path(td)
        home = base / "home"
        cfg_dir = home / ".config" / "herdr"
        cfg_dir.mkdir(parents=True, exist_ok=True)
        cfg_path = cfg_dir / "config.toml"
        sock_path = base / "herdr.sock"
        win_trace = base / "win_trace.txt"

        cfg_path.write_text(
            """onboarding = false

[update]
version_check = false
manifest_check = false

[terminal]
default_shell = "/bin/sh"
""",
            encoding="utf-8",
        )

        env = os.environ.copy()
        env["HOME"] = str(home)
        env["XDG_CONFIG_HOME"] = str(home / ".config")
        env["XDG_DATA_HOME"] = str(home / ".local" / "share")
        env["XDG_STATE_HOME"] = str(home / ".local" / "state")
        env["XDG_CACHE_HOME"] = str(home / ".cache")
        env["HERDR_CONFIG_PATH"] = str(cfg_path)
        env["HERDR_SOCKET_PATH"] = str(sock_path)
        for k in (
            "HERDR_ENV",
            "HERDR_PANE_ID",
            "HERDR_ACTIVE_PANE_ID",
            "HERDR_TAB_ID",
            "HERDR_WORKSPACE_ID",
            "HERDR_BIN_PATH",
            "HERDR_PLUGIN_ROOT",
            "HERDR_NAV_PASSTHROUGH_RE",
            "HERDR_NAV_ZOOM_BEHAVIOR",
            "HERDR_NAV_AT_EDGE",
        ):
            env.pop(k, None)

        # 1. Link plugin via `herdr plugin link` before starting server
        link_res = subprocess.run(
            ["herdr", "plugin", "link", str(ROOT)],
            env=env,
            capture_output=True,
            text=True,
            timeout=10,
        )
        assert link_res.returncode == 0, f"herdr plugin link failed: {link_res.stderr}"
        print("[PASS] e2e: herdr plugin link succeeded")

        server = subprocess.Popen(
            ["herdr", "server"],
            env=env,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        try:
            wait_for_server(sock_path)

            # Create workspace + split into pane1 (left, shell) and pane2 (right, nvim)
            ws = sock_rpc(sock_path, "workspace.create", {"label": "e2e", "focus": True}, "ws")
            pane1 = ws["result"]["root_pane"]["pane_id"]
            sp = sock_rpc(sock_path, "pane.split", {"target_pane_id": pane1, "direction": "right", "focus": True}, "sp")
            pane2 = sp["result"]["pane"]["pane_id"]
            time.sleep(0.3)

            # 2. Verify `herdr plugin action invoke` executes relative `bin/herdr-nav`
            inv = subprocess.run(
                ["herdr", "plugin", "action", "invoke", "vim-herdr-navigator.left"],
                env=env,
                capture_output=True,
                text=True,
                timeout=10,
            )
            assert inv.returncode == 0, f"plugin action invoke failed: {inv.stdout}\n{inv.stderr}"
            deadline = time.time() + 3.0
            while time.time() < deadline and get_focused_pane(sock_path, pane1) != pane1:
                time.sleep(0.05)
            assert get_focused_pane(sock_path, pane1) == pane1, "plugin_action left should focus pane1 from shell pane2"
            print("[PASS] e2e: herdr plugin action invoke executes bin/herdr-nav (pane2 -> pane1)")

            # Move focus back to pane2 via plugin_action right
            inv_r = subprocess.run(
                ["herdr", "plugin", "action", "invoke", "vim-herdr-navigator.right"],
                env=env,
                capture_output=True,
                text=True,
                timeout=10,
            )
            assert inv_r.returncode == 0, f"plugin action right failed: {inv_r.stderr}"
            deadline = time.time() + 3.0
            while time.time() < deadline and get_focused_pane(sock_path, pane1) != pane2:
                time.sleep(0.05)
            assert get_focused_pane(sock_path, pane1) == pane2, "plugin_action right should return to pane2"
            print("[PASS] e2e: herdr plugin action invoke right (pane1 -> pane2)")

            # 3. Launch real Neovim with 2 vertical splits inside pane2
            init_lua = base / "e2e_init.lua"
            init_lua.write_text(
                f"""
vim.opt.runtimepath:prepend({json.dumps(str(ROOT))})
require("herdr_navigator").setup({{}})
local function log_win(tag)
  local f = io.open({json.dumps(str(win_trace))}, "a")
  if f then
    f:write(tag .. ":" .. tostring(vim.api.nvim_get_current_win()) .. "\\n")
    f:close()
  end
end
vim.api.nvim_create_autocmd("VimEnter", {{
  once = true,
  callback = function()
    vim.cmd("vsplit")
    vim.cmd("wincmd l") -- start on right-hand Neovim split
    log_win("START")
    vim.api.nvim_create_autocmd("WinEnter", {{
      callback = function() log_win("WIN") end,
    }})
  end,
}})
""",
                encoding="utf-8",
            )
            sock_rpc(
                sock_path,
                "pane.send_text",
                {"pane_id": pane2, "text": f"nvim -u {shlex.quote(str(init_lua))}\n"},
                "nv",
            )

            # Wait until Neovim starts and flushes START line
            deadline = time.time() + 6.0
            start_lines: list[str] = []
            while time.time() < deadline:
                if win_trace.exists():
                    start_lines = win_trace.read_text(encoding="utf-8").strip().splitlines()
                    if start_lines and ":" in start_lines[0]:
                        break
                time.sleep(0.1)
            assert start_lines and ":" in start_lines[0], "Neovim failed to log START inside pane2"
            start_win = start_lines[0].split(":")[1]

            # Step 3a: First left press inside right Neovim split -> must move to left Neovim split (pane stays pane2)
            r1 = subprocess.run(
                ["herdr", "plugin", "action", "invoke", "vim-herdr-navigator.left"],
                env=env,
                capture_output=True,
                text=True,
                timeout=10,
            )
            assert r1.returncode == 0, r1.stderr
            deadline = time.time() + 3.0
            while time.time() < deadline:
                lines = win_trace.read_text(encoding="utf-8").strip().splitlines()
                if len(lines) >= 2:
                    break
                time.sleep(0.05)
            lines = win_trace.read_text(encoding="utf-8").strip().splitlines()
            assert len(lines) >= 2 and lines[-1].split(":")[1] != start_win, f"Neovim did not move to inner left split: {lines}"
            assert get_focused_pane(sock_path, pane1) == pane2, "Herdr focus must remain on pane2 during inner split move"
            print("[PASS] e2e: right Neovim split -> left Neovim split via plugin_action + send_keys")

            # Step 3b: Second left press at Neovim left edge -> Neovim vim.uv socket shifts Herdr focus to pane1!
            r2 = subprocess.run(
                ["herdr", "plugin", "action", "invoke", "vim-herdr-navigator.left"],
                env=env,
                capture_output=True,
                text=True,
                timeout=10,
            )
            assert r2.returncode == 0, r2.stderr
            deadline = time.time() + 3.0
            while time.time() < deadline and get_focused_pane(sock_path, pane1) != pane1:
                time.sleep(0.05)
            assert get_focused_pane(sock_path, pane1) == pane1, "Neovim left edge should cross into Herdr pane1"
            print("[PASS] e2e: Neovim left edge -> Herdr pane1 via vim.uv direct socket")

            # Step 3c: Right press from shell pane1 -> returns focus to Neovim pane2
            r3 = subprocess.run(
                ["herdr", "plugin", "action", "invoke", "vim-herdr-navigator.right"],
                env=env,
                capture_output=True,
                text=True,
                timeout=10,
            )
            assert r3.returncode == 0, r3.stderr
            deadline = time.time() + 3.0
            while time.time() < deadline and get_focused_pane(sock_path, pane1) != pane2:
                time.sleep(0.05)
            assert get_focused_pane(sock_path, pane1) == pane2, "shell pane1 right should return to Neovim pane2"
            print("[PASS] e2e: Herdr pane1 -> Neovim pane2 return trip")

            # 4. Real Herdr zoom_behavior=disable & unzoom via C99 router --focus-only
            sock_rpc(sock_path, "pane.zoom", {"pane_id": pane2, "mode": "on"}, "zon")
            r_dis = subprocess.run(
                [str(ROUTER_BIN), "--focus-only", "--zoom", "disable", "left"],
                env={**env, "HERDR_PANE_ID": pane2},
                capture_output=True,
                text=True,
                timeout=5,
            )
            assert r_dis.returncode == 0, r_dis.stderr
            dis_json = json.loads(r_dis.stdout.strip())
            assert dis_json["result"]["focus"]["changed"] is False
            assert get_focused_pane(sock_path, pane1) == pane2
            print("[PASS] e2e: real Herdr zoom_behavior=disable keeps focus & zoom")

            r_unz = subprocess.run(
                [str(ROUTER_BIN), "--focus-only", "--zoom", "unzoom", "left"],
                env={**env, "HERDR_PANE_ID": pane2},
                capture_output=True,
                text=True,
                timeout=5,
            )
            assert r_unz.returncode == 0, r_unz.stderr
            lay_after = sock_rpc(sock_path, "pane.layout", {"pane_id": pane1}, "lafter")["result"]["layout"]
            assert lay_after["focused_pane_id"] == pane1
            assert lay_after["zoomed"] is False
            print("[PASS] e2e: real Herdr zoom_behavior=unzoom unzooms and shifts focus to pane1")

            # 5. Real Herdr at_edge=wrap from leftmost pane1 -> wraps to rightmost pane2 via pane.focus
            r_wrap = subprocess.run(
                [str(ROUTER_BIN), "--focus-only", "--at-edge", "wrap", "left"],
                env={**env, "HERDR_PANE_ID": pane1},
                capture_output=True,
                text=True,
                timeout=5,
            )
            assert r_wrap.returncode == 0, r_wrap.stderr
            wrap_json = json.loads(r_wrap.stdout.strip())
            assert wrap_json["result"]["focus"]["changed"] is True, wrap_json
            assert wrap_json["result"]["focus"]["focused_pane_id"] == pane2, wrap_json
            assert get_focused_pane(sock_path, pane1) == pane2
            print("[PASS] e2e: real Herdr --at-edge wrap wraps pane1 left -> pane2")

            # 6. Real Herdr pane.resize and pane.swap via C99 router --focus-only
            lay_pre = sock_rpc(sock_path, "pane.layout", {"pane_id": pane1}, "lpre")["result"]["layout"]
            p1_pre = next(p for p in lay_pre["panes"] if p["pane_id"] == pane1)
            r_res = subprocess.run(
                [str(ROUTER_BIN), "--focus-only", "--action", "resize", "--amount", "0.1", "right"],
                env={**env, "HERDR_PANE_ID": pane1},
                capture_output=True,
                text=True,
                timeout=5,
            )
            assert r_res.returncode == 0, r_res.stderr
            res_json = json.loads(r_res.stdout.strip())
            assert res_json["result"]["resize"]["changed"] is True, res_json
            lay_post = sock_rpc(sock_path, "pane.layout", {"pane_id": pane1}, "lpost")["result"]["layout"]
            p1_post = next(p for p in lay_post["panes"] if p["pane_id"] == pane1)
            assert p1_post["rect"]["width"] != p1_pre["rect"]["width"], (p1_pre, p1_post)
            print("[PASS] e2e: real Herdr --action resize adjusts pane rect width")

            r_sw = subprocess.run(
                [str(ROUTER_BIN), "--focus-only", "--action", "swap", "right"],
                env={**env, "HERDR_PANE_ID": pane1},
                capture_output=True,
                text=True,
                timeout=5,
            )
            assert r_sw.returncode == 0, r_sw.stderr
            sw_json = json.loads(r_sw.stdout.strip())
            assert sw_json["result"]["swap"]["changed"] is True, sw_json
            lay_sw = sock_rpc(sock_path, "pane.layout", {"pane_id": pane1}, "lsw")["result"]["layout"]
            p1_sw = next(p for p in lay_sw["panes"] if p["pane_id"] == pane1)
            assert p1_sw["rect"]["x"] > 0, f"pane1 should have swapped to right side: {p1_sw}"
            print("[PASS] e2e: real Herdr --action swap exchanges pane1 and pane2 positions")

            print("[OK] All real Herdr E2E tests passed.")
        finally:
            try:
                subprocess.run(["herdr", "server", "stop"], env=env, capture_output=True, timeout=5)
            except Exception:
                pass
            server.terminate()
            try:
                server.wait(timeout=3)
            except subprocess.TimeoutExpired:
                server.kill()
                try:
                    server.wait(timeout=3)
                except subprocess.TimeoutExpired:
                    pass


if __name__ == "__main__":
    main()
