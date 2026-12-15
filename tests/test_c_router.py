#!/usr/bin/env python3
"""Integration tests for native/herdr_nav.c using a local Mock Unix Socket server."""

from __future__ import annotations

import json
import os
import socket
import subprocess
import tempfile
import threading
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BIN = ROOT / "bin" / "herdr-nav"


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
                    if isinstance(resp, bytes):
                        payload = resp
                    elif isinstance(resp, str):
                        payload = resp.encode("utf-8")
                    else:
                        payload = (json.dumps(resp) + "\n").encode("utf-8")
                    try:
                        conn.sendall(payload)
                    except OSError:
                        pass
            finally:
                # Request-per-connection model matching real Herdr 0.9.5 server
                conn.close()

    def stop(self) -> None:
        self._stop.set()
        self._srv.close()
        self._thread.join(timeout=2)


def run_router(args: list[str], extra_env: dict[str, str]) -> subprocess.CompletedProcess:
    env = os.environ.copy()
    for k in (
        "HERDR_ENV",
        "HERDR_PANE_ID",
        "HERDR_ACTIVE_PANE_ID",
        "HERDR_SOCKET_PATH",
        "HERDR_BIN_PATH",
        "HERDR_PLUGIN_ROOT",
        "HERDR_NAV_PASSTHROUGH_RE",
        "HERDR_NAV_ZOOM_BEHAVIOR",
        "HERDR_NAV_AT_EDGE",
    ):
        env.pop(k, None)
    env.update(extra_env)
    return subprocess.run(
        [str(BIN), *args],
        env=env,
        capture_output=True,
        text=True,
        timeout=5,
    )


def run_with_server(handler, args: list[str], extra_env: dict[str, str] | None = None):
    with tempfile.TemporaryDirectory() as td:
        sock = Path(td) / "herdr.sock"
        srv = MockHerdrServer(sock, handler)
        srv.start()
        try:
            env = {"HERDR_SOCKET_PATH": str(sock), **(extra_env or {})}
            proc = run_router(args, env)
            return proc, srv.requests
        finally:
            srv.stop()


def resp_process_info(pane_id: str, procs: list[dict]) -> dict:
    return {
        "id": "1",
        "result": {
            "type": "pane_process_info",
            "process_info": {
                "pane_id": pane_id,
                "foreground_processes": procs,
            },
        },
    }


def resp_layout(zoomed: bool) -> dict:
    return {
        "id": "3",
        "result": {
            "type": "pane_layout",
            "layout": {
                "zoomed": zoomed,
                "focused_pane_id": "w1:p1",
            },
        },
    }


def resp_focus(changed: bool = True, reason: str | None = None) -> dict:
    body = {"changed": changed, "source_pane_id": "w1:p1", "focused_pane_id": "w1:p2"}
    if reason is not None:
        body["reason"] = reason
    return {"id": "5", "result": {"type": "pane_focus_direction", "focus": body}}


def test_01_nvim_forwards_send_keys() -> None:
    def h(req):
        if req["method"] == "pane.process_info":
            return resp_process_info("w1:p1", [{"pid": 10, "name": "nvim", "argv0": "nvim"}])
        if req["method"] == "pane.send_keys":
            return {"id": req["id"], "result": {"type": "ok"}}
        raise AssertionError(f"Unexpected method: {req}")

    proc, reqs = run_with_server(h, ["left"], {"HERDR_PANE_ID": "w1:p1"})
    assert proc.returncode == 0, proc.stderr
    assert [r["method"] for r in reqs] == ["pane.process_info", "pane.send_keys"]
    assert reqs[1]["params"] == {"pane_id": "w1:p1", "keys": ["ctrl+h"]}
    print("[PASS] C99: nvim forwards pane.send_keys ctrl+h")


def test_02_shell_focuses_neighbor() -> None:
    def h(req):
        if req["method"] == "pane.process_info":
            return resp_process_info("w1:p1", [{"pid": 11, "name": "zsh", "argv0": "-zsh"}])
        if req["method"] == "pane.focus_direction":
            return resp_focus(True)
        raise AssertionError(f"Unexpected method: {req}")

    proc, reqs = run_with_server(h, ["right"], {"HERDR_ACTIVE_PANE_ID": "w1:p1"})
    assert proc.returncode == 0, proc.stderr
    assert [r["method"] for r in reqs] == ["pane.process_info", "pane.focus_direction"]
    assert reqs[1]["params"] == {"direction": "right", "pane_id": "w1:p1"}
    print("[PASS] C99: shell triggers pane.focus_direction via HERDR_ACTIVE_PANE_ID")


