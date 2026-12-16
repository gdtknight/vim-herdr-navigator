---
id: vim-herdr-navigator-architecture-adr
type: synthesis
aliases:
  - "vim-herdr-navigator 확정 ADR 및 상세 설계서"
  - "Finalized Architecture ADR"
tags:
  - synthesis
  - adr
  - architecture
  - design
  - c99
  - neovim
  - vim
created: 2026-12-10
updated: 2026-12-10
sources:
  - "[[src-herdr-default-config]]"
  - "[[src-herdr-cli-skill]]"
  - "[[src-herdr-api-schema-v22]]"
  - "[[src-experiment-herdr-095-probe]]"
  - "[[src-paulbkim-vim-herdr-navigation]]"
  - "[[src-vim-tmux-navigator]]"
status: active
---

# `vim-herdr-navigator` 확정 ADR 및 상세 아키텍처 설계서

실측 데이터([[src-experiment-herdr-095-probe]], [[src-paulbkim-vim-herdr-navigation]])와 설계 인터뷰를 통해 확정된 아키텍처 결정 기록(ADR-001~006) 및 구현 기준 명세(SSOT).

![[vim-herdr-architecture-options.excalidraw]]

---

## 1. 확정 아키텍처 결정 (ADR-001 ~ ADR-006)

### ADR-001: 타겟 플랫폼, 에디터 및 멀티플렉서 지원 범위
- **결정**: 오픈소스 공개 수준의 **Neovim 0.10+ & Classic Vim 8+/9+ 하이브리드 플러그인** (macOS/Linux 우선).
- **멀티플렉서 우선순위 체인**: 기본 `Herdr TUI ($HERDR_PANE_ID)` → `Herdr Desktop ($HC_TERMINAL_ID / herdr-app)` → `$TMUX` 공존 폴백 → 순수 `wincmd` (`mux_priority = "herdr_first" | "tmux_first"` 옵션으로 중첩 환경 우선순위 전환 지원).
- **Phase 2 확장 구현 완료 (`v0.2.0` 로드맵)**: Herdr Desktop (`$HC_TERMINAL_ID` / `herdr-app do pane.go|pane.resize|pane.swap`, `herdr_desktop.lua` + Classic Vim 대칭), `keymaps` + `at_edge = "wrap"`, `pane.resize` & `pane.swap` 통합 완료.
- **근거**: 표준 `plugin/` + `lua/` + `autoload/` 레이아웃으로 `lazy.nvim`, `vim-plug`, Vim8 `pack/` 모두에서 추가 복사(`dofile`) 없이 즉시 설치 가능.

### ADR-002: Herdr 외부 키 라우터 — 단일 C99 소켓 헬퍼 + Zero-build `POSIX sh` 폴백
- **결정**:
  - 주력: 외부 라이브러리 0개의 **단일 C99 소스 (`native/herdr_nav.c`)**를 `make` (`cc -O2`, 0.3초 빌드, ~17KB)로 `bin/herdr-nav`에 컴파일해 Unix Socket 직결 (**~5.8ms**, 120Hz 1프레임 `8.3ms` 이내).
  - 공식 빌드·폴백 규약: `make`를 공식 0.3초 설치 단계로 명시(`lazy.nvim` `build = "make"`, `vim-plug` `do = 'make'`). `cc` 미설치 환경에서는 `Makefile`이 **`jq` 무의존 POSIX `sh` 스크립트 (`bin/herdr-nav.sh`, ~18ms)**를 `bin/herdr-nav`로 자동 복사하며, `:checkhealth herdr_navigator`가 `bin/herdr-nav` 미존재 시 즉시 진단 안내 (래퍼 셸 5ms 오버헤드 제거).
  - `--focus-only` 모드: `bin/herdr-nav --focus-only <dir> [--zoom <mode>]`를 제공해 구버전 Classic Vim이나 외부 스크립트에서 `process_info` 없이 줌 제어+포커스 이동만 ~5.8ms로 재사용 가능.
  - 등록 호환: **`lazy.nvim` (`build = "make"`) + `herdr plugin link` (`type = "plugin_action"`)**을 공식 1차 설치 경로로 고정(절대 경로 불필요, 래퍼 5ms 오버헤드 0ms 유지). **`config.toml` (`type = "shell"`)** 대안도 동시 지원하며, `make` 빌드 훅이 없는 `herdr plugin install <owner>/<repo>` 단독 설치는 미지원으로 문서화. `:HerdrNavigatorConfig`에서 양쪽 스니펫 출력 및 E2E 단계에서 `herdr plugin link` 실측 검증 포함.
