#!/usr/bin/env python3
"""Integration tests for Classic Vim 3-tier backend (ch_open unix socket + --focus-only fallback)."""

from __future__ import annotations

import json
import os
import shutil
import socket
import subprocess
import tempfile
import threading
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


class MockHerdrServer:
    def __init__(self, sock_path: Path, handler) -> None:
        self.sock_path = sock_path
        self.handler = handler
        self.requests: list[dict] = []
        self._stop = threading.Event()
        self._srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self._srv.bind(str(sock_path))
        self._srv.listen(8)
        self._srv.settimeout(0.1)
        self._thread = threading.Thread(target=self._run, daemon=True)

    def start(self) -> None:
        self._thread.start()

    def _run(self) -> None:
        while not self._stop.is_set():
            try:
                conn, _ = self._srv.accept()
            except socket.timeout:
                continue
            except OSError:
                break
            try:
                buf = b""
                while b"\n" not in buf:
                    chunk = conn.recv(65536)
                    if not chunk:
                        break
                    buf += chunk
                if buf:
                    req = json.loads(buf.split(b"\n", 1)[0].decode("utf-8"))
                    self.requests.append(req)
                    resp = self.handler(req)
                    conn.sendall((json.dumps(resp) + "\n").encode("utf-8"))
            finally:
                conn.close()

    def stop(self) -> None:
        self._stop.set()
        self._srv.close()
        self._thread.join(timeout=2)


def run_vim_script(
    script_body: str,
    extra_env: dict[str, str],
    rtp_root: Path | None = None,
) -> subprocess.CompletedProcess:
    env = os.environ.copy()
    for k in (
        "HERDR_PANE_ID",
        "HERDR_ACTIVE_PANE_ID",
        "HERDR_SOCKET_PATH",
        "HERDR_BIN_PATH",
        "HERDR_NAV_ZOOM_BEHAVIOR",
        "HERDR_NAV_AT_EDGE",
        "HC_TERMINAL_ID",
        "HERDR_APP_BIN_PATH",
        "TMUX",
    ):
        env.pop(k, None)
    env.update(extra_env)
    use_root = rtp_root if rtp_root is not None else ROOT
    with tempfile.NamedTemporaryFile("w", suffix=".vim", delete=False) as tf:
        tf.write(f"set runtimepath^={use_root}\n")
        tf.write("runtime plugin/herdr_navigator.vim\n")
        tf.write(script_body)
        tf.write("\nqa!\n")
        path = tf.name
    try:
        return subprocess.run(
            ["vim", "-Nu", "NONE", "--not-a-term", "-S", path],
            env=env,
            capture_output=True,
            text=True,
            timeout=10,
        )
    finally:
        os.unlink(path)


def test_01_vim_socket_preserve_and_save() -> None:
    with tempfile.TemporaryDirectory() as td:
        sock = Path(td) / "herdr.sock"
        target_file = Path(td) / "doc.txt"
        target_file.write_text("before\n", encoding="utf-8")

        def h(req):
            if req["method"] == "pane.focus_direction":
                return {
                    "id": req["id"],
                    "result": {"type": "pane_focus_direction", "focus": {"changed": True}},
                }
            return {"id": req["id"], "result": {"type": "ok"}}

        srv = MockHerdrServer(sock, h)
        srv.start()
        try:
            script = f"""
let g:herdr_navigator_zoom_behavior = 'preserve'
let g:herdr_navigator_save_on_switch = 'update'
edit {target_file}
call setline(1, 'after')
call herdr_navigator#navigate('right', 1)
let i = 0
while herdr_navigator#is_in_flight() && i < 80
  sleep 10m
  let i += 1
endwhile
"""
            proc = run_vim_script(script, {"HERDR_PANE_ID": "w1:p1", "HERDR_SOCKET_PATH": str(sock)})
            assert proc.returncode == 0, proc.stderr
            assert [r["method"] for r in srv.requests] == ["pane.focus_direction"], srv.requests
            assert srv.requests[0]["params"] == {"direction": "right", "pane_id": "w1:p1"}
            assert target_file.read_text(encoding="utf-8").strip() == "after"
            print("[PASS] vim-socket: Tier 1 ch_open(unix) preserve + save_on_switch")
        finally:
            srv.stop()


