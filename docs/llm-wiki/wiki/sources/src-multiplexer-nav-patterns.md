---
id: src-multiplexer-nav-patterns
type: source
raw_source: "raw/ref-multiplexer-nav-patterns.md"
aliases:
  - "Multiplexer Navigation Patterns Summary"
tags:
  - source
  - reference
  - smart-splits
  - zellij
  - herdr-ecosystem
created: 2026-12-10
updated: 2026-12-10
sources: []
status: active
---

# Source: Multiplexer & Neovim Seamless Navigation Patterns

- **원본 파일**: `raw/ref-multiplexer-nav-patterns.md`
- **포함 레퍼런스**: `smart-splits.nvim`, `zellij-nav.nvim` + `zellij-autolock`, Herdr 커뮤니티 플러그인(`herdr-nvim-aware`, `herdr-splits.nvim`, `vim-herdr-navigation`)

---

## 핵심 발췌

### 1. `smart-splits.nvim` 패턴
- **Core / Backend 분리**: Neovim 내부 경계·리사이즈 로직과 멀티플렉서별 통신(tmux, WezTerm, Zellij, Kitty) 완전 분리.
- **Kitty 소켓 패턴**: Unix domain socket 원격 제어 및 SSH 소켓 포워딩 지원.
- **확장 UX**: `at_edge` (`wrap` | `split` | `stop`), non-file/floating 창 무시 목록, 리사이즈·버퍼 스왑 통합.

### 2. `zellij-nav.nvim` 모달 패스스루 패턴
- `if-shell` 미지원 멀티플렉서에서 `zellij-autolock`으로 Neovim 활성 시 `locked` 모드(전 키 passthrough) 자동 전환.
- Neovim 경계 도달 시 `zellij action move-focus-or-tab` 호출, 일반 셸 pane 진입 시 `normal` 모드 복귀.

### 3. Herdr 커뮤니티 기존 접근 방식
- `KoalaVim/herdr-nvim-aware`: Neovim 활성 시 키 포워딩, 비활성 시 Herdr 레이아웃 액션(이동·분할·닫기·줌·스크롤) 처리.
- `lmilojevicc/herdr-splits.nvim`: 이동·리사이즈 통합, smart unzoom, wrap-around, non-file 피커 트랩 방지.
- `vim-herdr-navigation` 계열: `$XDG_CACHE_HOME/herdr/nvim-panes/` 마커 파일에 pane별 Neovim PID 기록해 저지연 판별.

---

## 연관 위키 페이지
- [[smart-splits-nvim]]
- [[herdr-community-nav-plugins]]
- [[nvim-detection-strategies]]
- [[multiplexer-nav-comparison]]
- [[vim-herdr-navigator-design-options]]
