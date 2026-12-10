---
id: src-experiment-herdr-095-probe
type: source
raw_source: "raw/experiment-herdr-095-runtime-probe.md"
aliases:
  - "Herdr 0.9.5 Runtime Verification Results"
tags:
  - source
  - experiment
  - benchmark
  - herdr
  - protocol-22
created: 2026-12-10
updated: 2026-12-10
sources: []
status: active
---

# Source: Herdr 0.9.5 격리 런타임 실측 검증 결과

- **원본 파일**: `raw/experiment-herdr-095-runtime-probe.md`
- **검증 환경**: macOS, `herdr 0.9.5` (Protocol 22), `NVIM v0.12.7`, 임시 `HOME`·소켓 격리 세션

---

## 핵심 실측 결과

1. **`[[keys.command]]` + `pane.send_keys` 루프 여부 — 루프 없음 확정**:
   - TUI에 `Ctrl+h` (`0x08`) 입력 시 `type = "shell"` 핸들러 정확히 **1회** 실행.
   - 핸들러가 `pane.send_keys(pane_id, ["ctrl+h"])` 호출 시 대상 pane PTY가 `b'\x08'` 수신, 키바인딩 재트리거 미발생.
2. **`[[keys.command]] type = "shell"` 전용 환경변수 주입 확인**:
   - 관리 pane의 `HERDR_PANE_ID` 대신 **`HERDR_ACTIVE_PANE_ID`**, `HERDR_ACTIVE_TAB_ID`, `HERDR_ACTIVE_WORKSPACE_ID`, `HERDR_ACTIVE_PANE_CWD`, `HERDR_SOCKET_PATH`, `HERDR_BIN_PATH`, `HERDR_CONFIG_PATH` 주입.
   - `pane.current` 선조회 없이 `HERDR_ACTIVE_PANE_ID`와 `HERDR_SOCKET_PATH` 즉시 사용 가능.
3. **Zoomed 상태 `pane.focus_direction` 동작 — `preserve_zoom` 기본 확정**:
   - `zoomed: true`에서 `pane.focus_direction(left)` 호출 시 `changed: true`, 인접 pane으로 포커스 전환되면서 **`layout.zoomed: true` 유지** (tmux 기본 unzoom과 반대).
4. **소켓 연결 모델 및 응답 와이어 포맷 확인**:
   - **요청 1건당 1연결(request-per-connection)**: 1회 응답 후 서버가 소켓 종료 (재사용 시 `BrokenPipeError`).
   - **Tagged enum `result` 래퍼**: `{"type": "pane_process_info", "process_info": {...}}`, `{"type": "pane_focus_direction", "focus": {...}}`, `{"type": "pane_edges", "edges": {...}}`, `{"type": "pane_zoom", "zoom": {...}}`.
5. **지연시간 벤치마크 (20회 측정, macOS)**:
   - Direct Unix Socket: 1회 `0.47~0.51ms`, 2회 연속(`process_info` + `focus`) **`0.72ms`** (max `0.99ms`).
   - `herdr` CLI: 1회 `6.22~6.40ms` (초기 콜드 스파이크 `118.26ms`), 2회 합계 추정 **`12.62ms`**.

---

## 연관 위키 페이지
- [[herdr]]
- [[bidirectional-navigation-handshake]]
- [[herdr-ipc-and-routing]]
- [[edge-and-zoom-semantics]]
- [[vim-herdr-navigator-design-options]]