def test_03_no_false_positive_on_cmdline_or_cwd() -> None:
    def h(req):
        if req["method"] == "pane.process_info":
            return resp_process_info(
                "w1:p1",
                [
                    {
                        "pid": 12,
                        "name": "grep",
                        "argv0": "/usr/bin/grep",
                        "cmdline": 'grep "\\"name\\":\\"nvim\\"" /tmp/vim-herdr-navigator',
                        "cwd": "/Users/test/nvim/vim-herdr-navigator",
                    }
                ],
            )
        if req["method"] == "pane.focus_direction":
            return resp_focus(True)
        raise AssertionError(f"Unexpected method: {req}")

    proc, reqs = run_with_server(h, ["down"], {"HERDR_PANE_ID": "w1:p1"})
    assert proc.returncode == 0, proc.stderr
    assert [r["method"] for r in reqs] == ["pane.process_info", "pane.focus_direction"]
    print("[PASS] C99: cmdline/cwd containing nvim does not false-positive")


def test_04_argv0_basename_and_any_matching() -> None:
    def h(req):
        if req["method"] == "pane.process_info":
            return resp_process_info(
                "w1:p2",
                [
                    {"pid": 20, "name": "sh", "argv0": "-sh"},
                    {"pid": 21, "name": "wrapper", "argv0": "/opt/homebrew/bin/-NVIM"},
                ],
            )
        if req["method"] == "pane.send_keys":
            return {"id": req["id"], "result": {"type": "ok"}}
        raise AssertionError(f"Unexpected method: {req}")

    proc, reqs = run_with_server(h, ["up"], {"HERDR_PANE_ID": "w1:p2"})
    assert proc.returncode == 0, proc.stderr
    assert [r["method"] for r in reqs] == ["pane.process_info", "pane.send_keys"]
    assert reqs[1]["params"]["keys"] == ["ctrl+k"]
    print("[PASS] C99: argv0 basename normalization and array any-matching")


def test_05_passthrough_re_and_custom_key() -> None:
    def h(req):
        if req["method"] == "pane.process_info":
            return resp_process_info("w1:p1", [{"pid": 30, "name": "lazygit", "argv0": "lazygit"}])
        if req["method"] == "pane.send_keys":
            return {"id": req["id"], "result": {"type": "ok"}}
        raise AssertionError(f"Unexpected method: {req}")

    proc, reqs = run_with_server(
        h,
        ["--key", "alt+l", "right"],
        {"HERDR_PANE_ID": "w1:p1", "HERDR_NAV_PASSTHROUGH_RE": "^(LazyGit|k9s)$"},
    )
    assert proc.returncode == 0, proc.stderr
    assert reqs[1]["params"] == {"pane_id": "w1:p1", "keys": ["alt+l"]}
    print("[PASS] C99: HERDR_NAV_PASSTHROUGH_RE + --key custom key forwarding")


def test_06_invalid_passthrough_re_isolated() -> None:
    def h(req):
        if req["method"] == "pane.process_info":
            return resp_process_info("w1:p1", [{"pid": 31, "name": "nvim", "argv0": "nvim"}])
        if req["method"] == "pane.send_keys":
            return {"id": req["id"], "result": {"type": "ok"}}
        raise AssertionError(f"Unexpected method: {req}")

    proc, reqs = run_with_server(
        h,
        ["left"],
        {"HERDR_PANE_ID": "w1:p1", "HERDR_NAV_PASSTHROUGH_RE": "[invalid"},
    )
    assert proc.returncode == 0, proc.stderr
    assert "ignoring invalid HERDR_NAV_PASSTHROUGH_RE" in proc.stderr
    assert reqs[1]["method"] == "pane.send_keys"
    print("[PASS] C99: invalid HERDR_NAV_PASSTHROUGH_RE isolated without crash")