def test_02_vim_socket_zoom_disable_and_unzoom() -> None:
    with tempfile.TemporaryDirectory() as td:
        sock = Path(td) / "herdr.sock"

        def h_disable(req):
            if req["method"] == "pane.layout":
                return {"id": req["id"], "result": {"type": "pane_layout", "layout": {"zoomed": True}}}
            raise AssertionError(f"Unexpected in disable: {req}")

        srv = MockHerdrServer(sock, h_disable)
        srv.start()
        try:
            script = """
let g:herdr_navigator_zoom_behavior = 'disable'
call herdr_navigator#navigate('left', 1)
let i = 0
while herdr_navigator#is_in_flight() && i < 80
  sleep 10m
  let i += 1
endwhile
"""
            proc = run_vim_script(script, {"HERDR_PANE_ID": "w1:p1", "HERDR_SOCKET_PATH": str(sock)})
            assert proc.returncode == 0, proc.stderr
            assert [r["method"] for r in srv.requests] == ["pane.layout"]
            print("[PASS] vim-socket: Tier 1 zoom_behavior=disable blocks focus")
        finally:
            srv.stop()

    with tempfile.TemporaryDirectory() as td:
        sock = Path(td) / "herdr.sock"

        def h_unzoom(req):
            if req["method"] == "pane.layout":
                return {"id": req["id"], "result": {"type": "pane_layout", "layout": {"zoomed": True}}}
            if req["method"] == "pane.zoom":
                return {"id": req["id"], "result": {"type": "pane_zoom", "zoom": {"changed": True, "zoomed": False}}}
            if req["method"] == "pane.focus_direction":
                return {"id": req["id"], "result": {"type": "pane_focus_direction", "focus": {"changed": True}}}
            return {"id": req["id"], "result": {"type": "ok"}}

        srv = MockHerdrServer(sock, h_unzoom)
        srv.start()
        try:
            script = """
let g:herdr_navigator_zoom_behavior = 'unzoom'
call herdr_navigator#navigate('down', 1)
let i = 0
while herdr_navigator#is_in_flight() && i < 80
  sleep 10m
  let i += 1
endwhile
"""
            proc = run_vim_script(script, {"HERDR_PANE_ID": "w1:p1", "HERDR_SOCKET_PATH": str(sock)})
            assert proc.returncode == 0, proc.stderr
            assert [r["method"] for r in srv.requests] == [
                "pane.layout",
                "pane.zoom",
                "pane.focus_direction",
            ], srv.requests
            print("[PASS] vim-socket: Tier 1 zoom_behavior=unzoom calls layout -> zoom(off) -> focus")
        finally:
            srv.stop()


def test_03_vim_tier2_fallback_when_socket_unavailable() -> None:
    with tempfile.TemporaryDirectory() as td:
        mock_herdr = Path(td) / "herdr"
        log_file = Path(td) / "calls.log"
        mock_herdr.write_text(
            f"""#!/bin/sh
echo "$@" >> "{log_file}"
printf '{{"id":"f","result":{{"type":"pane_focus_direction","focus":{{"changed":true}}}}}}\\n'
""",
            encoding="utf-8",
        )
        mock_herdr.chmod(0o755)
        script = """
let g:herdr_navigator_zoom_behavior = 'preserve'
call herdr_navigator#navigate('up', 1)
let i = 0
while herdr_navigator#is_in_flight() && i < 100
  sleep 10m
  let i += 1
endwhile
"""
        proc = run_vim_script(
            script,
            {
                "HERDR_PANE_ID": "w1:p1",
                "HERDR_SOCKET_PATH": str(Path(td) / "missing.sock"),
                "HERDR_BIN_PATH": str(mock_herdr),
            },
        )
        assert proc.returncode == 0, proc.stderr
        calls = log_file.read_text(encoding="utf-8").strip().splitlines()
        assert any("pane focus --direction up --pane w1:p1" in c for c in calls), calls
        print("[PASS] vim-socket: socket failure cleanly falls back via --focus-only / CLI")