- **근거**:
  - Rust 크로스 컴파일/GitHub Releases 파이프라인 및 `rustup` 의존성 제거.
  - `paulbkim-dev`의 4-프로세스 체인(`bash` + `herdr`×2 + `jq`, ~25~35ms+) 및 `jq` 필수 의존 문제 동시 해소.
  - `bin/herdr-nav`를 직접 실행하므로 래퍼 셸 기동 비용(5.1ms) 0ms.

### ADR-003: 에디터 → Herdr 전송 계층 (최소 응답 + 다단 동작 보장)
- **결정**:
  - **Neovim 0.10+ (`lua/herdr_navigator/mux/herdr_tui.lua`) — 3단 계층**:
    1. 내장 **`vim.uv.new_pipe()` NDJSON 소켓 직결 (~0.5ms, 포크 0회, 요청당 1연결, 비동기)** 주력.
    2. 소켓 미존재·연결 실패 시 **`vim.system(['bin/herdr-nav', '--focus-only', '--zoom', mode, dir])` (~5.8ms)** 폴백.
    3. `bin/herdr-nav` 미존재·실패 시 **`vim.system()` stale-safe `herdr` CLI** 최종 폴백.
  - **Classic Vim 8+/9+ (`autoload/herdr_navigator.vim`) — 3단 계층**:
    1. 내장 **`ch_open('unix:' . $HERDR_SOCKET_PATH, {'mode': 'nl', 'callback': ..., 'close_cb': ..., 'timeout': ...})` Unix Socket 직결 (~0.5ms, 포크 0회, `has('channel')` 시)** 주력 (로컬 Vim 9.1 실측 완료; `silent!` 래핑으로 `E902` 억제, `ch_status !=# 'open'` 또는 `close_cb` 조기종료 시 2순위 자동 폴백, `ch_close()`로 채널 누수 방지).
    2. `unix:` channel 미지원·실패 시 **`job_start(['bin/herdr-nav', '--focus-only', '--zoom', mode, dir])` (~5.8ms)** 폴백.
    3. `bin/herdr-nav` 미존재 시 stale-safe **`job_start(['herdr', ...])` / `system()`** 최종 폴백.
  - **Stale `HERDR_BIN_PATH` 방어**: CLI 폴백(Lua, VimScript, `sh`, C99 모두)에서 `HERDR_BIN_PATH` 실행 가능 여부(`executable`) 검증 후 불가 시 `PATH`의 `herdr`로 자동 폴백 (`herdr update` 후 삭제된 inode 대응).
  - **하위 Herdr 버전 안전성**: `pane.layout` / `pane.zoom`이 미지원(서버 `error` 응답)인 구버전 Herdr에서는 줌 선조회를 중단하고 `preserve` 모드로 안전 폴백.
- **근거**: Neovim과 최신 Classic Vim 양쪽 모두 포크 0회(~0.5ms) 최단 응답을 달성하면서 구버전·미빌드 환경까지 동작 100% 보장. Herdr 서버의 요청당 1연결(request-per-connection) 및 tagged enum 응답(`{"type": "...", ...}`) 규약 준수.

