# Reference Archive: christoomey/vim-tmux-navigator

- Source URL: https://github.com/christoomey/vim-tmux-navigator
- Archived Date: 2026-12-10
- Purpose: Neovim/Vim split과 tmux pane 간 `Ctrl+h/j/k/l` 및 `Ctrl+\` 통합 창 이동 레퍼런스 아키텍처 정리

## 1. 핵심 메커니즘 (양방향 핸드셰이크)

### A. Tmux 측 (외부 멀티플렉서 인터셉트)
- `~/.tmux.conf`에서 prefix 없이 `-n` 플래그로 `C-h`, `C-j`, `C-k`, `C-l`, `C-\`를 전역 바인딩.
- 키 입력 시 `if-shell` 조건문으로 현재 활성 pane의 포그라운드 프로세스가 Vim/Neovim인지 판별(`is_vim`).
  ```tmux
  is_vim="ps -o state= -o comm= -t '#{pane_tty}' \
      | grep -iqE '^[^TXZ ]+ +(\\S+\\/)?g?(view|n?vim?x?)(diff)?$'"
  bind-key -n 'C-h' if-shell "$is_vim" 'send-keys C-h' 'select-pane -L'
  bind-key -n 'C-j' if-shell "$is_vim" 'send-keys C-j' 'select-pane -D'
  bind-key -n 'C-k' if-shell "$is_vim" 'send-keys C-k' 'select-pane -U'
  bind-key -n 'C-l' if-shell "$is_vim" 'send-keys C-l' 'select-pane -R'
  ```
- 판별 결과:
  - `is_vim` 참: tmux가 `send-keys C-h` 등으로 키 입력을 Vim/Neovim 프로세스에 그대로 전달.
  - `is_vim` 거짓: tmux가 `select-pane -L/-D/-U/-R`을 직접 실행해 인접 tmux pane으로 포커스 이동.

### B. Vim/Neovim 측 (내부 창 이동 및 경계 위임)
- Vim/Neovim 내부에서 `C-h/j/k/l` 매핑이 `TmuxNavigateLeft/Down/Up/Right` 커맨드 호출.
- 이동 전 현재 윈도우 번호(`winnr()`)를 기록하고 `wincmd h/j/k/l` 실행.
- 이동 후 윈도우 번호가 변하지 않았으면(현재 방향의 최외곽 split에 도달) tmux로 제어를 위임:
  - `$TMUX` 환경변수로 tmux 세션 내부 여부 확인.
  - `tmux select-pane -L/-D/-U/-R` 호출로 외부 pane으로 포커스 전환.

## 2. 주요 동작 옵션 및 엣지 케이스

| 옵션 | 역할 | 비고 |
| :--- | :--- | :--- |
| `g:tmux_navigator_no_mappings` | 기본 `C-h/j/k/l`, `C-\` 매핑 비활성화 | 사용자 커스텀 키매핑 지원 |
| `g:tmux_navigator_save_on_switch` | tmux pane으로 이동 시 자동 저장 (`1`: `:update`, `2`: `:wall`) | 에디터 이탈 시 미저장 유실 방지 |
| `g:tmux_navigator_disable_when_zoomed` | tmux pane이 zoom 상태일 때 외부 이동 차단 | 전체화면 작업 중 실수로 zoom 해제되는 현상 방지 |
| `g:tmux_navigator_preserve_zoom` | tmux pane 이동 시 `-Z` 플래그로 zoom 상태 유지 | `disable_when_zoomed` 활성화 시 무효 |
| `g:tmux_navigator_no_wrap` | 화면 끝 경계에서 반대편 pane으로 순환(wrap) 금지 | 경계 고정 선호 사용자 대상 |
| `TmuxNavigatePrevious` (`C-\`) | 직전 활성 split/pane으로 토글 복귀 | 내부/외부 이전 창 상태 추적 필요 |

## 3. 한계 및 고려사항
- `ps` + `grep` 기반 `is_vim` 판별은 매 키 입력마다 서브셸 프로세스를 실행하며, SSH 원격 세션 내부 Vim 감지나 비표준 바이너리명(wrapper/symlink)에서 오탐·미탐 가능성 존재.
- 터미널 모드(`:terminal` 내장 셸)나 Floating Window(Telescope, Lazy, LSP hover 등)에서의 이동 예외 처리가 별도 고려 대상.
