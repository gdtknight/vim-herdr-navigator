---
id: multiplexer-nav-comparison
type: synthesis
aliases:
  - "멀티플렉서 창 이동 아키텍처 비교"
  - "Multiplexer Navigation Comparison"
tags:
  - synthesis
  - comparison
  - tmux
  - zellij
  - wezterm
  - kitty
  - herdr
created: 2026-12-10
updated: 2026-12-10
sources:
  - "[[src-vim-tmux-navigator]]"
  - "[[src-multiplexer-nav-patterns]]"
  - "[[src-herdr-api-schema-v22]]"
  - "[[src-herdr-default-config]]"
status: active
---

# 멀티플렉서별 Neovim 통합 창 이동 아키텍처 비교

주요 터미널 멀티플렉서·에뮬레이터가 Neovim과 `Ctrl+h/j/k/l` 창 이동을 통합하는 방식의 구조적 대비.

---

## 종합 비교표

| 항목 | tmux (`vim-tmux-navigator`) | Zellij (`zellij-nav.nvim`) | WezTerm (`smart-splits`) | Kitty (`smart-splits`) | **Herdr (`vim-herdr-navigator` 대상)** |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **세션 감지 env** | `$TMUX` | `$ZELLIJ_SESSION_NAME` | `$WEZTERM_PANE` | `KITTY_LISTEN_ON` | `HERDR_ENV=1`, `HERDR_PANE_ID`, `HERDR_SOCKET_PATH` |
| **외부 키 가로채기** | `bind-key -n` + 내장 `if-shell` | `locked` 모드(전 키 passthrough) + `zellij-autolock` WASM | `wezterm.lua` 내장 Lua 이벤트 핸들러 | `kitty.conf` Kitten 스크립트 | `config.toml` `[[keys.command]]` (`shell` 또는 `plugin_action`) |
| **Neovim 활성 판별** | `ps -o state=,comm= -t pane_tty \| grep` | WASM 플러그인이 활성 프로세스 이벤트 구독 | WezTerm Lua API (`pane:get_foreground_process_name()`) | Kitty window metadata / `IS_NVIM` user var | **`pane.process_info` API** / PID 마커 파일 / `pane.report_metadata` |
| **외부 → Neovim 키 전달** | `tmux send-keys C-h` | Locked 모드에서 PTY 직접 통과 | `act.SendKey(...)` | Kitten이 키 이벤트 통과 | **`pane.send_keys`** (`keys: ["ctrl+h"]`) |
| **Neovim → 외부 포커스 이동** | `tmux select-pane -L/-D/-U/-R` | `zellij action move-focus-or-tab` | `wezterm cli activate-pane-direction` | Unix socket remote control (`kitten @ focus-window`) | **`pane.focus_direction`** (NDJSON Unix socket 또는 `herdr pane focus`) |
| **경계·줌 API 지원** | `#{pane_at_left}`, `#{window_zoomed_flag}` | 제한적 (액션 결과 의존) | Lua layout API | Remote control ls JSON | **`pane.edges`**, **`pane.neighbor`**, **`PaneLayoutSnapshot.zoomed`**, **`pane.zoom`** |
| **원격 SSH 지원** | 원격 tmux 세션 별도 | 원격 Zellij 별도 | SSH mux 도메인 | Kitty socket SSH 포워딩 | `herdr --remote` / `--machine` 서버 측 컨텍스트 |

---

## Herdr의 고유 강점과 제약

### 강점
- **풍부한 1급 Pane API (Protocol 22)**: `pane.process_info`, `pane.edges`, `pane.neighbor`, `pane.focus_direction`, `pane.send_keys`, `pane.zoom`, `pane.resize`, `pane.swap`이 모두 JSON 스키마로 공식 표준화.
- **단순한 로컬 Socket 프로토콜**: NDJSON over Unix Socket (`HERDR_SOCKET_PATH`)으로 Neovim `vim.uv.new_pipe`에서 외부 의존성 없이 직접 통신 가능.

### 제약 (설계로 해결할 지점)
- tmux의 `if-shell`이나 WezTerm의 인프로세스 Lua 핸들러와 달리, Herdr `[keys]`의 기본 `focus_pane_*`에는 조건부 분기 구문 부재.
- `[[keys.command]]`의 `shell` 또는 `plugin_action`을 거치는 외부 라우터의 **키 입력 지연시간(latency)** 최소화가 핵심 품질 변수.

---

## 연관 문서
- [[herdr]]
- [[vim-tmux-navigator]]
- [[smart-splits-nvim]]
- [[bidirectional-navigation-handshake]]
- [[vim-herdr-navigator-design-options]]