### ADR-004: Neovim 활성 판별 (`is_nvim`) 및 커스텀 키·패스스루
- **결정**:
  - **엄격한 경로 한정 파싱**: C99 경량 상태 머신 JSON 파서와 `bin/herdr-nav.sh` POSIX `awk` JSON 토크나이저로 `result.process_info.foreground_processes[*].{name,argv0}` 경로만 추출 (`cmdline`·`cwd` 내 `"nvim"` 문자열 오탐 원천 차단).
  - **매칭 규칙**: `argv0` basename 정규화(경로·선행 `-` 제거) + 소문자 정규화 후 `vim-tmux-navigator` 호환 패턴(`^g?(view|l?n?vim?x?)(diff)?$`) 대상 배열 내 **`any` 매칭**.
  - 환경변수 `HERDR_NAV_PASSTHROUGH_RE`로 `lazygit`, `k9s`, `vi-sql` 등 비-Vim TUI 옵트인 패스스루 지원.
  - 라우터 CLI 인자 `--key <herdr-key>` 지원으로 `ctrl+h/j/k/l` 외 `alt+h/j/k/l` 등 임의 키 포워딩 가능.
- **근거**: `pane.process_info` 소켓 왕복 0.51ms로 마커 파일 없이 stale-free 판별 가능.

### ADR-005: MVP (Phase 1) UX 계약 및 옵션
- **지원 기능**:
  - 방향 이동: `left`, `down`, `up`, `right` (`<C-h>`, `<C-j>`, `<C-k>`, `<C-l>` 기본 매핑, `vim.v.count1` 전달로 `2<C-l>` 등 count 지원).
  - **전 계층 일관 Zoom 정책**: `zoom_behavior = "preserve" | "disable" | "unzoom"` (기본값 `"preserve"`, 추가 소켓 왕복 0회). Neovim · Classic Vim · Herdr 외부 라우터(`HERDR_NAV_ZOOM_BEHAVIOR`) 모두 동일하게 3종 지원하여 비-Vim pane과 에디터 pane 간 줌 동작 대칭성 보장.
  - **`save_on_switch` 안전성 & 발동 타이밍**: `"none" | "update" | "wall"` (기본값 `"none"`). 무명 버퍼(`[No Name]`)·특수 버퍼(`buftype ~= ""`)·읽기전용(`readonly`)·수정불가(`modifiable == false`)를 필터링하고 `pcall`로 `E32`/`E45` 차단. Herdr 소켓/CLI 응답에서 **실제 포커스 전환 성공(`changed == true`) 확인 직후(~0.5ms) `vim.schedule`로 저장**하여 외곽 경계(`no_neighbor`)·`zoom disable` 시 불필요한 저장 방지 (`$TMUX` 등 응답 없는 경로에서만 이동 직전 저장).
  - **특수 창 보호**: `disable_in_floating_window = true` (플로팅 창에서 외부 위임 차단) + `ignore_filetypes` / `ignore_buftypes` (**`expr = true` 키 패스스루**: 매칭 버퍼에서는 플러그인 개입 없이 원래 `<C-h/j/k/l>` 키를 그대로 통과시켜 Telescope·toggleterm 등 앱 단축키 보존).
  - **`terminal_mode = false` (옵트인)**: 활성화 시 `:terminal` 버퍼에서도 `<C-h/j/k/l>` 이동 지원(`ignore_*` 매칭 시 원키 통과). `<C-\><C-n>` 후 이동을 시도하되 `changed == false` (`no_neighbor`) 또는 `zoom disable`로 실제 이동이 일어나지 않았고 여전히 원래 `:terminal` 창에 머무르면 `vim.schedule`로 `startinsert` 자동 복귀.
  - **초기화·매핑 생명주기 계약**: `plugin/herdr_navigator.vim`은 커맨드(`:HerdrNavigateLeft/Down/Up/Right`, `:HerdrNavigatorConfig`)만 상시 등록. Neovim은 `setup()` 호출 시 매핑 등록(미호출 시 `VimEnter`에서 기존 키맵 미충돌 & `g:herdr_navigator_no_mappings ~= 1`일 때만 폴백 등록), Classic Vim은 `plugin/`에서 `g:herdr_navigator_no_mappings` 확인 후 즉시 등록. 기본 매핑은 `expr = true` + `remap = false`(원키 패스스루 시 무한 재귀 방지)와 `<Cmd>` 호출(`vim.v.count1` 보존; Terminal 모드는 `from_terminal = true` 전달)을 사용.
  - `$TMUX` 공존: `:TmuxNavigate*` 커맨드 존재 시 위임, 미존재 시 `tmux select-pane -L/-D/-U/-R` 직접 실행.
  - **폴백 & 에러 알림 디바운스**: 소켓 실패 시 stale-safe CLI 자동 폴백; 최종 실패 시 동일 오류 원인당 세션 내 1회만 `vim.notify(WARN)` 출력 + 마지막 오류 상세를 `:checkhealth herdr_navigator`에 보존.
