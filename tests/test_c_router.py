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
                    conn.sendall((json.dumps(resp) + "\n").encode("utf-8"))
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
        "HERDR_PANE_ID",
        "HERDR_ACTIVE_PANE_ID",
        "HERDR_SOCKET_PATH",
        "HERDR_BIN_PATH",
        "HERDR_NAV_PASSTHROUGH_RE",
        "HERDR_NAV_ZOOM_BEHAVIOR",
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
    ):
        fn()
    print("[OK] All 11 C99 router Mock Socket tests passed.")


if __name__ == "__main__":
    main()