def test_07_null_pane_id_recovered_from_response() -> None:
    def h(req):
        if req["method"] == "pane.process_info":
            assert req["params"]["pane_id"] is None
            return resp_process_info("w9:p42", [{"pid": 40, "name": "vim", "argv0": "vim"}])
        if req["method"] == "pane.send_keys":
            return {"id": req["id"], "result": {"type": "ok"}}
        raise AssertionError(f"Unexpected method: {req}")

    proc, reqs = run_with_server(h, ["down"], {})
    assert proc.returncode == 0, proc.stderr
    assert reqs[1]["params"]["pane_id"] == "w9:p42"
    print("[PASS] C99: null pane_id recovered from process_info response for send_keys")


def test_08_zoom_disable_blocks_focus_and_outputs_json() -> None:
    def h(req):
        if req["method"] == "pane.layout":
            return resp_layout(True)
        raise AssertionError(f"Unexpected method: {req}")

    proc, reqs = run_with_server(
        h,
        ["--focus-only", "--zoom", "disable", "left"],
        {"HERDR_PANE_ID": "w1:p1"},
    )
    assert proc.returncode == 0, proc.stderr
    assert [r["method"] for r in reqs] == ["pane.layout"]
    out = json.loads(proc.stdout.strip())
    assert out["result"]["focus"]["changed"] is False
    assert out["result"]["focus"]["reason"] == "zoomed"
    print("[PASS] C99: zoom disable blocks focus and prints changed=false JSON")


def test_09_zoom_unzoom_calls_zoom_off_then_focus() -> None:
    def h(req):
        if req["method"] == "pane.process_info":
            return resp_process_info("w1:p1", [{"pid": 50, "name": "zsh", "argv0": "zsh"}])
        if req["method"] == "pane.layout":
            return resp_layout(True)
        if req["method"] == "pane.zoom":
            assert req["params"]["mode"] == "off"
            return {"id": req["id"], "result": {"type": "pane_zoom", "zoom": {"changed": True, "zoomed": False}}}
        if req["method"] == "pane.focus_direction":
            return resp_focus(True)
        raise AssertionError(f"Unexpected method: {req}")

    proc, reqs = run_with_server(
        h,
        ["left"],
        {"HERDR_PANE_ID": "w1:p1", "HERDR_NAV_ZOOM_BEHAVIOR": "unzoom"},
    )
    assert proc.returncode == 0, proc.stderr
    assert [r["method"] for r in reqs] == [
        "pane.process_info",
        "pane.layout",
        "pane.zoom",
        "pane.focus_direction",
    ]
    print("[PASS] C99: zoom unzoom calls pane.zoom(off) before pane.focus_direction")


def test_10_focus_only_skips_process_info_and_prints_json() -> None:
    def h(req):
        if req["method"] == "pane.focus_direction":
            return resp_focus(True)
        raise AssertionError(f"Unexpected method: {req}")

    proc, reqs = run_with_server(h, ["--focus-only", "right"], {"HERDR_PANE_ID": "w1:p1"})
    assert proc.returncode == 0, proc.stderr
    assert [r["method"] for r in reqs] == ["pane.focus_direction"]
    out = json.loads(proc.stdout.strip())
    assert out["result"]["focus"]["changed"] is True
    print("[PASS] C99: --focus-only skips process_info and prints focus JSON")


def test_11_socket_failure_falls_back_to_sh_script() -> None:
    with tempfile.TemporaryDirectory() as td:
        mock_bin = Path(td) / "herdr"
        log_file = Path(td) / "mock.log"
        mock_bin.write_text(
            f"""#!/bin/sh
echo "$@" >> "{log_file}"
if [ "$1" = "pane" ] && [ "$2" = "process-info" ]; then
  printf '{{"id":"1","result":{{"type":"pane_process_info","process_info":{{"pane_id":"w1:p1","foreground_processes":[{{"pid":1,"name":"nvim","argv0":"nvim"}}]}}}}}}\\n'
  exit 0
fi
printf '{{"id":"2","result":{{"type":"ok"}}}}\\n'
""",
            encoding="utf-8",
        )
        mock_bin.chmod(0o755)
        proc = run_router(
            ["left"],
            {
                "HERDR_SOCKET_PATH": str(Path(td) / "missing.sock"),
                "HERDR_PANE_ID": "w1:p1",
                "HERDR_BIN_PATH": str(mock_bin),
            },
        )
        assert proc.returncode == 0, proc.stderr
        assert "falling back to herdr-nav.sh" in proc.stderr
        calls = log_file.read_text().strip().splitlines()
        assert calls == ["pane process-info --pane w1:p1", "pane send-keys w1:p1 ctrl+h"], calls
        print("[PASS] C99: socket failure transparently execv-falls back to herdr-nav.sh")


