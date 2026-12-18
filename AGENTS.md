# AGENTS.md

`vim-herdr-navigator` 저장소에서 작업하는 AI 코딩 에이전트 및 협업자용 공용 가이드.  
(`CLAUDE.md`는 이 파일에 대한 심볼릭 링크)

---

## 1. 프로젝트 개요

- **목적**: `Ctrl+h/j/k/l` 단일 키바인딩으로 Herdr TUI pane과 Neovim/Classic Vim split 간 경계 없이 이동하는 초저지연 하이브리드 플러그인.
- **지원 범위**: Neovim `>= 0.10`, Classic Vim `8+/9+`, Herdr `>= 0.7.0` (`0.9.5` / Protocol 22 실측 검증), macOS/Linux.
- **멀티플렉서 우선순위**: 기본 `Herdr TUI ($HERDR_PANE_ID)` → `Herdr Desktop ($HC_TERMINAL_ID / herdr-app)` → `$TMUX` 공존 폴백 → 순수 `wincmd` (`mux_priority`로 `tmux_first` 전환 가능).
- **설계 SSOT**: 아키텍처 결정(ADR-001~006) 및 프로토콜 원문 근거는 아래 위키 참조.
  - 확정 ADR·상세 설계서: `docs/llm-wiki/wiki/syntheses/vim-herdr-navigator-architecture-adr.md`
  - 지식 베이스 색인: `docs/llm-wiki/wiki/index.md`

---

## 2. 디렉터리 구조 및 모듈 경계

```text
vim-herdr-navigator/
├── Makefile                        # build(C99→sh 폴백), build-sh, lint, test, test-e2e, clean
├── herdr-plugin.toml               # Herdr 공식 플러그인 매니페스트 (plugin_action 12종: nav/resize/swap)
├── native/herdr_nav.c              # 외부 의존성 0 단일 C99 Unix Socket 라우터
├── bin/
│   ├── herdr-nav.sh                # jq 무의존 POSIX sh + awk 폴백 라우터
│   ├── herdr-desktop-setup.sh      # Herdr Desktop 모드·레이아웃·keys.json 자동 설치/제거
│   └── herdr-nav                   # (.gitignore) make 빌드 산출물 (커밋 금지)
├── herdr-desktop/mods/
│   ├── vim-nav/                    # Herdr Desktop 양방향 Ctrl+h/j/k/l 스마트 라우터 모드
│   └── tmux-prefix/                # Herdr Desktop 선택적 Ctrl+a prefix 분할·줌·리사이즈·탭 HUD 모드
├── plugin/herdr_navigator.vim      # 공용 진입점 (has('nvim-0.10') 분기, 커맨드 등록)
├── autoload/herdr_navigator.vim    # Classic Vim 8+/9+ 3단계 백엔드
├── lua/herdr_navigator/
│   ├── init.lua                    # 공개 API (setup, navigate, left/down/up/right, config_snippet)
│   ├── config.lua                  # 기본값, 옵션 검증, g: 변수 브리지, plugin_root()
│   ├── navigator.lua               # wincmd, 에지 판별, floating/passthrough/save/terminal 제어
│   ├── health.lua                  # :checkhealth herdr_navigator
│   └── mux/
│       ├── init.lua                # Herdr TUI ↔ Herdr Desktop ↔ $TMUX 라우터
│       ├── herdr_tui.lua           # Neovim 3단계 백엔드 (vim.uv 소켓 → 라우터 → CLI)
│       ├── herdr_desktop.lua       # Herdr Desktop ($HC_TERMINAL_ID / herdr-app) 비동기 어댑터
│       └── tmux.lua                # :TmuxNavigate* 위임 / tmux select-pane·resize-pane·swap-pane 직접 실행
├── doc/herdr-navigator.txt         # Vim/Neovim :help 문서
├── tests/                          # 외부 플러그인 무의존 자동화 테스트 7종
└── docs/llm-wiki/                  # 원문 자료(raw/) 및 누적 설계 위키(wiki/)
```

---

## 3. 핵심 아키텍처 불변량 (Invariants)

수정 시 아래 계약을 반드시 유지.

### 3.1 외부 의존성 0 원칙
- `native/herdr_nav.c`: C99 표준 + POSIX 헤더만 사용 (`cc -O2 -std=c99 -Wall -Wextra -Werror` 무경고 빌드).
- `bin/herdr-nav.sh`: POSIX `sh` + 기본 `awk`만 사용 (`jq`, `bash` 전용 문법 금지).
- `tests/`: 외부 Vim/Neovim 테스트 플러그인이나 서드파티 패키지 의존 금지.

