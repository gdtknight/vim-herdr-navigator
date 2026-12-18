# vim-herdr-navigator Wiki Log

시간순 append-only 작업 기록. 최근 이력 조회: `grep "^## \[" wiki/log.md | tail -10`

---

## [2026-12-10] init | vim-herdr-navigator Wiki 초기화
- 도메인: Neovim & Herdr TUI Seamless Pane Navigation Design
- 3계층 구조(`raw/`, `wiki/`, `WIKI_SCHEMA.md`) 생성 완료


## [2026-12-10] ingest | 초기 핵심 소스 6건 일괄 인제스트
- Herdr 0.9.5 1차 자료 4건(`herdr-default-config.toml`, `herdr-cli-skill.md`, `herdr-api-schema.json` Protocol 22, `herdr-cli-subcommands.txt`) 및 레퍼런스 아카이브 2건(`ref-vim-tmux-navigator.md`, `ref-multiplexer-nav-patterns.md`) 인제스트
- `wiki/sources/` 6건, `wiki/entities/` 5건, `wiki/concepts/` 5건, `wiki/syntheses/` 2건 생성 및 `overview.md`, `index.md` 갱신

## [2026-12-10] visualize | Excalidraw 핵심 다이어그램 2종 생성
- `wiki/visuals/navigation-handshake-flow.excalidraw.md` (46 elements, 양방향 핸드셰이크 흐름도) 생성·검증
- `wiki/visuals/vim-herdr-architecture-options.excalidraw.md` (38 elements, 3계층 아키텍처 및 IPC 계층도) 생성·검증

## [2026-12-10] lint | 정적 무결성 및 의미 점검 통과
- 23개 페이지 스캔: Errors 0, Warnings 0 (`wiki_tool.py lint` 통과)
- 의미 점검 결과: 로컬 `herdr 0.9.5` 격리 세션에서 검증할 4개 실험 항목(`pane.send_keys` 루프 여부, `keys.command` 환경변수 주입, `zoomed` 시 `pane.focus_direction` 기본 동작, Socket vs CLI 지연시간) 도출


## [2026-12-10] ingest | Herdr 0.9.5 격리 런타임 실측 결과 인제스트 및 위키 갱신
- `raw/experiment-herdr-095-runtime-probe.md` 및 `wiki/sources/src-experiment-herdr-095-probe.md` 추가
- 실측 확정 사항 반영: `pane.send_keys` 루프 미발생, `[[keys.command]]` 전용 `HERDR_ACTIVE_PANE_ID` 주입, `pane.focus_direction` 줌 유지(`preserve_zoom`) 기본 동작, 요청당 1연결 소켓 모델 및 tagged enum 응답 래퍼, Socket(0.47~0.72ms) vs CLI(6.22~12.62ms) 벤치마크
- 갱신 페이지: `herdr.md`, `bidirectional-navigation-handshake.md`, `herdr-ipc-and-routing.md`, `edge-and-zoom-semantics.md`, `vim-herdr-navigator-design-options.md`, `overview.md`, `index.md`


## [2026-12-10] ingest | paulbkim-dev 원문 검증·C99 벤치마크 인제스트 및 확정 ADR 작성
- `raw/ref-paulbkim-vim-herdr-navigation.md` 및 `wiki/sources/src-paulbkim-vim-herdr-navigation.md` 추가
- `herdr-community-nav-plugins.md`의 `paulbkim-dev/vim-herdr-navigation` 마커 파일 오기를 원문(`herdr-plugin.toml` + `bash` + `jq`) 기준으로 정정
- `wiki/syntheses/vim-herdr-navigator-architecture-adr.md` (확정 ADR-001~006, C99 ~5.8ms + POSIX `sh` 폴백, Neovim 0.10+ / Classic Vim 하이브리드, `$TMUX` 공존, Herdr Desktop MVP 제외) 작성 및 `vim-herdr-navigator-design-options.md` `superseded` 전환

## [2026-12-10] visualize | 확정 아키텍처 Excalidraw 다이어그램 갱신
- `wiki/visuals/vim-herdr-architecture-options.excalidraw.md` (36 elements)를 확정 C99 + 하이브리드 Vim/Neovim 구조로 재생성 및 스키마 검증 통과