def test_12_oversized_response_falls_back_safely() -> None:
    with tempfile.TemporaryDirectory() as td:
        sock = Path(td) / "big.sock"
        mock_bin = Path(td) / "herdr"
        log_file = Path(td) / "mock.log"
        mock_bin.write_text(
            f"""#!/bin/sh
echo "$@" >> "{log_file}"
if [ "$1" = "pane" ] && [ "$2" = "process-info" ]; then
  printf '{{"id":"1","result":{{"type":"pane_process_info","process_info":{{"pane_id":"w1:p1","foreground_processes":[{{"pid":1,"name":"zsh","argv0":"zsh"}}]}}}}}}\\n'
  exit 0
fi
printf '{{"id":"f","result":{{"type":"pane_focus_direction","focus":{{"changed":true}}}}}}\\n'
""",
            encoding="utf-8",
        )
        mock_bin.chmod(0o755)

        def h(req):
            # Exceed 64KB MAX_RESP_BYTES so C99 truncates -> JSON parse fails -> sh fallback
            return resp_process_info(
                "w1:p1",
                [{"pid": 1, "name": "zsh", "argv0": "zsh", "cmdline": "x" * 70000}],
            )

        srv = MockHerdrServer(sock, h)
        srv.start()
        try:
            proc = run_router(
                ["right"],
                {
                    "HERDR_SOCKET_PATH": str(sock),
                    "HERDR_PANE_ID": "w1:p1",
                    "HERDR_BIN_PATH": str(mock_bin),
                },
            )
            assert proc.returncode == 0, proc.stderr
            assert "falling back to herdr-nav.sh" in proc.stderr
            calls = log_file.read_text().strip().splitlines()
            assert any("pane focus --direction right --pane w1:p1" in c for c in calls), calls
            print("[PASS] C99: >64KB response does not overflow and falls back to herdr-nav.sh")
        finally:
            srv.stop()


def test_13_socket_hang_timeout_falls_back_to_sh() -> None:
    with tempfile.TemporaryDirectory() as td:
        sock = Path(td) / "hang.sock"
        mock_bin = Path(td) / "herdr"
        log_file = Path(td) / "mock.log"
        mock_bin.write_text(
            f"""#!/bin/sh
echo "$@" >> "{log_file}"
printf '{{"id":"f","result":{{"type":"pane_focus_direction","focus":{{"changed":true}}}}}}\\n'
""",
            encoding="utf-8",
        )
        mock_bin.chmod(0o755)

        stop_evt = threading.Event()
        srv_sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        srv_sock.bind(str(sock))
        srv_sock.listen(4)
        srv_sock.settimeout(0.1)
        held: list[socket.socket] = []

        def accept_and_hang() -> None:
            while not stop_evt.is_set():
                try:
                    conn, _ = srv_sock.accept()
                except socket.timeout:
                    continue
                except OSError:
                    break
                held.append(conn)
                try:
                    conn.recv(4096)
                except OSError:
                    pass
                stop_evt.wait(timeout=3.0)

        t = threading.Thread(target=accept_and_hang, daemon=True)
        t.start()
        try:
            proc = run_router(
                ["--focus-only", "up"],
                {
                    "HERDR_SOCKET_PATH": str(sock),
                    "HERDR_PANE_ID": "w1:p1",
                    "HERDR_BIN_PATH": str(mock_bin),
                },
            )
            assert proc.returncode == 0, proc.stderr
            assert "falling back to herdr-nav.sh" in proc.stderr
            calls = log_file.read_text().strip().splitlines()
            assert any("pane focus --direction up --pane w1:p1" in c for c in calls), calls
            print("[PASS] C99: server hang hits 200ms timeout and falls back to herdr-nav.sh")
        finally:
            stop_evt.set()
            for c in held:
                try:
                    c.close()
                except OSError:
                    pass
            srv_sock.close()
            t.join(timeout=2)


