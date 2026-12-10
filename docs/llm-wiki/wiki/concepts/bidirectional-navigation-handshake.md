---
id: bidirectional-navigation-handshake
type: concept
aliases:
  - "양방향 창 이동 핸드셰이크"
  - "Seamless Navigation Handshake"
tags:
  - concept
  - architecture
  - handshake
  - keybinding
created: 2026-12-10
updated: 2026-12-10
sources:
  - "[[src-vim-tmux-navigator]]"
  - "[[src-multiplexer-nav-patterns]]"
  - "[[src-herdr-api-schema-v22]]"
  - "[[src-experiment-herdr-095-probe]]"
status: active
---

# 양방향 창 이동 핸드셰이크 (Bidirectional Navigation Handshake)

멀티플렉서([[herdr]])와 내부 에디터([[neovim]])가 동일한 단축키(`Ctrl+h/j/k/l`)를 충돌 없이 공유하기 위한 2단계 키 라우팅·경계 위임 프로토콜.

![[navigation-handshake-flow.excalidraw]]

---

## 1. 핵심 문제

- **입력 계층 우선권**: 터미널 키 입력은 항상 외부 멀티플렉서(Herdr TUI)가 먼저 수신.
- **딜레마**:
  - Herdr가 `Ctrl+h/j/k/l`을 무조건 가로채면 Neovim 내부 split 이동 불가.
  - Herdr가 `Ctrl+h/j/k/l`을 무조건 통과시키면 일반 셸·에이전트 pane에서 인접 pane으로 이동 불가.

---

## 2. 2단계 핸드셰이크 흐름

### 단계 A: 외부 인터셉트 (Herdr → Neovim 또는 Herdr)
1. 사용자가 `Ctrl+h/j/k/l` 입력.
2. Herdr `[[keys.command]]` 바인딩이 라우터 호출.
3. 라우터가 현재 포커스된 pane에서 Neovim 활성 여부 판별 ([[nvim-detection-strategies]]).
4. 분기:
   - **Neovim 비활성** (일반 셸, AI 에이전트, 로그 뷰어 등): Herdr가 `pane.focus_direction` 실행으로 즉시 인접 pane 이동.
   - **Neovim 활성**: Herdr가 `pane.send_keys`로 `ctrl+h/j/k/l`을 Neovim PTY로 포워딩.

### 단계 B: 내부 이동 및 경계 위임 (Neovim → Herdr)
1. Neovim 플러그인이 포워딩된 `Ctrl+h/j/k/l` 수신.
2. 내부 창 이동 전 현재 창 ID 기록 후 `wincmd h/j/k/l` 실행.
3. 분기:
   - **창 ID 변경됨** (내부 split 존재): 이동 완료, Herdr 호출 없음.
   - **창 ID 불변** (현재 방향 최외곽 에지 도달): 줌·경계 정책([[edge-and-zoom-semantics]]) 검사 후 `HERDR_ENV=1` 환경에서 Herdr API(`pane.focus_direction`) 호출로 외부 인접 pane 이동.

---

## 3. 무한 루프 방지 조건 (실측 검증 완료)

- Herdr가 `pane.send_keys`로 키를 주입할 때 **Herdr의 키 인터셉트 계층이 재트리거되지 않고 대상 pane의 PTY로 직접 전달**되어야 함.
- `herdr 0.9.5` 격리 TUI 실측 결과([[src-experiment-herdr-095-probe]]): `[[keys.command]]`에 `ctrl+h`를 바인딩한 상태에서 `pane.send_keys(pane_id, ["ctrl+h"])` 호출 시 핸들러 **정확히 1회 실행**, 대상 pane PTY가 `b'\x08'` 수신, **무한 루프 미발생 확정**.

---

## 연관 문서
- [[vim-tmux-navigator]]
- [[nvim-detection-strategies]]
- [[herdr-ipc-and-routing]]
- [[edge-and-zoom-semantics]]
- [[neovim-lua-plugin-architecture]]