## [2026-12-10] update | 설계서 비판적 리뷰 보완 6건 반영
- `vim-herdr-navigator-architecture-adr.md` 보완 반영:
  1. 전 계층(`HERDR_NAV_ZOOM_BEHAVIOR` + Neovim + Classic Vim) `preserve`/`disable`/`unzoom` 3종 일관 지원
  2. `plugin/` 커맨드 상시 등록 + Neovim `setup()`/`VimEnter` 미충돌 폴백 + Classic Vim `plugin/` 매핑 생명주기 확정
  3. `herdr plugin link` (`plugin_action`) 1차 공식 경로 확정 (`type = "shell"` 대안 병행)
  4. C99 상태 머신 JSON 파서 + POSIX `awk` 토크나이저 경로 한정 파싱 (`cmdline`/`cwd` 오탐 차단) + `argv0` basename 정규화 + `any` 매칭 명문화
  5. 소켓 실패 시 stale-safe CLI 자동 폴백 + 동일 에러 세션당 1회 `vim.notify(WARN)` 디바운스 + `:checkhealth` 상세 보존
  6. `disable_in_floating_window` + `ignore_filetypes` / `ignore_buftypes` 특수 창 예외 보호 추가


## [2026-12-10] update | 설계서 2차 심층 리뷰 보완 5건 반영
- `vim-herdr-navigator-architecture-adr.md` 보완 반영:
  1. Classic Vim 3단 최소응답+보장 계층 확정: `ch_open('unix:...', {'mode': 'nl'})` (~0.5ms, Vim 9.1 `channel.txt` 원문 확인) → `bin/herdr-nav --focus-only` (~5.8ms) → stale-safe `herdr` CLI 폴백
  2. `make` 0.3초 공식 빌드 단계 명시 + `:checkhealth` 미빌드 진단 (래퍼 셸 5ms 오버헤드 0ms 유지)
  3. `save_on_switch` 특수/무명/읽기전용 버퍼 필터 + `pcall` + 실제 전환 성공(`changed == true`) 직후 `vim.schedule` 저장
  4. `vim.uv` fast-event loop 내 `vim.schedule()` 의무화(`E5560` 방지) 및 `vim.v.count1` 지원
  5. C99 경계 안전 규약: `sun_path` 104B 길이 검증, 잘못된 `HERDR_NAV_PASSTHROUGH_RE` 격리, `pane_id: null` 응답 회수


## [2026-12-10] update | 설계서 3차 Red-Team 리뷰 보완 5건 반영
- `vim-herdr-navigator-architecture-adr.md` 보완 반영:
  1. `lazy.nvim` (`build = "make"`) + `herdr plugin link` 공식 경로 고정 (`herdr plugin install` 단독 설치 미지원 명시)
  2. 중첩 멀티플렉서 우선순위 옵션 `mux_priority = "herdr_first" | "tmux_first"` 추가
  3. C99 소켓 실패 폴백을 `execvp("herdr")`에서 `bin/herdr-nav.sh` `execv` 위임으로 정정 (전체 계약 보존)
  4. Neovim CLI 폴백에서도 `zoom_behavior` 및 `result.focus.changed == true` 기반 `save_on_switch` 일관성 명시
  5. Protocol 22 `ResponseResult` 원문 검증표(`pane.send_keys` → `"ok"`) 및 Classic Vim `g:herdr_navigator_*` 변수 매핑표 추가


## [2026-12-10] update | 설계서 4차 교차 검증 계약 정합성 보완 3건 및 5차 최종 수렴
- `vim-herdr-navigator-architecture-adr.md` 보완 반영:
  1. `--focus-only` stdout JSON 출력 계약(`changed` 필드 호환) 명시로 폴백 시 `save_on_switch` 정합성 확보
  2. C99 `execv` 폴백 경로 해석(`_NSGetExecutablePath` / `/proc/self/exe` / `HERDR_PLUGIN_ROOT`) 및 ADR-003↔3.4절 Neovim 3단 계층·`tests/test_nvim.lua` 파일명 통일
  3. 하위 Herdr 버전의 `pane.layout`/`pane.zoom` 미지원 시 `preserve` 안전 폴백 및 Classic Vim floating 주석 명시
- 5차 최종 검증 결과 잔여 설계 결함/모순 0건 수렴 확인