def test_14_json_special_chars_escaped_roundtrip() -> None:
    tricky_pane = 'w1:"p\\1\t'
    tricky_key = 'ctrl+"\\h'

    def h(req):
        if req["method"] == "pane.process_info":
            assert req["params"]["pane_id"] == tricky_pane
            return resp_process_info(tricky_pane, [{"pid": 1, "name": "nvim", "argv0": "nvim"}])
        if req["method"] == "pane.send_keys":
            assert req["params"]["pane_id"] == tricky_pane
            assert req["params"]["keys"] == [tricky_key]
            return {"id": req["id"], "result": {"type": "ok"}}
        raise AssertionError(f"Unexpected method: {req}")

    proc, reqs = run_with_server(h, ["--key", tricky_key, "left"], {"HERDR_PANE_ID": tricky_pane})
    assert proc.returncode == 0, proc.stderr
    assert [r["method"] for r in reqs] == ["pane.process_info", "pane.send_keys"]
    print("[PASS] C99: JSON special characters in pane_id/--key escaped safely")


def test_15_unicode_escape_and_overlong_strings() -> None:
    long_cmd = "a" * 2048
    long_argv0_nonvim = "/" + ("dir/" * 200) + "notvim"
    long_argv0_nvim = "/" + ("dir/" * 160) + "nvim"

    def h(req):
        if req["method"] == "pane.process_info":
            # Mix \uXXXX ASCII escapes + >512B overlong argv0/cmdline without overflow
            return (
                '{"id":"1","result":{"type":"pane_process_info","process_info":{'
                '"pane_id":"w1:p1","foreground_processes":['
                f'{{"pid":1,"name":"sh","argv0":"{long_argv0_nonvim}","cmdline":"{long_cmd}"}},'
                '{"pid":2,"name":"\\u006e\\u0076\\u0069\\u006d","argv0":"\\u006e\\u0076\\u0069\\u006d"}'
                "]}}}\n"
            )
        if req["method"] == "pane.send_keys":
            return {"id": req["id"], "result": {"type": "ok"}}
        raise AssertionError(f"Unexpected method: {req}")

    proc, reqs = run_with_server(h, ["left"], {"HERDR_PANE_ID": "w1:p1"})
    assert proc.returncode == 0, proc.stderr
    assert [r["method"] for r in reqs] == ["pane.process_info", "pane.send_keys"], reqs

    def h_long_path(req):
        if req["method"] == "pane.process_info":
            return resp_process_info("w1:p1", [{"pid": 3, "name": "wrapper", "argv0": long_argv0_nvim}])
        if req["method"] == "pane.send_keys":
            return {"id": req["id"], "result": {"type": "ok"}}
        raise AssertionError(f"Unexpected method: {req}")

    proc2, reqs2 = run_with_server(h_long_path, ["right"], {"HERDR_PANE_ID": "w1:p1"})
    assert proc2.returncode == 0, proc2.stderr
    assert [r["method"] for r in reqs2] == ["pane.process_info", "pane.send_keys"], reqs2
    print("[PASS] C99: \\uXXXX escapes and >512B overlong argv0/tokens parsed safely")


def test_16_legacy_layout_error_falls_back_to_preserve() -> None:
    def h(req):
        if req["method"] == "pane.layout":
            return {"id": req["id"], "error": {"code": "unknown_method", "message": "not supported"}}
        if req["method"] == "pane.focus_direction":
            return resp_focus(True)
        raise AssertionError(f"Unexpected method: {req}")

    proc, reqs = run_with_server(
        h,
        ["--focus-only", "--zoom", "disable", "right"],
        {"HERDR_PANE_ID": "w1:p1"},
    )
    assert proc.returncode == 0, proc.stderr
    assert [r["method"] for r in reqs] == ["pane.layout", "pane.focus_direction"], reqs
    out = json.loads(proc.stdout.strip())
    assert out["result"]["focus"]["changed"] is True
    print("[PASS] C99: pane.layout server error safely falls back to preserve mode")


