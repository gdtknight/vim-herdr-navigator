---
id: vim-herdr-navigator-design-options
type: synthesis
aliases:
  - "vim-herdr-navigator 설계 대안 및 ADR 후보"
  - "Design Options & Open Questions"
tags:
  - synthesis
  - design
  - adr
  - architecture
created: 2026-12-10
updated: 2026-12-10
sources:
  - "[[src-herdr-default-config]]"
  - "[[src-herdr-api-schema-v22]]"
  - "[[src-herdr-cli-skill]]"
  - "[[src-vim-tmux-navigator]]"
  - "[[src-multiplexer-nav-patterns]]"
  - "[[src-experiment-herdr-095-probe]]"
status: superseded
---

# `vim-herdr-navigator` 설계 대안 및 의사결정 과제 (ADR 후보)

> **상태 안내**: 본 문서의 대안 검토와 실측 검증을 거쳐 최종 아키텍처가 [[vim-herdr-navigator-architecture-adr]]로 확정됨. 구현 시 확정 ADR 문서 참조.

수집된 LLM Wiki 지식을 바탕으로 실제 설계·구현에 착수하기 전 확정해야 할 5대 아키텍처 결정(ADR 후보)과 사전 실측 검증 항목 정리.

![[vim-herdr-architecture-options.excalidraw]]

---

## 1. 5대 핵심 설계 의사결정 (ADR 후보)

### ADR-001: 외부 키 라우터 형태 (Herdr 측 `Ctrl+h/j/k/l` 인터셉트)
- **안 A — 경량 독립 라우터 스크립트 + `[[keys.command]] type = "shell"`**:
  - `config.toml`에 4줄(`ctrl+h/j/k/l`) 등록만으로 동작.
  - 스크립트 언어 선택지: POSIX `sh` (마커 파일 기반) vs `python3`/단일 컴파일 바이너리(Rust/Go/C, Socket 직결).
- **안 B — Herdr 공식 플러그인 패키지 (`herdr-plugin.toml` + `type = "plugin_action"`)**:
  - Herdr 생태계 표준 배포 형식.
  - 단, `herdr 0.9.5`의 `plugin_action` 실행 지연시간·설치 UX 사전 확인 필요.

### ADR-002: Neovim 활성 판별 전략 ([[nvim-detection-strategies]])
- **안 A — `pane.process_info` Socket API 직접 조회 (강력 권장)**:
  - Stale 상태 없음, Neovim 크래시/Suspend 안전, 원격 세션 호환.
  - 실측 결과([[src-experiment-herdr-095-probe]]): 요청당 1연결 기준 `pane.process_info` + `pane.focus_direction` 2회 호출이 **median 0.72ms (max 0.99ms)**로 마커 파일 없이도 체감 지연 제로.
  - `[[keys.command]]` 실행 시 `HERDR_ACTIVE_PANE_ID`와 `HERDR_SOCKET_PATH`가 직접 주입되므로 추가 `pane.current` 조회 불필요.
- **안 B — `$XDG_CACHE_HOME/herdr/nvim-panes/<pane_id>` PID 마커 파일**:
  - POSIX 셸에서도 1~2ms 내 분기 가능.
  - 단점: Neovim `autocmd` 필수, 비정상 종료 cleanup 및 `:terminal` 내장 셸 예외 처리 필요.
- **안 C — 하이브리드**:
  - `pane.process_info`를 기본 진실 원천으로 쓰되, 원격 SSH 내부 Neovim처럼 `foreground_processes`에 `ssh`만 보이는 특수 환경에서 옵트인 메타데이터/마커 보조.

### ADR-003: Neovim → Herdr 전송 계층 ([[herdr-ipc-and-routing]])
- **안 A — `vim.uv.new_pipe` NDJSON 직결 (`socket.lua`, 요청당 1연결) + CLI 폴백 (`cli.lua`) (권장)**:
  - 실측 기준 Socket 1회 **0.47ms** vs CLI 1회 **6.22ms** (콜드 스파이크 118ms).
  - `HERDR_SOCKET_PATH` 미존재 또는 Windows Named Pipe 환경에서는 `herdr pane focus --direction <dir> --current` 자동 폴백.