### 3.2 Herdr Protocol 22 및 소켓 계약
- **요청당 1연결 (Request-per-connection)**: NDJSON 1줄 송신 → 1줄 응답 수신 → 즉시 소켓 종료.
- **방어 한계**: 응답 버퍼 상한 64KB, 타임아웃 적용(C99 200ms, Neovim `socket_timeout_ms` 기본 100ms, Classic Vim 200ms), `SIGPIPE` 무시(C99).
- **하위 버전 안전성**: `pane.layout` 서버 `error` 응답 시 실패 처리 대신 `preserve` 모드로 안전 폴백.

### 3.3 경로 한정 프로세스 판별
- `pane.process_info` 응답 파싱 시 `result.process_info.foreground_processes[*].{name,argv0}` 경로만 검사 (`cmdline`, `cwd` 내 `"nvim"` 오탐 차단).
- `argv0`는 basename 추출 + 선행 `-` 제거 + 소문자 정규화 후 `^g?(view|l?n?vim?x?)(diff)?$` 및 선택적 `HERDR_NAV_PASSTHROUGH_RE` 대상 배열 내 `any` 매칭.
- C99(`native/herdr_nav.c`)와 POSIX `sh`(`bin/herdr-nav.sh`)의 파싱·매칭 규칙 및 CLI 시그니처(`--focus-only`, `--action`, `--amount`, `--key`, `--zoom`, `--at-edge`, `--version`)를 항상 대칭 유지.

### 3.4 3단계 폴백 및 Stale `HERDR_BIN_PATH` 방어
- **Neovim (`mux/herdr_tui.lua`)**: `vim.uv.new_pipe` 직결 → `bin/herdr-nav --focus-only` → `herdr` CLI.
- **Classic Vim (`autoload/herdr_navigator.vim`)**: `ch_open('unix:...')` 직결 → `bin/herdr-nav --focus-only` → `herdr` CLI.
- **C99 라우터 (`native/herdr_nav.c`)**: 소켓 장애·`HERDR_SOCKET_PATH` 미설정·`sun_path` 초과·JSON 파싱 실패 시 인접 `herdr-nav.sh`로 `execv` 폴백.
- **Stale 바이너리 방어**: 모든 CLI 폴백 경로에서 `$HERDR_BIN_PATH` 실행 가능 여부 확인 후 불가 시 `PATH`의 `herdr` 탐색 (`herdr update` 후 삭제된 inode 대응).

### 3.5 전 계층 일관 UX 계약
- **`zoom_behavior` & `at_edge`**: `zoom_behavior`(`preserve` | `disable` | `unzoom`) 및 `at_edge`(`stop` | `wrap`) 계약을 Neovim · Classic Vim · C99 · POSIX `sh` 전 계층에서 동일하게 지원.
- **`keymaps` & `resize`/`swap`**: 방향별 커스텀 키(`keymaps`, opt-in `resize_keymaps`/`swap_keymaps`) 및 개별 비활성화(`false`/`""`/`0`) 지원, `:HerdrNavigatorConfig` 스니펫과 자동 동기화. `pane.resize`/`pane.swap` 역시 내부 split 우선 → 3단계 Herdr 백엔드 및 `$TMUX` 폴백 대칭 지원.
- **`save_on_switch`**: Herdr 경로는 응답에서 `changed == true` 확인 직후 저장 (`$TMUX` 경로만 이동 직전 저장). 무명·특수(`buftype ~= ""`)·읽기전용·수정불가 버퍼는 자동 제외.
- **매핑 및 특수 창**:
  - `expr = true`, `remap = false`로 `ignore_filetypes`/`ignore_buftypes` 원키 패스스루 시 무한 재귀 방지.
  - Neovim `setup()` 호출 시 `VeryLazy` 이벤트에서 매핑 재등록(LazyVim 등 배포판 기본 매핑 덮어쓰기 대응).
  - Floating Window(`disable_in_floating_window`) 외부 위임 차단, `terminal_mode` 외곽 경계 시 `startinsert` 자동 복귀.
  - `in_flight` 가드로 비동기 이동 중 중복 요청 차단 및 `notify_once` 에러 디바운스 유지.

---

## 4. 빌드·린트·테스트 명령어

변경 후 커밋/PR 전 아래 검증 실행.