def test_17_null_error_field_treated_as_success() -> None:
    def h(req):
        if req["method"] == "pane.focus_direction":
            return {
                "id": req["id"],
                "error": None,
                "result": {
                    "type": "pane_focus_direction",
                    "focus": {"changed": True, "source_pane_id": "w1:p1", "focused_pane_id": "w1:p2"},
                },
            }
        raise AssertionError(f"Unexpected method: {req}")

    proc, reqs = run_with_server(h, ["--focus-only", "right"], {"HERDR_PANE_ID": "w1:p1"})
    assert proc.returncode == 0, proc.stderr
    assert [r["method"] for r in reqs] == ["pane.focus_direction"]
    out = json.loads(proc.stdout.strip())
    assert out["result"]["focus"]["changed"] is True
    print("[PASS] C99: explicit error:null field is treated as success")


def test_18_at_edge_wrap_focuses_opposite_pane() -> None:
    layout = {
        "zoomed": False,
        "focused_pane_id": "w1:p1",
        "panes": [
            {"pane_id": "w1:p1", "focused": True, "rect": {"x": 0, "y": 0, "width": 40, "height": 20}},
            {"pane_id": "w1:p2", "focused": False, "rect": {"x": 40, "y": 0, "width": 40, "height": 20}},
            {"pane_id": "w1:p3", "focused": False, "rect": {"x": 80, "y": 0, "width": 40, "height": 20}},
            {"pane_id": "w1:p4", "focused": False, "rect": {"x": 0, "y": 20, "width": 120, "height": 20}},
        ],
    }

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
                        "layout": layout,
                    },
                },
            }
        if req["method"] == "pane.focus":
            return {"id": req["id"], "result": {"type": "ok"}}
        raise AssertionError(f"Unexpected method: {req}")

    # wrap picks vertically overlapping rightmost pane (w1:p3), not bottom full-width w1:p4
    proc, reqs = run_with_server(
        h,
        ["--focus-only", "--at-edge", "wrap", "left"],
        {"HERDR_PANE_ID": "w1:p1"},
    )
    assert proc.returncode == 0, proc.stderr
    assert [r["method"] for r in reqs] == ["pane.focus_direction", "pane.focus"], reqs
    assert reqs[1]["params"] == {"pane_id": "w1:p3"}, reqs[1]
    out = json.loads(proc.stdout.strip())
    assert out["result"]["focus"]["changed"] is True
    assert out["result"]["focus"]["focused_pane_id"] == "w1:p3"
    assert out["result"]["focus"]["wrapped"] is True

    # stop (default) does not call pane.focus
    proc_stop, reqs_stop = run_with_server(h, ["--focus-only", "left"], {"HERDR_PANE_ID": "w1:p1"})
    assert proc_stop.returncode == 0, proc_stop.stderr
    assert [r["method"] for r in reqs_stop] == ["pane.focus_direction"], reqs_stop
    print("[PASS] C99: --at-edge wrap focuses opposite overlapping pane via pane.focus")