- **안 B — `vim.system` 기반 `herdr` CLI 단일 경로**:
  - 구현 극단적 단순화, CLI 1회 median 6.22ms로 실사용 가능 수준(단, 간헐적 콜드 스파이크 유의).

### ADR-004: MVP 기능 범위 및 UX 계약 ([[edge-and-zoom-semantics]])
- **MVP 필수 (Phase 1)**:
  - `Ctrl+h/j/k/l` 양방향 창 이동 (Normal 모드 기본, Terminal 모드 옵션).
  - `HERDR_ENV=1` 자동 감지 및 비-Herdr 환경 투명 폴백.
  - `disable_when_zoomed` / `auto_unzoom` 줌 정책, `save_on_switch`, Floating Window 보호, `:checkhealth herdr_navigator`.
- **확장 후보 (Phase 2)**:
  - `NavigatePrevious` (`<C-\>`), 스마트 리사이즈(`pane.resize`), pane 스왑(`pane.swap`), `at_edge = "wrap"`.

### ADR-005: 배포 및 저장소 구조
- 단일 저장소 안에 아래 2개 산출물을 함께 버전 관리:
  - Neovim 플러그인 (`lua/herdr_navigator/`, `plugin/`, `doc/`) — `lazy.nvim` 설치 지원.
  - Herdr 측 라우터 (`bin/` 또는 `herdr-plugin/`) + `config.toml` 설정 가이드/자동 설치 헬퍼.

---

## 2. 로컬 실측 검증 완료 결과 (`herdr 0.9.5`, 2026-12-10)

격리 테스트 환경에서 사전 검증 4건 모두 완료 ([[src-experiment-herdr-095-probe]]):

1. **`[[keys.command]]` + `pane.send_keys` 루프 여부 — 통과(루프 없음)**:
   - TUI에 `Ctrl+h` (`0x08`) 입력 → 핸들러 정확히 **1회** 실행 → 대상 pane PTY가 `b'\x08'` 수신, 재트리거 없음.
2. **`[[keys.command]] type = "shell"` 환경변수 주입 — 전용 변수 확인**:
   - `HERDR_PANE_ID` 대신 **`HERDR_ACTIVE_PANE_ID`**, `HERDR_ACTIVE_TAB_ID`, `HERDR_ACTIVE_WORKSPACE_ID`, `HERDR_SOCKET_PATH`, `HERDR_BIN_PATH` 주입 확인.
3. **`zoomed: true`에서 `pane.focus_direction` 기본 동작 — `preserve_zoom` 확정**:
   - `changed: true`, 인접 pane으로 포커스 전환되면서 `layout.zoomed: true` 유지 (tmux와 반대).
   - `disable_when_zoomed` 및 `auto_unzoom`은 `pane.layout`/`pane.edges` 선조회 + 필요 시 `pane.zoom(mode="off")`로 구현.
4. **소켓 모델 및 지연시간 벤치마크 — Socket 압승 (0.72ms vs 12.62ms)**:
   - 소켓은 **요청 1건당 1연결**, 응답은 **tagged enum 래퍼**(`{"type": "...", ...}`).
   - Direct Socket: 1회 `0.47~0.51ms`, 2회 `0.72ms` (max `0.99ms`).
   - `herdr` CLI: 1회 `6.22~6.40ms` (max `118.26ms`), 2회 합계 `12.62ms`.

---

## 연관 문서
- [[overview]]
- [[herdr]]
- [[neovim]]
- [[bidirectional-navigation-handshake]]
- [[nvim-detection-strategies]]
- [[herdr-ipc-and-routing]]
- [[edge-and-zoom-semantics]]
- [[neovim-lua-plugin-architecture]]
- [[multiplexer-nav-comparison]]