def test_04_vim_socket_hang_timeout_recovers_in_flight() -> None:
    with tempfile.TemporaryDirectory() as td:
        sock = Path(td) / "hang.sock"
        log_file = Path(td) / "calls.log"
        mock_herdr = Path(td) / "herdr"
        mock_herdr.write_text(
            f"""#!/bin/sh
echo "$@" >> "{log_file}"
printf '{{"id":"f","result":{{"type":"pane_focus_direction","focus":{{"changed":true}}}}}}\\n'
""",
            encoding="utf-8",
        )
        mock_herdr.chmod(0o755)

        # Build an unbuilt plugin rtp (no bin/herdr-nav) so timeout falls straight to mock CLI
        unbuilt_rtp = Path(td) / "rtp"
        unbuilt_rtp.mkdir()
        (unbuilt_rtp / "plugin").symlink_to(ROOT / "plugin")
        (unbuilt_rtp / "autoload").symlink_to(ROOT / "autoload")

        stop_evt = threading.Event()
        srv_sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        srv_sock.bind(str(sock))
        srv_sock.listen(4)
        srv_sock.settimeout(0.1)
        held_conns: list[socket.socket] = []

        def accept_and_hang() -> None:
            while not stop_evt.is_set():
                try:
                    conn, _ = srv_sock.accept()
                except socket.timeout:
                    continue
                except OSError:
                    break
                held_conns.append(conn)
                try:
                    conn.recv(4096)
                except OSError:
                    pass
                # Intentionally keep connection open without writing a response
                stop_evt.wait(timeout=3.0)

        t = threading.Thread(target=accept_and_hang, daemon=True)
        t.start()
        try:
            marker = Path(td) / "in_flight.txt"
            script = f"""
let g:herdr_navigator_socket_timeout_ms = 80
let g:herdr_navigator_zoom_behavior = 'preserve'
call herdr_navigator#navigate('right', 1)
let i = 0
while herdr_navigator#is_in_flight() && i < 150
  sleep 10m
  let i += 1
endwhile
call writefile([string(herdr_navigator#is_in_flight())], '{marker}')
"""
            proc = run_vim_script(
                script,
                {
                    "HERDR_PANE_ID": "w1:p1",
                    "HERDR_SOCKET_PATH": str(sock),
                    "HERDR_BIN_PATH": str(mock_herdr),
                },
                rtp_root=unbuilt_rtp,
            )
            assert proc.returncode == 0, proc.stderr
            assert marker.read_text(encoding="utf-8").strip() == "0", "in_flight must clear after socket hang timeout"
            calls = log_file.read_text(encoding="utf-8").strip().splitlines()
            assert any("pane focus --direction right --pane w1:p1" in c for c in calls), calls
            print("[PASS] vim-socket: Tier 1 async hang timeout closes channel, falls back, and clears in_flight")
        finally:
            stop_evt.set()
            for c in held_conns:
                try:
                    c.close()
                except OSError:
                    pass
            srv_sock.close()
            t.join(timeout=2)


def test_05_vim_tier3_cli_zoom_disable_and_unzoom() -> None:
    with tempfile.TemporaryDirectory() as td:
        unbuilt_rtp = Path(td) / "rtp"
        unbuilt_rtp.mkdir()
        (unbuilt_rtp / "plugin").symlink_to(ROOT / "plugin")
        (unbuilt_rtp / "autoload").symlink_to(ROOT / "autoload")

        log_file = Path(td) / "calls.log"
        mock_herdr = Path(td) / "herdr"
        mock_herdr.write_text(
            f"""#!/bin/sh
echo "$@" >> "{log_file}"
case "$1 $2" in
  "pane layout")
    printf '{{"id":"l","result":{{"type":"pane_layout","layout":{{"zoomed":true}}}}}}\\n'
    ;;
  "pane zoom")
    printf '{{"id":"z","result":{{"type":"pane_zoom","zoom":{{"changed":true,"zoomed":false}}}}}}\\n'
    ;;
  "pane focus")
    printf '{{"id":"f","result":{{"type":"pane_focus_direction","focus":{{"changed":true}}}}}}\\n'
    ;;
esac
""",
            encoding="utf-8",
        )
        mock_herdr.chmod(0o755)

        # 5a. disable blocks pane focus and skips save_on_switch
        doc_disable = Path(td) / "disable.txt"
        doc_disable.write_text("before\n", encoding="utf-8")
        script_disable = f"""
let g:herdr_navigator_zoom_behavior = 'disable'
let g:herdr_navigator_save_on_switch = 'update'
edit {doc_disable}
call setline(1, 'unsaved')
call herdr_navigator#navigate('left', 1)
let i = 0
while herdr_navigator#is_in_flight() && i < 100
  sleep 10m
  let i += 1
endwhile
"""
        proc = run_vim_script(
            script_disable,
            {"HERDR_PANE_ID": "w1:p1", "HERDR_BIN_PATH": str(mock_herdr)},
            rtp_root=unbuilt_rtp,
        )
        assert proc.returncode == 0, proc.stderr
        calls_disable = log_file.read_text(encoding="utf-8").strip().splitlines()
        assert calls_disable == ["pane layout --pane w1:p1"], calls_disable
        assert doc_disable.read_text(encoding="utf-8").strip() == "before"

        # 5b. unzoom calls layout -> zoom --off -> focus and saves modified buffer
        log_file.write_text("", encoding="utf-8")
        doc_unzoom = Path(td) / "unzoom.txt"
        doc_unzoom.write_text("before\n", encoding="utf-8")
        script_unzoom = f"""
let g:herdr_navigator_zoom_behavior = 'unzoom'
let g:herdr_navigator_save_on_switch = 'update'
edit {doc_unzoom}
call setline(1, 'saved-after-unzoom')
call herdr_navigator#navigate('down', 1)
let i = 0
while herdr_navigator#is_in_flight() && i < 100
  sleep 10m
  let i += 1
endwhile
"""
        proc2 = run_vim_script(
            script_unzoom,
            {"HERDR_PANE_ID": "w1:p1", "HERDR_BIN_PATH": str(mock_herdr)},
            rtp_root=unbuilt_rtp,
        )
        assert proc2.returncode == 0, proc2.stderr
        calls_unzoom = log_file.read_text(encoding="utf-8").strip().splitlines()
        assert calls_unzoom == [
            "pane layout --pane w1:p1",
            "pane zoom --pane w1:p1 --off",
            "pane focus --direction down --pane w1:p1",
        ], calls_unzoom
        assert doc_unzoom.read_text(encoding="utf-8").strip() == "saved-after-unzoom"
        print("[PASS] vim-socket: Tier 3 CLI fallback enforces zoom_behavior=disable and unzoom")