## [2026-12-10] update | 설계서 6차 구현 드라이런 리뷰 보완 5건 반영 및 7차 최종 검증
- 로컬 Vim 9.1 `ch_open('unix:...', {'mode': 'nl'})` Unix Socket 실측 성공 (`E902` `silent!` 래핑 + `close_cb` 조기종료 폴백 규약 확정)
- `vim-herdr-navigator-architecture-adr.md` 보완 반영:
  1. Classic Vim `silent! ch_open` + `close_cb` + `ch_close()` 누수 방지 규약 명시
  2. `ignore_filetypes` / `ignore_buftypes`를 `expr = true` 원키 패스스루(passthrough)로 명확화
  3. `terminal_mode = true`에서 `changed == false`/`zoom disable` 시 원래 터미널 창이면 `startinsert` 자동 복귀
  4. `bin/herdr-nav.sh` BSD `awk` 호환 문자 단위 파싱 및 잘못된 `HERDR_NAV_PASSTHROUGH_RE` 사전 격리 추가
  5. `mux/herdr_tui.lua` 및 Vim channel 경로에 빠른 연타 In-flight 단일 요청 가드 추가
- 7차 최종 검증 패스: 구현 차단 결함·계약 불일치 0건 수렴 확인


## [2026-12-10] update | 설계서 8차 보안·이식성·드리프트 감사 보완 3건 및 9차 최종 수렴
- `vim-herdr-navigator-architecture-adr.md` 보완: C99 `SIGPIPE` 무시(`signal(SIGPIPE, SIG_IGN)`), Linux/macOS `-std=c99` feature macro(`_POSIX_C_SOURCE 200809L`, `_DARWIN_C_SOURCE`), `expr = true` + `remap = false` + `<Cmd>` count 보존 및 `from_terminal = true` 매핑 규약 추가
- `overview.md` 및 `vim-herdr-architecture-options.excalidraw.md`의 Classic Vim 구식 표기(`job_start CLI`)를 최신 3단 최소응답 계층(`ch_open('unix:...') ~0.5ms`)으로 동기화
- 9차 최종 감사: 설계서·위키·다이어그램 전 영역 잔여 결함/드리프트 0건 수렴


## [2026-12-11] update | Phase 1 MVP 구현 완료 및 격리 Herdr E2E 통과
- 구현 완료: C99 Unix Socket 라우터(`native/herdr_nav.c`), POSIX `sh` 폴백(`bin/herdr-nav.sh`), Neovim 0.10+ Lua 플러그인(`lua/herdr_navigator/*`), Classic Vim 3단 백엔드(`plugin/`, `autoload/`), `README.md`, `doc/herdr-navigator.txt`
- 검증 완료: `make test` 52/52 (Ubuntu+macOS CI) + `make test-e2e` 실제 `herdr 0.9.5` · `herdr plugin link` · `nvim` 2-split 왕복 · 줌 제어 8/8 전체 통과


## [2026-12-16] update | Phase 2 기능 확장 완료 (P1-1, P1-2, P1-3)
- P1-1 (#21 / PR #22): 커스텀 `keymaps` + `:HerdrNavigatorConfig` 자동 연동(TOML v1.0.0 이스케이프·POSIX 쿼팅) 및 `at_edge = "wrap"` 전 계층 구현 (4라운드 독립 리뷰 수렴)
- P1-2 (#23 / PR #24): `pane.resize` & `pane.swap` 전 계층 구현 (`herdr-plugin.toml` 12종 액션, `bufhidden`/`winfixbuf`/`cmdwin`/`BufWinLeave` 보호, 정확 10진 `--amount` 문법, 3라운드 독립 리뷰 수렴)
- P1-3 (#25 / PR #26): Herdr Desktop (`$HC_TERMINAL_ID` / `herdr-app 0.1.21` 실측 명령 `pane.go`, `pane.resize --px`, `pane.swap`) 비동기 어댑터(Neovim + Classic Vim) 및 `:checkhealth` 진단 구현
- `vim-herdr-navigator-architecture-adr.md`, `overview.md` Phase 2 상태 동기화


## [2026-12-18] update | Herdr Desktop 양방향 패리티 번들 모드 및 자동 설치 스크립트 추가 (#29)
- 번들 모드 추가: `herdr-desktop/mods/vim-nav/` (양방향 `Ctrl+h/j/k/l`·커스텀 키·리사이즈/스왑·패스스루 라우팅) 및 `herdr-desktop/mods/tmux-prefix/` (`Ctrl+a` prefix 분할·줌·리사이즈·연속 리사이즈 모드·탭 HUD)
- 자동 설치/제거 스크립트 `bin/herdr-desktop-setup.sh` 및 `Makefile` 타깃(`install-desktop`, `install-desktop-prefix`, `uninstall-desktop`) 추가 (`--dry-run`, `--with-prefix`, `--uninstall`, `keys.json` 백업, shipped 레이아웃 보호, 멱등성)
- `:HerdrNavigatorConfig`, `README.md`, `doc/herdr-navigator.txt`, `AGENTS.md` 및 `tests/test_desktop_setup.sh` 동기화
