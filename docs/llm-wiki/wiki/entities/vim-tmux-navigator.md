---
id: vim-tmux-navigator
type: entity
aliases:
  - "christoomey/vim-tmux-navigator"
tags:
  - entity
  - reference
  - tmux
  - navigation
created: 2026-12-10
updated: 2026-12-10
sources:
  - "[[src-vim-tmux-navigator]]"
status: active
---

# `christoomey/vim-tmux-navigator`

Vim/Neovim split과 tmux pane을 동일한 키바인딩(`Ctrl+h/j/k/l`, `Ctrl+\`)으로 끊김 없이 이동하는 사실상 표준 레퍼런스 플러그인.

---

## 설계 구조 요약

- **2-파트 협약**:
  1. **Tmux 설정(`.tmux.conf`)**: `bind-key -n 'C-h/j/k/l'`로 전역 인터셉트 → `if-shell "$is_vim"`으로 `pane_tty` 포그라운드 프로세스 검사 → Vim 활성 시 `send-keys`, 비활성 시 `select-pane`.
  2. **Vim 플러그인(`plugin/tmux_navigator.vim`)**: 내부 `wincmd` 시도 → 창 번호 불변(에지 도달) 시 `tmux select-pane` 실행.

---

## `vim-herdr-navigator`로 계승할 기능 계약

- **기본 키바인딩**: `<C-h>`, `<C-j>`, `<C-k>`, `<C-l>` (좌/하/상/우) 및 선택적 `<C-\>` (직전 창 토글).
- **자동 저장 (`save_on_switch`)**: 외부 pane 이탈 시 미저장 버퍼 자동 저장 옵션 (`none` | `update` | `wall`).
- **줌 정책 (`disable_when_zoomed` / `preserve_zoom`)**: pane 확대 작업 중 실수로 줌 해제 방지.
- **경계 정책 (`no_wrap`)**: 화면 최외곽에서 반대편으로 순환 이동 여부 제어.
- **커스텀 매핑 허용**: 기본 키매핑 비활성화 및 사용자 커맨드/Lua 함수 노출.

---

## Herdr 이식 시 차이점 (갭)

- tmux의 `if-shell` 단일 구문과 달리 Herdr `[keys]`는 내장 조건식을 제공하지 않음 → `[[keys.command]]` (`shell` 또는 `plugin_action`)로 라우터 구현 필요.
- tmux의 `ps | grep` TTY 스크래핑 대신 Herdr는 구조화된 `pane.process_info` API 제공 (또는 마커 파일 병행 가능).

---

## 연관 문서
- [[src-vim-tmux-navigator]]
- [[bidirectional-navigation-handshake]]
- [[smart-splits-nvim]]
- [[multiplexer-nav-comparison]]
- [[edge-and-zoom-semantics]]
- [[vim-herdr-navigator-design-options]]