def test_06_vim_socket_immediate_close_recovers_cleanly() -> None:
    with tempfile.TemporaryDirectory() as td:
        sock = Path(td) / "eof.sock"
        log_file = Path(td) / "calls.log"
        mock_herdr = Path(td) / "herdr"
        mock_herdr.write_text(
            f"""#!/bin/sh
echo "$@" >> "{log_file}"
printf '{{"id":"f","result":{{"type":"pane_focus_direction","focus":{{"changed":true}}}}}}\\n'
""",
            encoding="utf-8",
        )
        mock_herdr.chmod(0o755)

        unbuilt_rtp = Path(td) / "rtp"
        unbuilt_rtp.mkdir()
        (unbuilt_rtp / "plugin").symlink_to(ROOT / "plugin")
        (unbuilt_rtp / "autoload").symlink_to(ROOT / "autoload")

        stop_evt = threading.Event()
        srv_sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        srv_sock.bind(str(sock))
        srv_sock.listen(4)
        srv_sock.settimeout(0.1)

        def accept_and_close() -> None:
            while not stop_evt.is_set():
                try:
                    conn, _ = srv_sock.accept()
                except socket.timeout:
                    continue
                except OSError:
                    break
                conn.close()

        t = threading.Thread(target=accept_and_close, daemon=True)
        t.start()
        try:
            marker = Path(td) / "in_flight.txt"
            script = f"""
let g:herdr_navigator_zoom_behavior = 'preserve'
call herdr_navigator#navigate('left', 1)
let i = 0
while herdr_navigator#is_in_flight() && i < 150
  sleep 10m
  let i += 1
endwhile
call writefile([string(herdr_navigator#is_in_flight())], '{marker}')
"""
            proc = run_vim_script(
                script,
                {
                    "HERDR_PANE_ID": "w1:p1",
                    "HERDR_SOCKET_PATH": str(sock),
                    "HERDR_BIN_PATH": str(mock_herdr),
                },
                rtp_root=unbuilt_rtp,
            )
            assert proc.returncode == 0, proc.stderr
            assert marker.read_text(encoding="utf-8").strip() == "0", "in_flight must clear on immediate EOF"
            calls = log_file.read_text(encoding="utf-8").strip().splitlines()
            assert calls == ["pane focus --direction left --pane w1:p1"], calls
            print("[PASS] vim-socket: immediate server close recovers cleanly without E906 or in_flight leak")
        finally:
            stop_evt.set()
            srv_sock.close()
            t.join(timeout=2)