| 명령어 | 설명 |
| :--- | :--- |
| `make build` | `native/herdr_nav.c` 컴파일 → `bin/herdr-nav` (`cc` 실패 시 `bin/herdr-nav.sh` 자동 복사) |
| `make build-sh` | `bin/herdr-nav.sh`를 `bin/herdr-nav`로 설치 (POSIX `sh` 폴백 강제 검증용) |
| `make check-version` | `VERSION` SSOT와 `herdr-plugin.toml`·C99·POSIX `sh`·선택적 `TAG` 일치 검증 |
| `make lint` | `sh -n` 문법 검사 및 `shellcheck` 점검 (`REQUIRE_SHELLCHECK=1` 시 미설치 실패 처리) |
| `make test` | 전체 자동화 테스트 (`test_scaffold.sh`, `test_c_router.py`, `test_sh_fallback.sh`, `test_nvim.lua`, `test_vim.vim`, `test_vim_socket.py`) |
| `make test-asan` | `-fsanitize=address,undefined` 빌드 후 C99 라우터 테스트 실행 및 기본 빌드 복원 |
| `make test-sh-mode` | `make build-sh` 강제 폴백 모드에서 전체 에디터·`sh` 테스트 실행 및 기본 빌드 복원 |
| `make test-e2e` | 격리 임시 `HOME`/소켓 기반 실제 `herdr` + `nvim` E2E 검증 (`herdr` 설치 환경) |
| `make install-desktop` | Herdr Desktop용 `vim-nav` 양방향 라우터 모드 + 개인 레이아웃 복제 + `keys.json` 설치 |
| `make install-desktop-prefix` | `vim-nav` + `tmux-prefix`(`Ctrl+a` TUI 호환 분할·줌·리사이즈·탭) 함께 설치 |
| `make uninstall-desktop` | Herdr Desktop 설치 모드·레이아웃 블록·추가 키바인딩 안전 제거 |
| `make clean` | `bin/herdr-nav` 등 빌드 산출물 삭제 |

- **CI (`.github/workflows/ci.yml`)**: `ubuntu-latest`(Neovim `stable`, `v0.10.0`)·`macos-latest`(Neovim `stable`) 매트릭스 + `REQUIRE_SHELLCHECK=1` + `make test-sh-mode`, 별도 `asan-ubsan` Job 및 `lua-lint` Job 수행.
- **릴리스 (`.github/workflows/release.yml`)**: `v*.*.*` 태그 푸시 시 엄격 SemVer 검증(`^v[0-9]+\.[0-9]+\.[0-9]+$`)·`verify`(`contents: read`, `luacheck` 포함) 게이트 통과 후 `publish`(`contents: write`) 잡에서 소스 아카이브·`SHA256SUMS.txt` 자동 발행.

---

## 5. 언어별 구현 수칙

- **C99 (`native/herdr_nav.c`)**:
  - `-Wall -Wextra -Werror` 무경고 유지, 모든 경로에서 `fd`·`regex_t` 해제.
  - JSON 직렬화 시 `append_json_string()`을 통한 제어문자·따옴표·백슬래시 이스케이프 필수.
- **POSIX Shell (`bin/herdr-nav.sh`, `tests/*.sh`)**:
  - `set -eu` 유지, 변수 인용 철저, `shellcheck` 경고 0건 유지.
- **Neovim Lua (`lua/herdr_navigator/*.lua`)**:
  - `vim.uv`, `vim.system`, `vim.json` 등 Neovim 0.10+ 표준 API 사용.
  - 비동기 콜백에서 Vim API 접근 시 `vim.schedule()` 래핑, UI/버퍼 호출은 `pcall()` 보호.
  - 단위 테스트를 위한 `reset_for_test()` / 상태 조회 헬퍼 규약 유지.
- **Classic Vim (`plugin/`, `autoload/`)**:
  - 모든 함수에 `abort` 선언, `ch_open`/`ch_close`는 `silent!` 래핑 및 조기 종료(`close_cb`) 누수 방지.

---

## 6. 문서·위키 및 Git 협업 규칙

- **문서 동기화**:
  - 옵션·키바인딩·CLI 인자·설치 방법 변경 시 `README.md`, `doc/herdr-navigator.txt`, `:HerdrNavigatorConfig`(`init.lua` / `autoload/herdr_navigator.vim`)를 함께 갱신.
  - 아키텍처 결정이나 프로토콜 실측 근거 변경 시 `docs/llm-wiki/wiki/` 해당 페이지와 `index.md`, `log.md` 동기화.
  - 릴리스 버전 갱신 시 `VERSION`(SSOT), `herdr-plugin.toml`, `native/herdr_nav.c`(`HERDR_NAV_VERSION`), `bin/herdr-nav.sh`(`HERDR_NAV_VERSION`) 4곳을 동기화 (`tests/test_scaffold.sh`에서 자동 검증).
- **GitHub Flow**:
  - `main` 직접 커밋·푸시 금지. 이슈 기반 작업 브랜치(`feat/<N>-<desc>`, `fix/<N>-<desc>`, `docs/<N>-<desc>`, `refactor/<N>-<desc>`) 분기 후 PR 머지.
  - 커밋 제목 형식: `[#<N>] <type>(<scope>): <description>` (예: `[#11] fix(neovim): Fix VeryLazy override and root`).
  - PR 본문은 `.github/PULL_REQUEST_TEMPLATE.md` 구조 준수.
  - 빌드 산출물(`bin/herdr-nav`) 및 로컬 로그(`*.log`) 커밋 금지.
