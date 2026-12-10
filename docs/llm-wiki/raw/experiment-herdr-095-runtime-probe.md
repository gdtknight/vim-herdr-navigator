# Experiment Raw Log: Herdr 0.9.5 (Protocol 22) Runtime Verification

- Date: 2026-12-10
- Environment: macOS, `herdr 0.9.5` (Protocol 22), `NVIM v0.12.7`
- Isolation: Temporary `HOME=/tmp/herdr-nav-lab/home`, `HERDR_CONFIG_PATH=/tmp/herdr-nav-lab/home/.config/herdr/config.toml`, `HERDR_SOCKET_PATH=/tmp/herdr-nav-lab/herdr.sock` (main Herdr untouched)

---

## 1. Ping & Capabilities

```json
{"id": "init", "result": {"type": "pong", "version": "0.9.5", "protocol": 22, "capabilities": {"live_handoff": true, "detached_server_daemon": false, "endpoint_protocol_generation": 1, "surface_interest": true, "health_check": true, "ssh_agent_registration": true}}}
```

## 2. Socket Connection Lifecycle & Wire Format

- **Connection Model**: Request-per-connection (1 request → 1 JSON line response → server closes socket; sending a 2nd request on the same socket yields `BrokenPipeError: [Errno 32] Broken pipe`).
- **Response Tagged Enum Wrapper**:
  - `pane.process_info` → `{"id": "...", "result": {"type": "pane_process_info", "process_info": {...}}}`
  - `pane.edges` → `{"id": "...", "result": {"type": "pane_edges", "edges": {...}}}`
  - `pane.zoom` → `{"id": "...", "result": {"type": "pane_zoom", "zoom": {...}}}`
  - `pane.focus_direction` → `{"id": "...", "result": {"type": "pane_focus_direction", "focus": {...}}}`

## 3. Managed Pane Env & `pane.process_info` (Shell vs Neovim)

### Injected `HERDR_*` inside managed pane (`w1:p2`):
```text
HERDR_BIN_PATH=/Users/yoshin/.local/bin/herdr
HERDR_CONFIG_PATH=/tmp/herdr-nav-lab/home/.config/herdr/config.toml
HERDR_ENV=1
HERDR_PANE_ID=w1:p2
HERDR_SOCKET_PATH=/tmp/herdr-nav-lab/herdr.sock
HERDR_TAB_ID=w1:t1
HERDR_WORKSPACE_ID=w1
```

### `pane.process_info` (plain `/bin/sh`):
```json
{
  "type": "pane_process_info",
  "process_info": {
    "pane_id": "w1:p2",
    "shell_pid": 42949,
    "foreground_process_group_id": 42949,
    "foreground_processes": [
      {
        "pid": 42949,
        "name": "bash",
        "argv0": "sh",
        "argv": ["-sh"],
        "cmdline": "-sh",
        "cwd": "/private/tmp/herdr-nav-lab/home"
      }
    ]
  }
}
```

### `pane.process_info` (`nvim --clean` running):
```json
{
  "type": "pane_process_info",
  "process_info": {
    "pane_id": "w1:p2",
    "shell_pid": 42949,
    "foreground_process_group_id": 42957,
    "foreground_processes": [
      {
        "pid": 42957,
        "name": "nvim",
        "argv0": "nvim",
        "argv": ["nvim", "--clean"],
        "cmdline": "nvim --clean",
        "cwd": "/private/tmp/herdr-nav-lab/home"
      }
    ]
  }
}
```

## 4. Zoomed State + `pane.focus_direction` Behavior

- `w1:p2` zoomed (`pane.zoom(mode="on")` → `zoomed: true`).
- Called `pane.focus_direction(pane_id="w1:p2", direction="left")`:
  - `changed: true`
  - `source_pane_id: "w1:p2"`
  - `focused_pane_id: "w1:p1"`
  - `layout.zoomed: true` (**Zoom is preserved while switching focus to neighbor pane**)
- At outer edge (`pane.focus_direction(pane_id="w1:p2", direction="right")`):
  - `changed: false`
  - `reason: "no_neighbor"`
  - `focused_pane_id: "w1:p2"`

## 5. Latency Benchmark (20 iterations, 1 request per connection)

| Path | Median | Min | Max | Mean |
| :--- | :---: | :---: | :---: | :---: |
| Direct Socket (1 call: `pane.process_info`) | 0.51ms | 0.41ms | 1.06ms | 0.56ms |
| Direct Socket (1 call: `pane.focus_direction`) | 0.47ms | 0.43ms | 0.72ms | 0.49ms |
| Direct Socket (2 calls: `process_info` + `focus_direction`) | 0.72ms | 0.53ms | 0.99ms | 0.72ms |
| CLI (1 call: `herdr pane process-info`) | 6.40ms | 5.98ms | 118.26ms | 12.66ms |
| CLI (1 call: `herdr pane focus`) | 6.22ms | 6.00ms | 7.25ms | 6.35ms |
| CLI 2-call router sum (estimated median) | 12.62ms | — | — | — |

## 6. TUI Attach + `[[keys.command]]` (`ctrl+h`, `type = "shell"`) + `pane.send_keys` Loop Test

- Config:
  ```toml
  [[keys.command]]
  key = "ctrl+h"
  type = "shell"
  command = "/tmp/herdr-nav-lab/key_probe.sh"
  ```
- Action: Attached Herdr TUI in PTY, sent `b'\x08'` (`Ctrl+h`), probe script forwarded `herdr pane send-keys w1:p1 ctrl+h`.
- Observed Results:
  - **Probe trigger count**: `1` (No re-trigger / no infinite loop)
  - **Bytes received by target pane PTY**: `b'\x08'`
  - **Injected environment variables inside `[[keys.command]] type = "shell"`**:
    ```text
    HERDR_ACTIVE_PANE_CWD=/private/tmp/herdr-nav-lab/home
    HERDR_ACTIVE_PANE_ID=w1:p1
    HERDR_ACTIVE_TAB_ID=w1:t1
    HERDR_ACTIVE_WORKSPACE_ID=w1
    HERDR_BIN_PATH=/Users/yoshin/.local/bin/herdr
    HERDR_CONFIG_PATH=/tmp/herdr-nav-lab/home/.config/herdr/config.toml
    HERDR_SOCKET_PATH=/tmp/herdr-nav-lab/herdr.sock
    ```
  - Note: `HERDR_PANE_ID` is NOT set in `keys.command` shell; instead `HERDR_ACTIVE_PANE_ID` is injected!