def test_07_vim_wall_saves_hidden_and_other_tab_buffers() -> None:
    with tempfile.TemporaryDirectory() as td:
        sock = Path(td) / "herdr.sock"
        hidden_file = Path(td) / "hidden.txt"
        tab_file = Path(td) / "other_tab.txt"
        cur_file = Path(td) / "current.txt"
        hidden_file.write_text("hidden-orig\n", encoding="utf-8")
        tab_file.write_text("tab-orig\n", encoding="utf-8")
        cur_file.write_text("cur-orig\n", encoding="utf-8")

        def h(req):
            if req["method"] == "pane.focus_direction":
                # Also verify `"error": null` is treated as success, not error
                return {
                    "id": req["id"],
                    "error": None,
                    "result": {"type": "pane_focus_direction", "focus": {"changed": True}},
                }
            return {"id": req["id"], "result": {"type": "ok"}}

        srv = MockHerdrServer(sock, h)
        srv.start()
        try:
            win_check = Path(td) / "win_check.txt"
            script = f"""
set hidden
let g:herdr_navigator_zoom_behavior = 'preserve'
let g:herdr_navigator_save_on_switch = 'wall'
edit {hidden_file}
call setline(1, 'hidden-saved')
enew
edit {tab_file}
call setline(1, 'tab-saved')
tabnew {cur_file}
call setline(1, 'cur-saved')
let s:before_win = win_getid()
call herdr_navigator#navigate('right', 1)
let i = 0
while herdr_navigator#is_in_flight() && i < 100
  sleep 10m
  let i += 1
endwhile
call writefile([string(win_getid() == s:before_win)], '{win_check}')
"""
            proc = run_vim_script(script, {"HERDR_PANE_ID": "w1:p1", "HERDR_SOCKET_PATH": str(sock)})
            assert proc.returncode == 0, proc.stderr
            assert hidden_file.read_text(encoding="utf-8").strip() == "hidden-saved"
            assert tab_file.read_text(encoding="utf-8").strip() == "tab-saved"
            assert cur_file.read_text(encoding="utf-8").strip() == "cur-saved"
            assert win_check.read_text(encoding="utf-8").strip() == "1", "original window must be restored"
            print("[PASS] vim-socket: save_on_switch='wall' saves hidden + other-tab buffers and accepts error:null")
        finally:
            srv.stop()


def test_08_vim_null_result_and_bufhidden_wipe_safety() -> None:
    # 8a. result: null must NOT raise E1531 or deadlock s:in_flight
    with tempfile.TemporaryDirectory() as td:
        sock = Path(td) / "null_res.sock"

        def h_null(req):
            return {"id": req["id"], "result": None}

        srv = MockHerdrServer(sock, h_null)
        srv.start()
        try:
            marker = Path(td) / "in_flight.txt"
            script = f"""
let g:herdr_navigator_zoom_behavior = 'preserve'
call herdr_navigator#navigate('left', 1)
let i = 0
while herdr_navigator#is_in_flight() && i < 100
  sleep 10m
  let i += 1
endwhile
call writefile([string(herdr_navigator#is_in_flight())], '{marker}')
"""
            proc = run_vim_script(script, {"HERDR_PANE_ID": "w1:p1", "HERDR_SOCKET_PATH": str(sock)})
            assert proc.returncode == 0, proc.stderr
            assert marker.read_text(encoding="utf-8").strip() == "0", "in_flight must clear on result:null"
        finally:
            srv.stop()

    # 8b. save_on_switch='wall' preserves active bufhidden=wipe buffer while saving hidden file
    with tempfile.TemporaryDirectory() as td:
        sock = Path(td) / "wipe.sock"
        hidden_file = Path(td) / "hidden.txt"
        hidden_file.write_text("orig\n", encoding="utf-8")

        def h_ok(req):
            return {
                "id": req["id"],
                "result": {"type": "pane_focus_direction", "focus": {"changed": True}},
            }

        srv = MockHerdrServer(sock, h_ok)
        srv.start()
        try:
            check_file = Path(td) / "wipe_check.txt"
            script = f"""
set hidden
let g:herdr_navigator_zoom_behavior = 'preserve'
let g:herdr_navigator_save_on_switch = 'wall'
edit {hidden_file}
call setline(1, 'saved-from-hidden')
enew
setlocal buftype=nofile bufhidden=wipe
let s:scratch_buf = bufnr('%')
call herdr_navigator#navigate('right', 1)
let i = 0
while herdr_navigator#is_in_flight() && i < 100
  sleep 10m
  let i += 1
endwhile
call writefile([string(bufexists(s:scratch_buf)), string(bufnr('%') == s:scratch_buf), &bufhidden], '{check_file}')
"""
            proc = run_vim_script(script, {"HERDR_PANE_ID": "w1:p1", "HERDR_SOCKET_PATH": str(sock)})
            assert proc.returncode == 0, proc.stderr
            assert hidden_file.read_text(encoding="utf-8").strip() == "saved-from-hidden"
            lines = check_file.read_text(encoding="utf-8").strip().splitlines()
            assert lines == ["1", "1", "wipe"], lines
            print("[PASS] vim-socket: result:null avoids E1531 and wall preserves bufhidden=wipe buffer")
        finally:
            srv.stop()


