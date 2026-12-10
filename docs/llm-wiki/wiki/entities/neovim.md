---
id: neovim
type: entity
aliases:
  - "Neovim"
  - "nvim"
tags:
  - entity
  - neovim
  - lua
  - editor
created: 2026-12-10
updated: 2026-12-10
sources:
  - "[[src-vim-tmux-navigator]]"
  - "[[src-multiplexer-nav-patterns]]"
  - "[[src-herdr-cli-skill]]"
status: active
---

# Neovim (`nvim`)

Lua 기반 확장 API와 내장 `libuv`(`vim.uv`) 이벤트 루프를 제공하는 현대적 Vim 포크 에디터. `vim-herdr-navigator`의 에디터 측 플러그인 런타임 타겟.

---

## 창 이동 및 경계 감지 API

- **창 이동 실행**: `vim.cmd.wincmd(dir)` (`h`, `j`, `k`, `l`, `p`).
- **경계 도달 판별**:
  - 이동 전 `local prev_win = vim.api.nvim_get_current_win()` (또는 `vim.fn.winnr()`).
  - `wincmd` 실행 후 현재 창 ID/번호 비교 → 불변 시 해당 방향 최외곽 split 도달로 판정.
  - 또는 `vim.fn.winnr(dir) == vim.fn.winnr()`로 `wincmd` 실행 전 사전 판별 가능 (단, `count`·특수 레이아웃 시 주의).
- **Floating Window 판별**:
  - `vim.api.nvim_win_get_config(0).relative ~= ""`로 Telescope·Lazy·LSP hover 등 플로팅 창 식별.

---

## 외부 통신 및 수명주기 훅

### 1. IPC / 프로세스 실행 옵션
- **직접 Unix Socket 통신 (`vim.uv.new_pipe`)**:
  - `vim.env.HERDR_SOCKET_PATH`에 비동기 연결 후 `vim.json.encode`로 NDJSON 1줄 전송.
  - 서브프로세스 포크 비용 제로 → 최단 지연시간 기대.
- **CLI 비동기 실행 (`vim.system`)**:
  - `vim.system({ vim.env.HERDR_BIN_PATH or "herdr", "pane", "focus", "--direction", dir, "--current" })`.
  - 구현 단순성 및 Windows Named Pipe·원격 프로토콜 변경 호환성 우수.

### 2. 생명주기 이벤트 (`nvim_create_autocmd`)
- 마커 파일 또는 `pane.report_metadata` 전략 채택 시 활용 이벤트:
  - 진입/복귀: `VimEnter`, `VimResume`, `FocusGained`
  - 종료/중단: `VimLeavePre`, `VimSuspend`, `FocusLost`

### 3. 모드별 키매핑 범위
- Normal 모드(`"n"`): 기본 `Ctrl+h/j/k/l` 창 이동 대상.
- Terminal 모드(`"t"`): `:terminal` 버퍼 내부에서 `<C-\><C-n>` 전환 후 이동 지원 여부 설계 선택 필요.

---

## 연관 문서
- [[neovim-lua-plugin-architecture]]
- [[bidirectional-navigation-handshake]]
- [[edge-and-zoom-semantics]]
- [[vim-herdr-navigator-design-options]]
