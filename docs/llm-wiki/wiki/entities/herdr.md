---
id: herdr
type: entity
aliases:
  - "Herdr"
  - "herdr-tui"
  - "herdrdev/herdr"
tags:
  - entity
  - herdr
  - multiplexer
  - rust
created: 2026-12-10
updated: 2026-12-10
sources:
  - "[[src-herdr-default-config]]"
  - "[[src-herdr-cli-skill]]"
  - "[[src-herdr-api-schema-v22]]"
  - "[[src-herdr-cli-subcommands]]"
  - "[[src-experiment-herdr-095-probe]]"
status: active
---

# Herdr (`herdr-tui`)

AI 코딩 에이전트 운용에 특화된 Rust 기반 에이전트 네이티브 터미널 멀티플렉서 및 백그라운드 세션 서버. (로컬 검증 기준: `herdr 0.9.5`, Socket API Protocol 22)

---

## 핵심 아키텍처

- **계층 토폴로지**: Session → Workspace (`w1`) → Tab (`w1:t1`) → Pane (`w1:p1`).
- **서버/클라이언트 분리**: 영속 백그라운드 서버가 터미널 PTY 및 에이전트 상태를 관리하며, TUI 클라이언트(`herdr`)와 CLI/외부 도구가 로컬 소켓으로 연결.
- **설정 파일**: `~/.config/herdr/config.toml` (`HERDR_CONFIG_PATH`로 재정의, `herdr server reload-config`로 무중단 반영, `herdr config check`로 검증).

---

## 환경변수 계약 (Managed Pane 주입)

| 변수 | 역할 |
| :--- | :--- |
| `HERDR_ENV` | `"1"` 설정 시 Herdr 관리 pane 내부 실행 판별 |
| `HERDR_SOCKET_PATH` | 로컬 NDJSON Socket API 경로 (macOS/Linux Unix socket, Windows Named Pipe) |
| `HERDR_PANE_ID` | 현재 호출자 pane 불투명 ID (예: `w1:p1`) |
| `HERDR_TAB_ID` | 현재 탭 ID (예: `w1:t1`) |
| `HERDR_WORKSPACE_ID` | 현재 워크스페이스 ID (예: `w1`) |
| `HERDR_BIN_PATH` | 현재 Herdr 실행 바이너리 경로 |
| `HERDR_CONFIG_PATH` | 적용 중인 `config.toml` 경로 |

### `[[keys.command]] type = "shell"` 전용 주입 환경변수 (실측 확인)
- 일반 관리 pane의 `HERDR_PANE_ID` 대신 아래 활성 컨텍스트 변수 주입 ([[src-experiment-herdr-095-probe]]):
  - `HERDR_ACTIVE_PANE_ID`, `HERDR_ACTIVE_TAB_ID`, `HERDR_ACTIVE_WORKSPACE_ID`, `HERDR_ACTIVE_PANE_CWD`
  - `HERDR_SOCKET_PATH`, `HERDR_BIN_PATH`, `HERDR_CONFIG_PATH`

---

## 창 이동·확장 표면

### 1. 키바인딩 (`[keys]` & `[[keys.command]]`)
- 기본 이동: `focus_pane_{left,down,up,right} = "prefix+h/j/k/l"` (기본 prefix `ctrl+b`).
- 직접 바인딩: `"ctrl+h"` 등 prefix 없는 direct terminal-mode 단축키 지원.
- 커스텀 명령: `[[keys.command]]`로 `type = "shell" | "pane" | "popup" | "plugin_action"` 매핑 가능.
- **주의**: 기본 `focus_pane_*` 액션은 조건부 포워딩(`if-shell`류) 미지원.

### 2. Socket API (Protocol 22) & CLI
- **연결 모델 (실측 확정)**: 요청 1건당 1연결 (request-per-connection; 1회 응답 후 서버가 소켓 종료, 재사용 시 `BrokenPipeError`).
- **응답 포맷**: `result`는 tagged enum 래퍼 (`{"type": "pane_process_info", "process_info": {...}}` 등).
- `pane.focus_direction` / `herdr pane focus --direction left|right|up|down [--pane ID|--current]` (줌 상태에서 호출 시 `zoomed: true` 유지하며 포커스 이동)
- `pane.process_info` / `herdr pane process-info [--pane ID|--current]`
- `pane.edges` / `herdr pane edges [--pane ID|--current]`
- `pane.neighbor` / `herdr pane neighbor --direction ...`
- `pane.send_keys` / `herdr pane send-keys <pane_id> <key...>`
- `pane.zoom`, `pane.resize`, `pane.swap`, `pane.layout`, `pane.report_metadata`

### 3. 플러그인 시스템 (`herdr-plugin.toml`)
- 실행 가능한 워크플로 패키지(Bash, Rust, Lua, Python, Node.js 등)를 `plugin_action`으로 바인딩 가능.

---

## 연관 문서
- [[src-herdr-default-config]]
- [[src-herdr-cli-skill]]
- [[src-herdr-api-schema-v22]]
- [[src-herdr-cli-subcommands]]
- [[src-experiment-herdr-095-probe]]
- [[herdr-ipc-and-routing]]
- [[nvim-detection-strategies]]
- [[edge-and-zoom-semantics]]
- [[herdr-community-nav-plugins]]
- [[vim-herdr-navigator-design-options]]
