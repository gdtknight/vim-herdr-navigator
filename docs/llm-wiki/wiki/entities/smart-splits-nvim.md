---
id: smart-splits-nvim
type: entity
aliases:
  - "mrjones2014/smart-splits.nvim"
  - "smart-splits"
tags:
  - entity
  - reference
  - neovim
  - lua
  - architecture
created: 2026-12-10
updated: 2026-12-10
sources:
  - "[[src-multiplexer-nav-patterns]]"
status: active
---

# `mrjones2014/smart-splits.nvim`

Neovim(Lua) 중심의 현대적 창 이동·리사이즈·버퍼 스왑 플러그인. 다중 멀티플렉서(tmux, WezTerm, Zellij, Kitty)를 추상화한 모듈형 아키텍처 레퍼런스.

---

## 주요 아키텍처 패턴

### 1. Core / Backend 계층 분리
- **Core**: Neovim 내부 split 이동, 에지 감지, `at_edge` 정책(`wrap` | `split` | `stop`), 무시 버퍼/파일타입 처리, 리사이즈 알고리즘.
- **Multiplexer Backend 인터페이스**:
  - `is_in_session()` — 환경변수 기반 세션 감지 (`$TMUX`, `$WEZTERM_PANE`, `$ZELLIJ_SESSION_NAME`, Kitty 소켓 등).
  - `move_pane(direction)` — 방향 포커스 이동.
  - `resize_pane(direction, amount)` — 경계 기준 크기 조절.
  - `at_edge(direction)` — 멀티플렉서 외곽 경계 판별.

### 2. 소켓 기반 원격 제어 레퍼런스 (Kitty Backend)
- Unix Domain Socket을 통한 저지연 원격 제어 모델.
- SSH 소켓 포워딩 환경에서도 로컬 터미널 ↔ 원격 Neovim 간 이동 유지 가능.

### 3. `vim-herdr-navigator` 설계 시사점
- Herdr 프로토콜을 독립 `mux/herdr.lua` 어댑터로 캡슐화하면 향후 transport 교체(CLI ↔ 직접 Unix Socket) 및 테스트 모킹(Stub/Driver) 용이.
- 초기 MVP는 이동(`Ctrl+h/j/k/l`)에 집중하되, `pane.resize`와 `pane.swap`이 Herdr API에 이미 존재하므로 인터페이스 확장성 확보 유리.

---

## 연관 문서
- [[src-multiplexer-nav-patterns]]
- [[vim-tmux-navigator]]
- [[neovim-lua-plugin-architecture]]
- [[multiplexer-nav-comparison]]
- [[herdr-community-nav-plugins]]
