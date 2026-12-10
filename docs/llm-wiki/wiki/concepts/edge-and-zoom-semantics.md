---
id: edge-and-zoom-semantics
type: concept
aliases:
  - "경계·줌·특수창 처리 시맨틱"
  - "Edge, Zoom & Special Window Semantics"
tags:
  - concept
  - ux
  - edge-detection
  - zoom
  - floating-window
created: 2026-12-10
updated: 2026-12-10
sources:
  - "[[src-vim-tmux-navigator]]"
  - "[[src-multiplexer-nav-patterns]]"
  - "[[src-herdr-api-schema-v22]]"
  - "[[src-herdr-default-config]]"
  - "[[src-experiment-herdr-095-probe]]"
status: active
---

# 경계·줌·특수창 처리 시맨틱 (Edge, Zoom & Special Windows)

단순 방향 이동을 넘어 실사용 품질을 좌우하는 엣지 케이스 정책 모음. `vim-tmux-navigator`와 `smart-splits.nvim`, `herdr-splits.nvim`의 검증된 UX 계약 기반.

---

## 1. 경계(Edge) 정책

- **내부 에지 판별 (Neovim)**:
  - `wincmd <dir>` 전후 `vim.api.nvim_get_current_win()` 비교.
  - 동일 창 유지 시 에지 도달 → Herdr `pane.focus_direction` 호출.
- **외부 에지 판별 (Herdr)**:
  - `pane.focus_direction` 응답의 `changed: false`, `reason: "no_neighbor"`로 외부 에지 확인 가능.
  - 사전 조회가 필요할 경우 `pane.edges` (`left/right/up/down: bool`) 또는 `pane.neighbor` (`neighbor_pane_id: string | null`) 활용.
- **Wrap-around 정책 (`at_edge`)**:
  - `stop` (기본 권장): Herdr 외곽 경계 도달 시 이동 중단 (`no_wrap`과 동일).
  - `wrap` (선택 옵션): 반대편 Neovim split 또는 반대편 Herdr pane으로 순환.

---

## 2. Zoom(확대) 상태 처리

Herdr `PaneLayoutSnapshot`에 `zoomed: boolean` 필드가 포함되어 있으며 `pane.zoom` (`mode: "on"|"off"|"toggle"`) API 제공.

| 정책 옵션 | 동작 | 참고 레퍼런스 |
| :--- | :--- | :--- |
| **`preserve_zoom` (Herdr 기본 동작 실측 확정)** | `zoomed: true`에서 `pane.focus_direction` 호출 시 **줌을 유지한 채** 인접 pane으로 포커스 전환 ([[src-experiment-herdr-095-probe]]) | Herdr 0.9.5 서버 기본 동작 (tmux 기본 unzoom과 반대) |
| `disable_when_zoomed = true` | 이동 전 `pane.layout` / `pane.edges`에서 `zoomed == true` 확인 시 외부 이동 차단 | `vim-tmux-navigator` |
| `auto_unzoom` (smart unzoom) | `zoomed == true`일 때 명시적으로 `pane.zoom(mode="off")` 호출 후 `pane.focus_direction` 실행 | `herdr-splits.nvim` |

---

## 3. 자동 저장 및 직전 창 복귀

- **`save_on_switch`**:
  - `false` / `"none"`: 저장 안 함 (기본값).
  - `"update"`: 외부 Herdr pane으로 포커스 이탈 직전 현재 버퍼 수정 시 `:update` 실행.
  - `"wall"`: 모든 수정 버퍼 `:wall` 실행.
- **직전 창 토글 (`<C-\>` / `NavigatePrevious`)**:
  - Herdr `config.toml`에 `last_pane` 키바인딩 액션은 존재하나, Protocol 22 Socket API에 `pane.focus_last` 직접 메서드는 미확인 → Neovim/라우터 측 이전 `pane_id` 캐싱 + `pane.focus(pane_id)`로 구현 가능 여부 설계 단계 검증 필요.

---

## 4. Neovim 특수 창 및 모드 예외

- **Floating Window** (`vim.api.nvim_win_get_config(0).relative ~= ""`):
  - Telescope, Lazy, Mason, LSP hover 등 플로팅 창에서 `Ctrl+h/j/k/l` 입력 시 의도치 않은 외부 Herdr pane 점프 방지 옵션(`disable_in_floating_window` 등).
- **Terminal 모드 (`:terminal`)**:
  - 내장 터미널 버퍼에서 `Ctrl+h/j/k/l`을 셸에 그대로 보낼지, `<C-\><C-n>` 후 창 이동할지 사용자 설정 옵션화 권장.
- **Filetype/Buftype 무시 목록**:
  - `neo-tree`, `NvimTree`, `qf` 등 사이드바/피커와의 호환성 고려.

---

## 연관 문서
- [[vim-tmux-navigator]]
- [[smart-splits-nvim]]
- [[herdr-community-nav-plugins]]
- [[bidirectional-navigation-handshake]]
- [[neovim-lua-plugin-architecture]]
