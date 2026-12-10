# Reference Archive: Multiplexer & Neovim Seamless Navigation Patterns

- Archived Date: 2026-12-10
- Sources:
  - `mrjones2014/smart-splits.nvim` (https://github.com/mrjones2014/smart-splits.nvim)
  - `swaits/zellij-nav.nvim` / `vim-zellij-navigator` + `zellij-autolock`
  - Herdr community integrations: `KoalaVim/herdr-nvim-aware`, `lmilojevicc/herdr-splits.nvim`, `paulbkim-dev/vim-herdr-navigation`, `bojackduy/nvim-herdr-navigation`
  - Herdr official docs (https://herdr.dev)

## 1. smart-splits.nvim (모듈형 백엔드 아키텍처)

- **핵심 개념**: 에디터 내부 창 이동·리사이즈 로직(Core)과 멀티플렉서별 통신 계층(Backend)을 분리.
- **지원 백엔드 및 통신 방식**:
  - **tmux**: `$TMUX` 감지 → `tmux select-pane` / `tmux resize-pane` 실행.
  - **WezTerm**: `$WEZTERM_PANE` 감지 → `wezterm cli activate-pane-direction` 실행.
  - **Zellij**: `$ZELLIJ_SESSION_NAME` 감지 → `zellij action move-focus` 등 액션 전송.
  - **Kitty**: `allow_remote_control yes` + Unix socket(`listen_on`) + Kitty Kitten 원격 제어 프로토콜(`kitten @ focus-window`). SSH 소켓 포워딩으로 원격 Neovim 지원 가능.
- **UX 설계 패턴**:
  - **At-edge 정책(`at_edge`)**: `'wrap'` | `'split'` | `'stop'` 중 선택 가능.
  - **Non-file/Floating 창 처리**: 파일 트리·피커·플로팅 윈도우 예외 처리 또는 무시 목록 지원.
  - **Resize 통합**: 단순 이동(`move_cursor_*`) 외에 `resize_*` 및 `swap_buf_*`까지 동일 추상화로 확장.

## 2. zellij-nav.nvim + zellij-autolock (Rust TUI 멀티플렉서 모달 패턴)

- **핵심 문제**: Zellij는 tmux처럼 `if-shell` 기반 키 인터셉트가 기본 방식이 아니며, modifier 키(`Ctrl`/`Alt`)를 자체 모드로 가로챔.
- **해결 패턴 (Lock Mode + Auto-Lock)**:
  - WASM 플러그인 `zellij-autolock`이 활성 프로세스(`nvim`, `vim`)를 감지해 Zellij를 자동으로 `locked` 모드(전 키 passthrough)로 전환.
  - Neovim 내부에서는 `zellij-nav.nvim`이 키를 받아 내부 이동을 시도하고, 에지 도달 시 `zellij action move-focus-or-tab <dir>` 호출.
  - Neovim을 벗어나 일반 셸 pane으로 이동하면 `normal` 모드로 복귀해 Zellij 자체 키바인딩으로 다시 Neovim pane에 진입 가능.

## 3. Herdr 생태계 기존 커뮤니티 접근 방식

- **Herdr 공식 확장 지점 (`herdr.dev`)**:
  - `config.toml`의 `[keys]` 직접 바인딩 및 `[[keys.command]]` (`type = "shell"`, `"pane"`, `"popup"`, `"plugin_action"`).
  - 환경변수: `HERDR_ENV=1`, `HERDR_SOCKET_PATH`, `HERDR_PANE_ID`, `HERDR_TAB_ID`, `HERDR_WORKSPACE_ID`, `HERDR_BIN_PATH`.
  - NDJSON over Unix Domain Socket(macOS/Linux) / Named Pipe(Windows) 기반 Socket API (Protocol 22).
  - 공유 가능한 Herdr Plugin 패키지(`herdr-plugin.toml`) 및 `plugin_action` 실행 타입.
- **커뮤니티 구현체 특징**:
  - `KoalaVim/herdr-nvim-aware`: Neovim이 포커스된 pane을 소유 중이면 키를 Neovim으로 전달하고, 아니면 Herdr 레이아웃 액션(이동·분할·닫기·줌·스크롤) 실행.
  - `lmilojevicc/herdr-splits.nvim`: 이동 + 리사이즈 통합, smart unzoom(줌된 pane에서 이동 시 자동 해제), wrap-around 옵션, non-file 피커/사이드바 트랩 방지.
  - `vim-herdr-navigation` 계열(`paulbkim-dev/vim-herdr-navigation`, `bojackduy/nvim-herdr-navigation`): `$XDG_CACHE_HOME/herdr/nvim-panes/` 아래에 pane별 Neovim PID 마커 파일을 생성/삭제해 Neovim 활성 여부를 경량 판별.

## 4. 비교 시 핵심 설계 질문
1. **외부(Herdr) → 내부(Neovim) 키 라우팅 지연시간**: 매 키 입력마다 셸 스폰 + `herdr` CLI 호출 vs 경량 마커 파일/직접 소켓 통신 vs Herdr Plugin Action.
2. **Neovim 활성 판별 신뢰성**: `pane.process_info` API 조회 vs PID 마커 파일(`VimEnter`/`VimLeave`/`VimSuspend`/`VimResume` autocmd) vs `pane.report_metadata` 토큰 활용.
3. **내부(Neovim) → 외부(Herdr) 통신 방식**: `vim.system({"herdr", "pane", "focus", ...})` CLI 호출 vs `vim.uv.new_pipe()`로 `HERDR_SOCKET_PATH`에 NDJSON 직접 전송.
4. **원격 SSH(`herdr --remote` / `--machine`) 및 Windows Named Pipe 호환성**.
