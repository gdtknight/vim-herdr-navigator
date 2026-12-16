---
id: overview
type: overview
aliases:
  - "vim-herdr-navigator Wiki"
tags:
  - overview
  - herdr
  - neovim
  - design
created: 2026-12-10
updated: 2026-12-10
sources:
  - "[[src-herdr-default-config]]"
  - "[[src-herdr-cli-skill]]"
  - "[[src-herdr-api-schema-v22]]"
  - "[[src-herdr-cli-subcommands]]"
  - "[[src-vim-tmux-navigator]]"
  - "[[src-multiplexer-nav-patterns]]"
  - "[[src-experiment-herdr-095-probe]]"
  - "[[src-paulbkim-vim-herdr-navigation]]"
status: active
---

# vim-herdr-navigator Wiki

**도메인**: Neovim & Herdr TUI Seamless Pane Navigation Design  
**목표**: `christoomey/vim-tmux-navigator`와 동일한 `Ctrl+h/j/k/l` 통합 창 이동 경험을 [[herdr|Herdr TUI]] + [[neovim|Neovim(Lua)]] 조합으로 구현하기 위한 설계 지식 베이스

---

## 핵심 지도

- 전체 카탈로그: [[index|Wiki Index]]
- 작업 이력: [[log|Wiki Log]]
- **확정 ADR 및 상세 설계서 (구현 SSOT)**: [[vim-herdr-navigator-architecture-adr]]
- 초기 설계 대안 검토 기록: [[vim-herdr-navigator-design-options]]
- 멀티플렉서 비교표: [[multiplexer-nav-comparison]]

---

## 현재 종합 (Evolving Synthesis)

![[vim-herdr-architecture-options.excalidraw]]

### 1. 확인된 핵심 사실 (Herdr 0.9.5 · Protocol 22)
- **풍부한 1급 Pane API 존재**: `pane.focus_direction`, `pane.process_info`, `pane.edges`, `pane.neighbor`, `pane.send_keys`, `pane.zoom`, `pane.resize`, `pane.swap`이 NDJSON Socket API(Protocol 22) 및 `herdr pane` CLI로 공식 지원 ([[src-herdr-api-schema-v22]]).
- **관리 pane 환경변수 주입**: `HERDR_ENV=1`, `HERDR_SOCKET_PATH`, `HERDR_PANE_ID`, `HERDR_TAB_ID`, `HERDR_WORKSPACE_ID`, `HERDR_BIN_PATH` 자동 주입 ([[src-herdr-cli-skill]]).
- **외부 키 인터셉트 제약**: Herdr `[keys]`의 기본 `focus_pane_*`에는 tmux의 `if-shell` 같은 내장 조건식이 없음 → `[[keys.command]]` (`type = "shell"` 또는 `"plugin_action"`) 기반 라우터 필수 ([[src-herdr-default-config]], [[herdr-ipc-and-routing]]).

### 2. 핵심 설계 축
- **양방향 핸드셰이크** ([[bidirectional-navigation-handshake]]): Herdr 외부 인터셉트 → Neovim 활성 판별([[nvim-detection-strategies]]) → 키 포워딩(`pane.send_keys`) 또는 외부 이동(`pane.focus_direction`) / Neovim 에지 도달 시 외부 IPC 호출.
- **Neovim Lua 플러그인 계층** ([[neovim-lua-plugin-architecture]]): Core 이동 로직과 Transport 어댑터(`vim.uv.new_pipe` 직접 소켓 + `herdr` CLI 폴백) 분리.
- **UX 엣지 케이스 계약** ([[edge-and-zoom-semantics]]): `zoomed` 처리(`disable_when_zoomed` / `auto_unzoom`), `save_on_switch`, Floating Window 보호, Terminal 모드, `at_edge` 정책.

### 3. 확정 설계 (ADR-001~006) 및 다음 단계
- 로컬 `herdr 0.9.5` 격리 실측([[src-experiment-herdr-095-probe]]) 및 `paulbkim-dev/vim-herdr-navigation` 원문·C99 벤치마크([[src-paulbkim-vim-herdr-navigation]]) 반영 완료.
- **최종 확정 구조**([[vim-herdr-navigator-architecture-adr]]):
  - 외부 라우터: 단일 C99 소켓 헬퍼(`native/herdr_nav.c`, `cc -O2` 0.3초 빌드, **~5.8ms**) + `jq` 무의존 POSIX `sh` 폴백(`~18ms`), `herdr-plugin.toml`(`plugin_action`) + `type = "shell"` 동시 지원.
  - 에디터 플러그인: **Neovim 0.10+(`lua/`, `vim.uv` 0.5ms) + Classic Vim 8+/9+(`autoload/`, `ch_open('unix:...')` 0.5ms) 3단 최소응답 하이브리드**, `$TMUX` 공존(`mux_priority`), stale `HERDR_BIN_PATH` 방어.
  - MVP 제외(v0.2+): Herdr Desktop(`HC_TERMINAL_ID`), Resize/Swap/Wrap/`<C-\>`.
- **Phase 1 MVP 구현 및 검증 완료 (2026-12-11)**:
  - C99/POSIX `sh` 라우터, Neovim 0.10+ Lua 플러그인, Classic Vim 8+/9+ 3단 백엔드, `$TMUX` 공존, `README.md` / `:help` 문서화 완료.
  - 자동화 테스트 52/52(Ubuntu+macOS CI) + 실제 격리 `herdr 0.9.5`·`nvim`·`herdr plugin link` E2E 8/8 전체 통과.
- **Phase 2 기능 확장 구현 완료 (2026-12-16)**:
  - P1-1 (#21): 커스텀 `keymaps` + `:HerdrNavigatorConfig` 자동 동기화 + `at_edge = "wrap"` 전 계층 구현.
  - P1-2 (#23): `pane.resize` & `pane.swap` (내부 split 우선 + Herdr 3단 백엔드 + `$TMUX` 폴백 + `herdr-plugin.toml` 12종 액션).
  - P1-3 (#25): Herdr Desktop (`$HC_TERMINAL_ID` / `herdr-app 0.1.21` 비동기 `pane.go`·`pane.resize --px`·`pane.swap` 어댑터 + `:checkhealth`).
