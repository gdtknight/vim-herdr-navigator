# vim-herdr-navigator

`Ctrl+h/j/k/l` 단일 키바인딩으로 [Herdr](https://herdr.dev) TUI pane과 Neovim/Vim split 간 경계 없이 이동하는 초저지연 하이브리드 플러그인.  
[`christoomey/vim-tmux-navigator`](https://github.com/christoomey/vim-tmux-navigator)의 워크플로를 Herdr Protocol 22 Unix Socket 직결 구조로 구현.

---

## 핵심 특징

- **체감 무지연 아키텍처 (로컬 macOS 실측)**:
  - **에디터 → Herdr**: Neovim 0.10+ (`vim.uv.new_pipe`) · Classic Vim 9+ (`ch_open('unix:...')`) 모두 **포크 0회, ~0.5ms** Unix Socket 직결.
  - **Herdr → 에디터**: 외부 라이브러리 0개 단일 C99 소켓 라우터(`native/herdr_nav.c`, `cc -O2` 0.3초 빌드) — **~5.8ms** (120Hz 1프레임 `8.3ms` 이내).
  - **자동 폴백**: 컴파일러 미설치 또는 소켓 장애 시 **`jq` 무의존 POSIX `sh` 라우터(`bin/herdr-nav.sh`)** 및 stale-safe `herdr` CLI로 자동 전환.
- **Neovim 0.10+ & Classic Vim 8+/9+ 하이브리드**: 표준 `plugin/` + `lua/` + `autoload/` 구조로 추가 `dofile` 복사 없이 설치.
- **`$TMUX`·Herdr Desktop 공존**: Herdr TUI(`$HERDR_PANE_ID`) → Herdr Desktop(`$HC_TERMINAL_ID`, `herdr-app`) → `$TMUX` 순 자동 라우팅 (`mux_priority`로 중첩 실행 우선순위 제어).
- **실전 UX 보호**:
  - 전 계층 일관 줌 정책 (`preserve` / `disable` / `unzoom`)
  - 안전한 `save_on_switch` (`changed == true` 확인 직후 저장, 무명·특수·읽기전용 버퍼 자동 제외)
  - Floating Window 이탈 차단, `ignore_filetypes`/`ignore_buftypes` 원키 패스스루, `terminal_mode` 자동 복귀
  - `:checkhealth herdr_navigator` 및 `:HerdrNavigatorConfig` 설정 스니펫 생성기

---

## 요구 사항

- **Herdr** `>= 0.7.0` (`0.9.5` / Protocol 22 실측 검증)
- **에디터**: Neovim `>= 0.10` 또는 Classic Vim `8+/9+` (`+channel` 권장)
- **빌드 도구**: macOS/Linux 기본 C 컴파일러(`cc`) + `make` *(미설치 시 자동으로 `jq` 무의존 POSIX `sh` 라우터 사용)*

---

## 설치 및 설정

### 1. 에디터 플러그인 설치

#### `lazy.nvim` (Neovim / LazyVim)

```lua
{
  "gdtknight/vim-herdr-navigator",
  event = "VeryLazy",
  build = "make",
  opts = {
    -- 기본값으로 바로 동작. 필요 시 아래 옵션 조정
    -- zoom_behavior = "preserve", -- "preserve" | "disable" | "unzoom"
    -- save_on_switch = "none",    -- "none" | "update" | "wall"
  },
}
```

> 참고: `event = "VeryLazy"` + `opts = {}` 조합은 LazyVim 기본 `<C-h/j/k/l>` 매핑을 자동 회수하면서 `ignore_filetypes`/`ignore_buftypes` 원키 패스스루(`expr = true`)를 그대로 유지.  
> `keys`로 지연 로딩 또는 커스텀 키를 직접 선언할 때는 `<cmd>HerdrNavigate*<cr>` 대신 `expr_map()`을 사용해야 패스스루가 유지됨:
>
> ```lua
> keys = {
>   { "<C-h>", function() return require("herdr_navigator").expr_map("left", "<C-h>") end,  expr = true, remap = false, desc = "Navigate left (vim/herdr)" },
>   { "<C-j>", function() return require("herdr_navigator").expr_map("down", "<C-j>") end,  expr = true, remap = false, desc = "Navigate down (vim/herdr)" },
>   { "<C-k>", function() return require("herdr_navigator").expr_map("up", "<C-k>") end,    expr = true, remap = false, desc = "Navigate up (vim/herdr)" },
>   { "<C-l>", function() return require("herdr_navigator").expr_map("right", "<C-l>") end, expr = true, remap = false, desc = "Navigate right (vim/herdr)" },
> },
> ```

> 참고: 기존 `nvim-tmux-navigation` 등 `<C-h/j/k/l>`을 바인딩하는 플러그인과 동시 활성화 시 매핑이 충돌할 수 있음. `vim-herdr-navigator`는 `$TMUX` 폴백을 내장하므로 기존 플러그인을 비활성화하거나 `no_mappings`로 분리 권장.

#### `vim-plug` (Neovim / Classic Vim)

```vim
Plug 'gdtknight/vim-herdr-navigator', { 'do': 'make' }
```

> 참고: `bin/herdr-nav`는 `make` 산출물(`.gitignore` 대상)이므로 `herdr plugin install` 단독 설치 대신 플러그인 매니저(`build = "make"`) + `herdr plugin link` 경로를 공식 지원.

---

### 2. Herdr TUI 연결 (`~/.config/herdr/config.toml`)

#### 방법 1 (권장): `herdr plugin link` + `plugin_action`

플러그인 디렉터리에서 1회 링크 실행 (Neovim 내 `:HerdrNavigatorConfig`로 실제 경로 스니펫 출력 가능):

```bash
herdr plugin link ~/.local/share/nvim/lazy/vim-herdr-navigator
```

`~/.config/herdr/config.toml`에 아래 4개 블록 추가 후 `prefix+shift+r`로 설정 리로드:

```toml
[[keys.command]]
key = "ctrl+h"
type = "plugin_action"
command = "vim-herdr-navigator.left"

[[keys.command]]
key = "ctrl+j"
type = "plugin_action"
command = "vim-herdr-navigator.down"

[[keys.command]]
key = "ctrl+k"
type = "plugin_action"
command = "vim-herdr-navigator.up"

[[keys.command]]
key = "ctrl+l"
type = "plugin_action"
command = "vim-herdr-navigator.right"
```

#### 방법 2 (대안): `type = "shell"` 직접 지정

`herdr plugin link` 없이 직접 경로를 지정하거나 `alt+h/j/k/l` 같은 커스텀 키를 쓸 경우:

```toml
[[keys.command]]
key = "alt+h"
type = "shell"
command = "/path/to/vim-herdr-navigator/bin/herdr-nav --key alt+h left"
```

---

### 3. Herdr Desktop 연결 (`herdr-app`)

Herdr Desktop 안에서 Neovim/Vim을 열면 `$HC_TERMINAL_ID`가 자동 감지되어 **에디터 → Herdr Desktop pane** 방향(`Ctrl+h/j/k/l` → `herdr-app do pane.go`)은 별도 설정 없이 즉시 동작.  
반대 방향(**일반 터미널 pane → Neovim/Vim**)까지 단일 `Ctrl+h/j/k/l`로 통일하려면 번들 `herdr-desktop/mods/` 설치 스크립트 실행:

```bash
# 1) 양방향 Ctrl+h/j/k/l 스마트 라우터(vim-nav)만 설치
make -C ~/.local/share/nvim/lazy/vim-herdr-navigator install-desktop

# 2) Herdr TUI 스타일 Ctrl+a prefix(분할·줌·리사이즈·탭)까지 함께 통일
make -C ~/.local/share/nvim/lazy/vim-herdr-navigator install-desktop-prefix

# 미리보기(--dry-run) / 제거(--uninstall)
sh ~/.local/share/nvim/lazy/vim-herdr-navigator/bin/herdr-desktop-setup.sh --dry-run --with-prefix
make -C ~/.local/share/nvim/lazy/vim-herdr-navigator uninstall-desktop
```

- **동작 원리**:
  - `vim-nav` 모드(`~/.config/herdr-app/mods/vim-nav/`)가 포커스된 pane의 프로그램을 판별해 `nvim`/`vim`이면 `terminal.send_key`로 키 전달, 일반 셸/에이전트면 `pane.go` 실행.
  - 원본 기본 레이아웃(`main.json`)은 수정하지 않고 개인 복제본(`main-vim-nav.json`)에만 안전 마운트하며, `keys.json` 수정 전 타임스탬프 백업(`keys.json.bak-*`) 자동 생성.
  - 커스텀 키·리사이즈 픽셀·패스스루 프로그램 지원: `bin/herdr-desktop-setup.sh --key-left alt-h ... --resize-px 60 --passthrough lazygit,k9s`.
- **`--with-prefix` 추가 단축키** (`tmux-prefix` 팝업 HUD, Herdr TUI 호환):
  - `Ctrl+a` → `|` (수직 분할), `-` (수평 분할), `m` (줌 토글), `Shift+H/J/K/L` (리사이즈 40px), `Shift+R` (연속 리사이즈 모드: `h/j/k/l`, `Esc`/`Enter` 종료), `<`/`>` (탭 순서 이동), `,` (탭 이름 변경), `c` (새 탭), `x` (pane 닫기), `Ctrl+a` (원키 전달)
  - 직결 탭 단축키: `Ctrl+Alt+h` (이전 탭), `Ctrl+Alt+l` (다음 탭), `Ctrl+Alt+x` (탭 닫기)
- **복구**: `make uninstall-desktop` 또는 Herdr Desktop 내장 탈출 키 `Ctrl+Alt+Shift+Esc`로 즉시 순정 복구 가능.

---

## 옵션

### Neovim (`require("herdr_navigator").setup({ ... })`)

| 옵션 | 기본값 | 설명 |
| :--- | :--- | :--- |
| `no_mappings` | `false` | `true` 시 기본 매핑 등록 비활성화 |
| `keymaps` | `{ left = "<C-h>", down = "<C-j>", up = "<C-k>", right = "<C-l>" }` | 방향별 커스텀 키바인딩 (`false`/`""`/`0`로 개별 비활성화 가능, `:HerdrNavigatorConfig` 자동 반영) |
| `resize_keymaps` | `{ left = false, down = false, up = false, right = false }` | opt-in 방향별 리사이즈 키바인딩 (내부 split 우선 리사이즈 → 경계/단일 split 시 Herdr `pane.resize`/`tmux resize-pane` 위임) |
| `swap_keymaps` | `{ left = false, down = false, up = false, right = false }` | opt-in 방향별 스왑 키바인딩 (인접 split 버퍼 스왑 → 경계 시 Herdr `pane.swap`/`tmux swap-pane` 위임) |
| `resize_amount` | `3` | 에디터 split 및 tmux 리사이즈 단위 셀 수 (`1..500`, `[count]`로 호출별 재정의 가능) |
| `herdr_resize_amount` | `nil` | Herdr TUI `pane.resize` 비율 override (`0.0001..100`, 미지정 시 Herdr 기본 스텝 사용) |
| `herdr_desktop_resize_px` | `nil` | Herdr Desktop `herdr-app do pane.resize --px` 픽셀 override (`1..2000`, 미지정 시 기본 40px) |
| `at_edge` | `"stop"` | 최외곽 경계 동작: `"stop"` \| `"wrap"` (Herdr TUI 반대편 끝 pane 및 에디터 내부 split 순환 이동; Herdr Desktop은 내부 split wrap만 적용) |
| `terminal_mode` | `false` | `true` 시 `:terminal` 모드에서도 이동·리사이즈·스왑 (외곽 경계 시 `startinsert` 자동 복귀) |
| `save_on_switch` | `"none"` | 외부 pane 전환 성공(`changed == true`) 시 저장: `"none"` \| `"update"` \| `"wall"` |
| `zoom_behavior` | `"preserve"` | Herdr TUI pane zoom 상태 정책: `"preserve"` \| `"disable"` \| `"unzoom"` *(Herdr TUI 전용)* |
| `disable_in_floating_window` | `true` | Floating Window(LSP hover, Lazy 등)에서 외부 위임 차단 |
| `ignore_filetypes` | `{}` | 개입 없이 원키 패스스루할 `filetype` 목록 (예: `{ "TelescopePrompt" }`) |
| `ignore_buftypes` | `{}` | 개입 없이 원키 패스스루할 `buftype` 목록 (예: `{ "prompt" }`) |
| `tmux_fallback` | `true` | Herdr 외부에서 `$TMUX` 감지 시 `:TmuxNavigate*` 또는 `tmux select-pane`/`resize-pane`/`swap-pane` 폴백 |
| `mux_priority` | `"herdr_first"` | Herdr(`$HERDR_PANE_ID`/`$HC_TERMINAL_ID`)·`$TMUX` 동시 존재 시 우선순위: `"herdr_first"` \| `"tmux_first"` |
| `socket_timeout_ms` | `100` | `vim.uv` 소켓 RPC 타임아웃(ms) |
| `notify_once` | `true` | 동일 오류 원인당 세션 내 1회만 `vim.notify(WARN)` 출력 |

### 명령어

- 이동: `:HerdrNavigateLeft`, `:HerdrNavigateDown`, `:HerdrNavigateUp`, `:HerdrNavigateRight` (`[count]` 지원)
- 리사이즈: `:HerdrResizeLeft`, `:HerdrResizeDown`, `:HerdrResizeUp`, `:HerdrResizeRight` (`[count]` 지원)
- 스왑: `:HerdrSwapLeft`, `:HerdrSwapDown`, `:HerdrSwapUp`, `:HerdrSwapRight`
- 설정 스니펫: `:HerdrNavigatorConfig`

### Classic Vim (`g:herdr_navigator_*`)

- `g:herdr_navigator_no_mappings` (`0`)
- `g:herdr_navigator_keymaps` (`{'left': '<C-h>', 'down': '<C-j>', 'up': '<C-k>', 'right': '<C-l>'}`)
- `g:herdr_navigator_resize_keymaps` (`{}` — 방향별 opt-in)
- `g:herdr_navigator_swap_keymaps` (`{}` — 방향별 opt-in)
- `g:herdr_navigator_resize_amount` (`3`)
- `g:herdr_navigator_herdr_resize_amount` (미설정 시 Herdr TUI 기본값)
- `g:herdr_navigator_herdr_desktop_resize_px` (미설정 시 Herdr Desktop 기본 40px)
- `g:herdr_navigator_at_edge` (`'stop'` \| `'wrap'`)
- `g:herdr_navigator_terminal_mode` (`0`)
- `g:herdr_navigator_save_on_switch` (`'none'`, `0`/`1`/`2` 호환)
- `g:herdr_navigator_zoom_behavior` (`'preserve'`)
- `g:herdr_navigator_ignore_filetypes` (`[]`)
- `g:herdr_navigator_ignore_buftypes` (`[]`)
- `g:herdr_navigator_tmux_fallback` (`1`)
- `g:herdr_navigator_mux_priority` (`'herdr_first'`)
- `g:herdr_navigator_socket_timeout_ms` (`200`)

### Herdr 라우터 환경변수

| 변수 | 기본값 | 설명 |
| :--- | :--- | :--- |
| `HERDR_NAV_ZOOM_BEHAVIOR` | `preserve` | 일반 셸/에이전트 pane에서의 줌 정책 (`preserve` \| `disable` \| `unzoom`) |
| `HERDR_NAV_AT_EDGE` | `stop` | 일반 셸/에이전트 pane에서의 최외곽 경계 동작 (`stop` \| `wrap`) |
| `HERDR_NAV_PASSTHROUGH_RE` | `""` | 이동 키를 자체 처리하는 비-Vim TUI 정규식 (예: `'^(lazygit\|k9s)$'`) |

---

## 진단 및 테스트

- Neovim 환경 점검: `:checkhealth herdr_navigator`
- 설정 스니펫 출력: `:HerdrNavigatorConfig`
- 로컬 빌드·린트·테스트 실행:
  ```bash
  make build      # C99 네이티브 라우터 빌드 (cc 부재 시 POSIX sh 자동 복사)
  make lint       # sh -n 및 shellcheck 점검
  make test       # 스캐폴딩 + C99 Mock Socket + POSIX sh + Neovim + Classic Vim 전체 테스트
  make test-e2e   # 격리된 임시 HOME/소켓으로 실제 herdr + nvim E2E 테스트
  ```

---

## 설계 문서 (LLM Wiki)

- 확정 ADR 및 상세 아키텍처 설계서: [`docs/llm-wiki/wiki/syntheses/vim-herdr-navigator-architecture-adr.md`](docs/llm-wiki/wiki/syntheses/vim-herdr-navigator-architecture-adr.md)
- 위키 허브: [`docs/llm-wiki/wiki/overview.md`](docs/llm-wiki/wiki/overview.md)

## 라이선스

MIT License ([LICENSE](LICENSE))