def test_09_vim_newline_only_cli_output_no_e684() -> None:
    with tempfile.TemporaryDirectory() as td:
        unbuilt_rtp = Path(td) / "rtp"
        unbuilt_rtp.mkdir()
        (unbuilt_rtp / "plugin").symlink_to(ROOT / "plugin")
        (unbuilt_rtp / "autoload").symlink_to(ROOT / "autoload")

        mock_herdr = Path(td) / "herdr"
        mock_herdr.write_text("#!/bin/sh\nprintf '\\n\\n'\n", encoding="utf-8")
        mock_herdr.chmod(0o755)
        marker = Path(td) / "in_flight.txt"
        script = f"""
let g:herdr_navigator_zoom_behavior = 'disable'
call herdr_navigator#navigate('left', 1)
let i = 0
while herdr_navigator#is_in_flight() && i < 100
  sleep 10m
  let i += 1
endwhile
call writefile([string(herdr_navigator#is_in_flight())], '{marker}')
"""
        proc = run_vim_script(
            script,
            {"HERDR_PANE_ID": "w1:p1", "HERDR_BIN_PATH": str(mock_herdr)},
            rtp_root=unbuilt_rtp,
        )
        assert proc.returncode == 0, proc.stderr
        assert marker.read_text(encoding="utf-8").strip() == "0", "newline-only CLI output must clear in_flight"
        print("[PASS] vim-socket: newline-only CLI output avoids E684 and clears in_flight")


def test_10_vim_socket_at_edge_wrap() -> None:
    with tempfile.TemporaryDirectory() as td:
        sock = Path(td) / "wrap.sock"
        target_file = Path(td) / "wrap.txt"
        target_file.write_text("before\n", encoding="utf-8")

        def h(req):
            if req["method"] == "pane.focus_direction":
                return {
                    "id": req["id"],
                    "result": {
                        "type": "pane_focus_direction",
                        "focus": {
                            "changed": False,
                            "reason": "no_neighbor",
                            "source_pane_id": "w1:p1",
                            "layout": {
                                "zoomed": False,
                                "focused_pane_id": "w1:p1",
                                "panes": [
                                    {"pane_id": "w1:p1", "focused": True, "rect": {"x": 0, "y": 0, "width": 40, "height": 20}},
                                    {"pane_id": "w1:p2", "focused": False, "rect": {"x": 40, "y": 0, "width": 40, "height": 20}},
                                    {"pane_id": "w1:p3", "focused": False, "rect": {"x": 80, "y": 0, "width": 40, "height": 20}},
                                ],
                            },
                        },
                    },
                }
            if req["method"] == "pane.focus":
                return {"id": req["id"], "result": {"type": "ok"}}
            return {"id": req["id"], "result": {"type": "ok"}}

        srv = MockHerdrServer(sock, h)
        srv.start()
        try:
            script = f"""
let g:herdr_navigator_at_edge = 'wrap'
let g:herdr_navigator_save_on_switch = 'update'
edit {target_file}
call setline(1, 'wrapped-vim')
call herdr_navigator#navigate('left', 1)
let i = 0
while herdr_navigator#is_in_flight() && i < 100
  sleep 10m
  let i += 1
endwhile
"""
            proc = run_vim_script(script, {"HERDR_PANE_ID": "w1:p1", "HERDR_SOCKET_PATH": str(sock)})
            assert proc.returncode == 0, proc.stderr
            assert [r["method"] for r in srv.requests] == ["pane.focus_direction", "pane.focus"], srv.requests
            assert srv.requests[1]["params"] == {"pane_id": "w1:p3"}
            assert target_file.read_text(encoding="utf-8").strip() == "wrapped-vim"
            print("[PASS] vim-socket: Tier 1 at_edge='wrap' calls pane.focus and triggers save_on_switch")
        finally:
            srv.stop()