def test_19_action_resize_and_swap() -> None:
    def h(req):
        if req["method"] == "pane.process_info":
            return resp_process_info("w1:p1", [{"pid": 1, "name": "nvim", "argv0": "nvim"}])
        if req["method"] == "pane.send_keys":
            return {"id": req["id"], "result": {"type": "ok"}}
        if req["method"] == "pane.resize":
            return {
                "id": req["id"],
                "result": {"type": "pane_resize", "resize": {"changed": True, "pane_id": "w1:p1"}},
            }
        if req["method"] == "pane.swap":
            return {
                "id": req["id"],
                "result": {"type": "pane_swap", "swap": {"changed": True, "source_pane_id": "w1:p1", "target_pane_id": "w1:p2"}},
            }
        raise AssertionError(f"Unexpected method: {req}")

    # 1. --focus-only --action resize --amount 0.05 right
    proc, reqs = run_with_server(
        h,
        ["--focus-only", "--action", "resize", "--amount", "0.05", "right"],
        {"HERDR_PANE_ID": "w1:p1"},
    )
    assert proc.returncode == 0, proc.stderr
    assert [r["method"] for r in reqs] == ["pane.resize"], reqs
    assert reqs[0]["params"] == {"direction": "right", "pane_id": "w1:p1", "amount": 0.05}, reqs[0]
    assert json.loads(proc.stdout.strip())["result"]["resize"]["changed"] is True

    # 2. --action resize --key alt+l right forwards key to active nvim
    proc_fwd, reqs_fwd = run_with_server(
        h,
        ["--action", "resize", "--key", "alt+l", "right"],
        {"HERDR_PANE_ID": "w1:p1"},
    )
    assert proc_fwd.returncode == 0, proc_fwd.stderr
    assert [r["method"] for r in reqs_fwd] == ["pane.process_info", "pane.send_keys"], reqs_fwd
    assert reqs_fwd[1]["params"]["keys"] == ["alt+l"], reqs_fwd[1]

    # 3. --action swap without --key executes pane.swap directly without sending default ctrl+h
    proc_sw, reqs_sw = run_with_server(
        h,
        ["--focus-only", "--action", "swap", "left"],
        {"HERDR_PANE_ID": "w1:p1"},
    )
    assert proc_sw.returncode == 0, proc_sw.stderr
    assert [r["method"] for r in reqs_sw] == ["pane.swap"], reqs_sw
    assert reqs_sw[0]["params"] == {"direction": "left", "pane_id": "w1:p1"}, reqs_sw[0]
    assert json.loads(proc_sw.stdout.strip())["result"]["swap"]["changed"] is True

    proc_sw_direct, reqs_sw_direct = run_with_server(
        h,
        ["--action", "swap", "left"],
        {"HERDR_PANE_ID": "w1:p1"},
    )
    assert proc_sw_direct.returncode == 0, proc_sw_direct.stderr
    assert [r["method"] for r in reqs_sw_direct] == ["pane.swap"], reqs_sw_direct

    # 4. Exact ASCII decimal range & locale-immunity checks for --amount
    for bad_amt in ("100.000000000000001", "100.000001", "0.000", "01", "101", "-0.5"):
        proc_bad = run_router(["--action", "resize", "--amount", bad_amt, "left"], {})
        assert proc_bad.returncode == 2, f"expected exit 2 for amount={bad_amt}, got {proc_bad.returncode}"

    proc_loc, reqs_loc = run_with_server(
        h,
        ["--focus-only", "--action", "resize", "--amount", "100.0", "right"],
        {"HERDR_PANE_ID": "w1:p1", "LC_ALL": "de_DE.UTF-8"},
    )
    assert proc_loc.returncode == 0, proc_loc.stderr
    assert reqs_loc[0]["params"]["amount"] == 100.0, reqs_loc[0]
    print("[PASS] C99: --action resize/swap, --key forwarding, and exact --amount grammar")


def main() -> None:
    ver = subprocess.run([str(BIN), "--version"], capture_output=True, text=True, check=True).stdout
    if "(c99)" not in ver:
        print(f"[SKIP] bin/herdr-nav is not C99 binary ({ver.strip()})")
        return

    for fn in (
        test_01_nvim_forwards_send_keys,
        test_02_shell_focuses_neighbor,
        test_03_no_false_positive_on_cmdline_or_cwd,
        test_04_argv0_basename_and_any_matching,
        test_05_passthrough_re_and_custom_key,
        test_06_invalid_passthrough_re_isolated,
        test_07_null_pane_id_recovered_from_response,
        test_08_zoom_disable_blocks_focus_and_outputs_json,
        test_09_zoom_unzoom_calls_zoom_off_then_focus,
        test_10_focus_only_skips_process_info_and_prints_json,
        test_11_socket_failure_falls_back_to_sh_script,
        test_12_oversized_response_falls_back_safely,
        test_13_socket_hang_timeout_falls_back_to_sh,
        test_14_json_special_chars_escaped_roundtrip,
        test_15_unicode_escape_and_overlong_strings,
        test_16_legacy_layout_error_falls_back_to_preserve,
        test_17_null_error_field_treated_as_success,
        test_18_at_edge_wrap_focuses_opposite_pane,
        test_19_action_resize_and_swap,
    ):
        fn()
    print("[OK] All 19 C99 router Mock Socket tests passed.")


if __name__ == "__main__":
    main()
