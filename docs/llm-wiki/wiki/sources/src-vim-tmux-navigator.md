---
id: src-vim-tmux-navigator
type: source
raw_source: "raw/ref-vim-tmux-navigator.md"
aliases:
  - "vim-tmux-navigator Reference Summary"
tags:
  - source
  - reference
  - tmux
  - vim-tmux-navigator
created: 2026-12-10
updated: 2026-12-10
sources: []
status: active
---

# Source: `christoomey/vim-tmux-navigator` Reference Archive

- **원본 파일**: `raw/ref-vim-tmux-navigator.md`
- **출처**: https://github.com/christoomey/vim-tmux-navigator

---

## 핵심 발췌

### 1. 양방향 핸드셰이크 모델
- **Tmux 측(외부 게이트키퍼)**:
  - `bind-key -n 'C-h/j/k/l'`로 prefix 없이 키 가로채기.
  - `if-shell "$is_vim"`으로 `pane_tty`의 포그라운드 프로세스(`ps` + `grep`) 검사.
  - Vim/Neovim 활성 시 `send-keys`로 키 전달, 비활성 시 `select-pane -L/-D/-U/-R` 실행.
- **Vim/Neovim 측(내부 이동 + 경계 위임)**:
  - 이동 전 `winnr()` 저장 → `wincmd h/j/k/l` 실행 → `winnr()` 불변 시 경계 도달로 판정.
  - 경계 도달 시 `$TMUX` 확인 후 `tmux select-pane`으로 외부 이동 위임.

### 2. 검증된 UX 옵션 계약
- `save_on_switch`: 외부 이동 시 자동 저장 (`0`: 미저장, `1`: `:update`, `2`: `:wall`).
- `disable_when_zoomed`: pane zoom 상태에서 외부 이동 차단.
- `preserve_zoom`: 외부 이동 시 zoom 유지(`-Z`).
- `no_wrap`: 화면 경계 반대편 순환 금지.
- `NavigatePrevious` (`<C-\>`): 직전 활성 split/pane 토글 복귀.
- `no_mappings`: 기본 키맵 비활성화(커스텀 바인딩 허용).

### 3. 알려진 한계
- 매 키 입력마다 `ps | grep` 서브셸 생성 오버헤드.
- SSH 원격 세션 내부 Vim 또는 비표준 래퍼 바이너리명 감지 취약.
- Floating Window·`:terminal` 버퍼 처리 별도 고려 필요.

---

## 연관 위키 페이지
- [[vim-tmux-navigator]]
- [[bidirectional-navigation-handshake]]
- [[edge-and-zoom-semantics]]
- [[multiplexer-nav-comparison]]