def test_11_vim_socket_resize_and_swap() -> None:
    with tempfile.TemporaryDirectory() as td:
        sock = Path(td) / "herdr.sock"

        def h(req):
            if req["method"] == "pane.resize":
                return {"id": req["id"], "result": {"type": "pane_resize", "resize": {"changed": True, "pane_id": "w1:p1"}}}
            if req["method"] == "pane.swap":
                return {
                    "id": req["id"],
                    "result": {"type": "pane_swap", "swap": {"changed": True, "source_pane_id": "w1:p1", "target_pane_id": "w1:p2"}},
                }
            return {"id": req["id"], "result": {"type": "ok"}}

        srv = MockHerdrServer(sock, h)
        srv.start()
        try:
            script = """
let g:herdr_navigator_herdr_resize_amount = 0.05
call herdr_navigator#resize('right', 3)
let i = 0
while herdr_navigator#is_in_flight() && i < 100
  sleep 10m
  let i += 1
endwhile
call herdr_navigator#swap('left')
let i = 0
while herdr_navigator#is_in_flight() && i < 100
  sleep 10m
  let i += 1
endwhile
"""
            proc = run_vim_script(script, {"HERDR_PANE_ID": "w1:p1", "HERDR_SOCKET_PATH": str(sock)})
            assert proc.returncode == 0, proc.stderr
            assert [r["method"] for r in srv.requests] == ["pane.resize", "pane.swap"], srv.requests
            assert srv.requests[0]["params"]["direction"] == "right"
            assert abs(srv.requests[0]["params"]["amount"] - 0.05) < 1e-6
            assert srv.requests[1]["params"] == {"direction": "left", "pane_id": "w1:p1"}
            print("[PASS] vim-socket: Tier 1 pane.resize and pane.swap over socket")
        finally:
            srv.stop()