- **Phase 2 구현 완료**: `keymaps` + `at_edge = "wrap"` (#21), `pane.resize` & `pane.swap` (#23), Herdr Desktop `$HC_TERMINAL_ID` / `herdr-app` 어댑터 (#25). (`<C-\>` `NavigatePrevious`는 범위 제외)

### ADR-006: 무의존 자동화 테스트 전략
- **결정**: 외부 테스트 플러그인 의존 없이 저장소 자체 테스트 스위트 구성 (`make test`).
  1. **C99 라우터 통합 테스트**: Python/POSIX Mock Unix Domain Socket 서버에 `bin/herdr-nav`를 연결해 `nvim` 포워딩, 셸 포커스 이동, `HERDR_NAV_PASSTHROUGH_RE`, `--key`, 타임아웃·에러 폴백 검증.
  2. **POSIX `sh` 폴백 단위 테스트**: Mock `herdr` 바이너리로 `jq` 없는 환경·stale `HERDR_BIN_PATH`·에러 코드 검증.
  3. **Neovim Headless Lua 테스트**: `nvim --headless -u NONE -l tests/test_nvim.lua`로 split 이동, 에지 위임, `zoom_behavior`(3종), `save_on_switch`, Floating Window 보호, `$TMUX` 폴백, Mock Unix Socket 통신 검증.
  4. **Classic Vim Headless 테스트**: `vim -Nu NONE -es`로 `autoload/herdr_navigator.vim` 검증.
  5. **격리 `herdr` E2E 테스트 (옵션 `make test-e2e`)**: 임시 `HOME`/소켓 `herdr server`에서 실제 `nvim` + `pane.process_info` + `pane.focus_direction` + `pane.send_keys` 왕복 검증.

---

## 2. 저장소 디렉터리 구조

```text
vim-herdr-navigator/
├── Makefile                        # build(C99→sh 폴백), test, lint, clean
├── herdr-plugin.toml               # Herdr 공식 플러그인 매니페스트 (plugin_action)
├── native/
│   └── herdr_nav.c                 # 단일 C99 Unix Socket 라우터 (외부 의존성 0)
├── bin/
│   ├── herdr-nav.sh                # Zero-build POSIX sh 폴백 (jq 무의존)
│   └── herdr-nav                   # (.gitignore) make 산출물 (C99 바이너리 또는 sh 복사본)
├── plugin/
│   └── herdr_navigator.vim         # Vim/Neovim 공용 진입점 (has('nvim-0.10') 분기)
├── autoload/
│   └── herdr_navigator.vim         # Classic Vim 8+/9+ 백엔드
├── lua/
│   └── herdr_navigator/
│       ├── init.lua                # 공개 API: setup(opts), navigate(dir), left/down/up/right
│       ├── config.lua              # 기본값, 옵션 검증, g: 변수 브리지
│       ├── navigator.lua           # wincmd, 에지 판별, floating/save_on_switch/zoom 제어
│       ├── health.lua              # :checkhealth herdr_navigator
│       └── mux/
│           ├── init.lua            # Herdr TUI → $TMUX 라우팅 (향후 Herdr Desktop 확장 지점)
│           ├── herdr_tui.lua       # vim.uv.new_pipe NDJSON 클라이언트 + stale-safe CLI 폴백
│           └── tmux.lua            # TmuxNavigate* 위임 / tmux select-pane 직접 실행
├── doc/
│   └── herdr-navigator.txt         # Vim/Neovim :help 문서
└── tests/
    ├── test_c_router.py            # C99 바이너리 Mock Socket 테스트
    ├── test_sh_fallback.sh         # POSIX sh 폴백 테스트
    ├── test_nvim.lua               # nvim --headless 단위·모킹 테스트
    └── test_vim.vim                # Classic Vim 테스트
```

---

## 3. 컴포넌트 상세 인터페이스 규약

### 3.1 외부 키 라우터 (`bin/herdr-nav` — C99 & `sh` 동일 CLI 계약)

- **호출 시그니처**:
  ```text
  herdr-nav [--focus-only] [--key <herdr-key-name>] [--zoom <preserve|disable|unzoom>] <left|down|up|right>
  ```
  - `--key` 생략 시 기본 매핑: `left`→`ctrl+h`, `down`→`ctrl+j`, `up`→`ctrl+k`, `right`→`ctrl+l`.
  - `--focus-only`: `pane.process_info` 판별을 생략하고 줌 정책 처리 + `pane.focus_direction`만 수행 (에디터 2순위 폴백용). **출력 계약**: 실행 결과 JSON 1줄(`herdr pane focus`와 동일한 `{"result":{"type":"pane_focus_direction","focus":{"changed":...}}}` 형식; `zoom_behavior == "disable"` 차단 시 `changed:false, reason:"zoomed"`)을 `stdout`으로 출력해 호출측의 `save_on_switch` 판별과 일관성 유지.
- **환경변수 해석 우선순위**:
  1. 대상 pane ID: `$HERDR_PANE_ID` (`plugin_action` 주입) → 없으면 `$HERDR_ACTIVE_PANE_ID` (`type = "shell"` 주입) → 둘 다 없으면 `pane_id: null`.
  2. 소켓 경로: `$HERDR_SOCKET_PATH` (C99 직결 사용; 미설정 시 `herdr` CLI 폴백).
  3. CLI 바이너리: `$HERDR_BIN_PATH` (`access(..., X_OK)` 확인) → 불가 시 `PATH`에서 `herdr` 탐색.
  4. 추가 패스스루 패턴: `$HERDR_NAV_PASSTHROUGH_RE` (POSIX ERE `<regex.h>`, `REG_EXTENDED | REG_ICASE | REG_NOSUB`).
  5. 줌 동작 정책: `$HERDR_NAV_ZOOM_BEHAVIOR` (`preserve` 기본 | `disable` | `unzoom`).
- **C99 소켓 시퀀스 (요청당 1연결, 타임아웃 200ms, 응답 버퍼 상한 64KB)**:
  1. Connect #1 → `{"id":"1","method":"pane.process_info","params":{"pane_id":<id_or_null>}}\n` → Read 1 line → Close.
  2. 경량 상태 머신 JSON 파서로 `result.process_info.pane_id` 및 `foreground_processes[*].{name,argv0}`만 추출 후 `argv0` basename 정규화 + `regexec` `any` 매칭.
  3. 매칭 참 → `pane_id`가 `null`이었던 경우 `pane.process_info` 응답 본문의 `result.process_info.pane_id`를 회수해 필수 필드 채움 → Connect #2 → `{"id":"2","method":"pane.send_keys","params":{"pane_id":"<id>","keys":["<key>"]}}\n` → Read 1 line → Close.
  4. 매칭 거짓:
     - `zoom_behavior`가 `disable` 또는 `unzoom`이면 `pane.layout` 선조회 → `zoomed == true`일 때 `disable`은 즉시 종료(exit 0), `unzoom`은 `pane.zoom(mode="off")` 선행 호출.
     - Connect → `{"id":"2","method":"pane.focus_direction","params":{"direction":"<dir>","pane_id":<id_or_null>}}\n` → Read 1 line → Close.
  5. 소켓 연결 실패·프로토콜 에러·`sun_path` 초과 시 `stderr` 1줄 경고 후 실행 바이너리의 실제 디렉터리(macOS `_NSGetExecutablePath` / Linux `/proc/self/exe` / `$HERDR_PLUGIN_ROOT` / `argv[0]` dirname 순 해석) 내 **`herdr-nav.sh`로 `execv` 위임**하여 전체 `process_info`·`zoom_behavior`·`send_keys`/`focus` 계약을 손실 없이 보존 (최종 실패 시 비정상 종료 코드 반환, 무음 실패 금지).

### 3.1.1 Protocol 22 `ResponseResult` 원문 검증표

| Method | `result.type` | 핵심 페이로드 경로 |
| :--- | :--- | :--- |
| `pane.process_info` | `"pane_process_info"` | `result.process_info.{pane_id, foreground_processes[*].{name, argv0}}` |
| `pane.layout` | `"pane_layout"` | `result.layout.{zoomed, focused_pane_id}` |
| `pane.zoom` | `"pane_zoom"` | `result.zoom.{changed, zoomed}` |
| `pane.focus_direction` | `"pane_focus_direction"` | `result.focus.{changed, focused_pane_id, reason}` |
| `pane.send_keys` | `"ok"` | (성공 확인 전용, 에러 시 `error` 객체 반환) |

### 3.2 `herdr-plugin.toml` 계약

```toml
id = "vim-herdr-navigator"
name = "Vim Herdr Navigator"
version = "0.1.0"
min_herdr_version = "0.7.0"
description = "Low-latency Ctrl+h/j/k/l navigation across Herdr panes and Neovim/Vim splits"
platforms = ["linux", "macos"]

[[actions]]
id = "left"
title = "Navigate left (Vim/Herdr)"
contexts = ["global"]
command = ["bin/herdr-nav", "left"]
# down / up / right 동일 구조
```

### 3.3 Neovim 공개 Lua API (`lua/herdr_navigator/init.lua`)

```lua
require("herdr_navigator").setup({
  no_mappings = false,                 -- true 시 기본 <C-h/j/k/l> 매핑 생략
  terminal_mode = false,               -- true 시 Terminal 모드 매핑 추가
  save_on_switch = "none",             -- "none" | "update" | "wall"
  zoom_behavior = "preserve",          -- "preserve" | "disable" | "unzoom"
  disable_in_floating_window = true,   -- Floating window에서 외부 위임 차단
  ignore_filetypes = {},               -- 플러그인 개입 없이 원키 통과(passthrough)할 filetype 목록
  ignore_buftypes = {},                -- 플러그인 개입 없이 원키 통과(passthrough)할 buftype 목록
  tmux_fallback = true,                -- Herdr 외부에서 $TMUX 감지 시 폴백
  mux_priority = "herdr_first",        -- "herdr_first" | "tmux_first" (중첩 실행 시 우선순위)
  socket_timeout_ms = 100,             -- vim.uv 소켓 타임아웃
  notify_once = true,                  -- 동일 에러 원인당 세션 내 1회만 vim.notify(WARN) 출력
})
```

### 3.3.1 Classic Vim 전역 변수 매핑표 (`g:herdr_navigator_*`)

| Classic Vim 변수 | 기본값 | 대응 Neovim `setup()` 옵션 |
| :--- | :--- | :--- |
| `g:herdr_navigator_no_mappings` | `0` | `no_mappings` (`false`) |
| `g:herdr_navigator_terminal_mode` | `0` | `terminal_mode` (`false`) |
| `g:herdr_navigator_save_on_switch` | `'none'` (`0`=`'none'`, `1`=`'update'`, `2`=`'wall'` 호환) | `save_on_switch` |
| `g:herdr_navigator_zoom_behavior` | `'preserve'` | `zoom_behavior` |
| `g:herdr_navigator_ignore_filetypes` | `[]` | `ignore_filetypes` |
| `g:herdr_navigator_ignore_buftypes` | `[]` | `ignore_buftypes` |
| `g:herdr_navigator_tmux_fallback` | `1` | `tmux_fallback` (`true`) |
| `g:herdr_navigator_mux_priority` | `'herdr_first'` | `mux_priority` |

> 참고: `disable_in_floating_window`는 Neovim Floating Window 전용 옵션(Classic Vim popup window는 포커스 대상이 아니므로 해당 없음).

### 3.4 `mux/herdr_tui.lua` 소켓·줌 처리 흐름

1. `zoom_behavior == "preserve"` (기본값):
   - 즉시 비동기 `pane.focus_direction(direction, HERDR_PANE_ID)` 1회 호출 (~0.5ms).
2. `zoom_behavior == "disable"`:
   - `pane.layout(HERDR_PANE_ID)` 조회 → `result.layout.zoomed == true`면 이동 중단, `false`면 `pane.focus_direction` 실행.
3. `zoom_behavior == "unzoom"`:
   - `pane.layout(HERDR_PANE_ID)` 조회 → `zoomed == true`면 `pane.zoom(HERDR_PANE_ID, "off")` 후 `pane.focus_direction` 실행.
4. `vim.uv.new_pipe()` 연결 실패(또는 `HERDR_SOCKET_PATH` 미존재) 시 폴백 계약 유지:
   - `bin/herdr-nav`가 존재하면 `vim.system({ herdr_nav_bin, "--focus-only", "--zoom", zoom_behavior, dir })` 실행, 없거나 실패 시 stale-safe `herdr` CLI(`pane layout` → 필요 시 `pane zoom --off` → `pane focus --direction <dir> --pane <pane_id>`)를 실행하고 stdout JSON의 `result.focus.changed == true`를 파싱해 `save_on_switch` 계약을 동일하게 보존.

---

## 4. 보안·안정성 체크리스트 (구현 시 필수 준수)

- **인젝션 방지**: C99에서 `pane_id`·`key`·`direction`을 JSON 문자열로 직렬화할 때 제어문자·따옴표·백슬래시 이스케이프 및 `direction` 화이트리스트(`left|down|up|right`) 검증. `bin/herdr-nav.sh`에서 `eval`·언쿼팅 변수 확장 금지.
- **버퍼·타임아웃·시스템 경계 보호**:
  - C99 소켓 `SO_RCVTIMEO`/`SO_SNDTIMEO` 설정(200ms) 및 최대 읽기 크기(64KB) 제한, 고정 버퍼 경계 검사(`snprintf` 반환값 검증).
  - C99 프로세스 시작 시 `signal(SIGPIPE, SIG_IGN)` 설정으로 서버 조기 종료 시 `SIGPIPE`(exit 141) 크래시 차단 및 `herdr-nav.sh` 폴백 도달 보장.
  - Linux/macOS `-std=c99` 이식성 확보를 위해 `#define _POSIX_C_SOURCE 200809L` 및 macOS `#define _DARWIN_C_SOURCE` feature test macro 명시 (`struct timeval`, `readlink`, `<regex.h>` 선언 보장).
  - `sockaddr_un.sun_path` 길이 상한 사전 검증(`strlen(path) >= sizeof(addr.sun_path)`, macOS 104B) → 초과 시 즉시 CLI 폴백.
  - 잘못된 `HERDR_NAV_PASSTHROUGH_RE` 정규식 시 크래시 방지: C99는 `regcomp` 실패 시, `bin/herdr-nav.sh`는 POSIX `awk` 사전 정규식 유효성 검증 실패 시 `stderr` 1줄 경고 후 기본 Vim 패턴 매칭 정상 계속 진행(BSD `awk` 호환 문자 단위 JSON 파싱).
- **Neovim/Vim 비동기 안전 및 경합 방지**:
  - 모든 `vim.uv` 콜백 내 VimL/API 호출(`vim.notify`, `:update`, `:wall`, `startinsert`, `vim.api.*`)은 반드시 `vim.schedule()`로 래핑해 `E5560` 크래시 방지.
  - **In-flight 단일 요청 가드**: 외부 네비게이션 요청(`pane.layout` → `zoom` → `focus_direction` 포함)이 진행 중일 때 빠른 키 연타로 인한 중복 발사·2칸 점프를 차단하고 완료/타임아웃 시 가드 해제.
- **에러 가시성**: `paulbkim-dev` Issue #17의 교훈을 반영해 소켓·CLI 모두 실패 시 무음 무시하지 않고 진단 가능한 에러 반환/로그 출력.

---

## 연관 문서
- [[overview]]
- [[herdr]]
- [[neovim]]
- [[vim-tmux-navigator]]
- [[herdr-community-nav-plugins]]
- [[bidirectional-navigation-handshake]]
- [[herdr-ipc-and-routing]]
- [[edge-and-zoom-semantics]]
- [[neovim-lua-plugin-architecture]]
- [[vim-herdr-navigator-design-options]]