def test_12_vim_herdr_desktop_adapter() -> None:
    with tempfile.TemporaryDirectory() as td:
        mock_dir = Path(td) / "bin"
        mock_dir.mkdir()
        log_file = Path(td) / "desktop.log"
        target_file = Path(td) / "desk_vim.txt"
        target_file.write_text("orig\n", encoding="utf-8")

        mock_app = mock_dir / "herdr-app"
        mock_app.write_text(
            f"#!/bin/sh\n"
            f"printf '%s\\n' \"$*\" >> '{log_file}'\n"
            f"if [ \"${{MOCK_DESKTOP_FAIL:-0}}\" = \"1\" ]; then\n"
            f"  exit 1\n"
            f"fi\n"
            f"if [ \"${{MOCK_DESKTOP_NOCHANGE:-0}}\" = \"1\" ]; then\n"
            f"  printf '  \\r\\n{{\\n  \"changed\": false\\n}}\\r\\n'\n"
            f"  exit 0\n"
            f"fi\n"
            f"if [ \"${{MOCK_DESKTOP_ERR_JSON:-0}}\" = \"1\" ]; then\n"
            f"  printf '{{\"ok\":false,\"error\":\"window busy\"}}\\n'\n"
            f"  exit 0\n"
            f"fi\n",
            encoding="utf-8",
        )
        mock_app.chmod(0o755)

        script = f"""
let g:herdr_navigator_save_on_switch = 'update'
let g:herdr_navigator_herdr_desktop_resize_px = 64.9
let s:dk_snip = herdr_navigator#config_snippet()
call writefile([string(stridx(s:dk_snip, 'Herdr Desktop ($HC_TERMINAL_ID) detected') >= 0)], '{td}/snip.txt')
edit {target_file}
call setline(1, 'vim-desktop-saved')
call herdr_navigator#navigate('right', 1)
let i = 0
while herdr_navigator#is_in_flight() && i < 150
  sleep 10m
  let i += 1
endwhile
call herdr_navigator#resize('down', 3)
let i = 0
while herdr_navigator#is_in_flight() && i < 150
  sleep 10m
  let i += 1
endwhile
call herdr_navigator#swap('left')
let i = 0
while herdr_navigator#is_in_flight() && i < 150
  sleep 10m
  let i += 1
endwhile
" Boundary/invalid desktop px (0.9999999, 2000.00001, NaN) must omit --px
let g:herdr_navigator_herdr_desktop_resize_px = 0.9999999
call herdr_navigator#resize('up', 3)
let i = 0
while herdr_navigator#is_in_flight() && i < 150
  sleep 10m
  let i += 1
endwhile
" Pretty-printed multi-line + CRLF changed=false must not save buffer
let $MOCK_DESKTOP_NOCHANGE = '1'
call setline(1, 'unsaved-nochange')
call herdr_navigator#navigate('left', 1)
let i = 0
while herdr_navigator#is_in_flight() && i < 150
  sleep 10m
  let i += 1
endwhile
let $MOCK_DESKTOP_NOCHANGE = ''
" Exit-0 JSON error must record error and not save buffer
let $MOCK_DESKTOP_ERR_JSON = '1'
call herdr_navigator#navigate('left', 1)
let i = 0
while herdr_navigator#is_in_flight() && i < 150
  sleep 10m
  let i += 1
endwhile
call writefile([herdr_navigator#get_last_error()], '{td}/json_err.txt')
let $MOCK_DESKTOP_ERR_JSON = ''
" Non-zero exit must record error and clear in_flight
let $MOCK_DESKTOP_FAIL = '1'
call herdr_navigator#navigate('left', 1)
let i = 0
while herdr_navigator#is_in_flight() && i < 150
  sleep 10m
  let i += 1
endwhile
call writefile([string(herdr_navigator#is_in_flight()), herdr_navigator#get_last_error()], '{td}/err.txt')
"""
        proc = run_vim_script(
            script,
            {
                "HC_TERMINAL_ID": "t99",
                "HERDR_APP_BIN_PATH": str(mock_dir / "deleted-herdr-app"),
                "PATH": f"{mock_dir}:{os.environ.get('PATH', '')}",
            },
        )
        assert proc.returncode == 0, proc.stderr
        assert (Path(td) / "snip.txt").read_text(encoding="utf-8").strip() == "1", "config_snippet must note Herdr Desktop"
        assert target_file.read_text(encoding="utf-8").strip() == "vim-desktop-saved"
        calls = log_file.read_text(encoding="utf-8").strip().splitlines()
        assert calls == [
            "do pane.go --direction right",
            "do pane.resize --direction down --px 64",
            "do pane.swap --direction left",
            "do pane.resize --direction up",
            "do pane.go --direction left",
            "do pane.go --direction left",
            "do pane.go --direction left",
        ], calls
        assert "window busy" in (Path(td) / "json_err.txt").read_text(encoding="utf-8")
        err_lines = (Path(td) / "err.txt").read_text(encoding="utf-8").strip().splitlines()
        assert err_lines[0] == "0", f"in_flight leaked: {err_lines}"
        assert "pane.go" in err_lines[1], f"expected error recorded: {err_lines}"
        print("[PASS] vim-socket: Herdr Desktop (HC_TERMINAL_ID / herdr-app) navigate, resize, swap, errors")


def main() -> None:
    if not shutil.which("vim"):
        print("[SKIP] vim not installed")
        return
    # Verify vim has +channel
    chk = subprocess.run(
        ["vim", "-Nu", "NONE", "--not-a-term", "-es", "-c", "if !has('channel') | cquit 1 | endif", "-c", "qa!"],
        capture_output=True,
    )
    if chk.returncode != 0:
        print("[SKIP] vim built without +channel")
        return

    test_01_vim_socket_preserve_and_save()
    test_02_vim_socket_zoom_disable_and_unzoom()
    test_03_vim_tier2_fallback_when_socket_unavailable()
    test_04_vim_socket_hang_timeout_recovers_in_flight()
    test_05_vim_tier3_cli_zoom_disable_and_unzoom()
    test_06_vim_socket_immediate_close_recovers_cleanly()
    test_07_vim_wall_saves_hidden_and_other_tab_buffers()
    test_08_vim_null_result_and_bufhidden_wipe_safety()
    test_09_vim_newline_only_cli_output_no_e684()
    test_10_vim_socket_at_edge_wrap()
    test_11_vim_socket_resize_and_swap()
    test_12_vim_herdr_desktop_adapter()
    print("[OK] All 12 Classic Vim socket integration tests passed.")


if __name__ == "__main__":
    main()
