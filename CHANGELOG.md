# Changelog

`vim-herdr-navigator` 주요 변경 이력.  
버전 번호는 [Semantic Versioning](https://semver.org/) 기준을 따름.

---

## [0.2.0] - 2026-12-17

### Added
- **Herdr Desktop 어댑터** (`$HC_TERMINAL_ID` / `herdr-app` 비동기 연동, `#25`, `#26`)
  - Neovim(`lua/herdr_navigator/mux/herdr_desktop.lua`) 및 Classic Vim(`autoload/herdr_navigator.vim`)에서 `herdr-app do pane.go`, `pane.resize --px`, `pane.swap` 지원
  - `herdr_desktop_resize_px` (`1..2000`, 기본 `40`) 옵션 및 `HERDR_APP_BIN_PATH` stale 바이너리 방어
  - `:checkhealth herdr_navigator` TUI/Desktop 독립 진단 및 `:HerdrNavigatorConfig` Desktop 안내 추가
- **원활한 리사이즈·스왑 통합** (`pane.resize`, `pane.swap`, `#23`, `#24`)
  - 내부 split 우선 처리 후 Herdr TUI(3단계 백엔드) · Herdr Desktop · `$TMUX`(`resize-pane`/`swap-pane`) 경계 연동
  - Opt-in `resize_keymaps`/`swap_keymaps`, `resize_step`, `herdr_resize_amount`, `:HerdrResize*` / `:HerdrSwap*` 커맨드
  - C99 / POSIX `sh` 라우터 `--action <focus|resize|swap>` 및 RFC 8259·로케일 독립 `--amount` 검증
  - `herdr-plugin.toml` `plugin_action` 12종(nav 4 + resize 4 + swap 4) 등록
- **커스텀 키맵 및 에지 순환(`at_edge`)** (`#21`, `#22`)
  - 방향별 커스텀 `keymaps` 및 개별 비활성화(`false`/`""`/`0`), `:HerdrNavigatorConfig` TOML/shell 스니펫 자동 동기화
  - `at_edge = "stop" | "wrap"` 지원 (내부 split 및 Herdr TUI 전 계층 대칭 지원)
- **CI·메모리 안전성·릴리스 자동화 및 협업 가이드** (`#13`, `#14`, `#17`, `#18`)
  - Ubuntu(Neovim `stable`, `v0.10.0`) · macOS(Neovim `stable`) CI 매트릭스, `luacheck`, `shellcheck`(`REQUIRE_SHELLCHECK=1`), `make test-asan`(ASan+UBSan), `make test-sh-mode`
  - `.github/workflows/release.yml` SemVer 태그 검증·`VERSION` SSOT 체크·소스 아카이브/`SHA256SUMS.txt` 자동 발행
  - `AGENTS.md` 및 `CLAUDE.md` 심볼릭 링크 추가

### Fixed
- **P0 안정성·계약 보강** (`#15`, `#16`)
  - Classic Vim 비동기 소켓 타임아웃 및 `s:run_cli_cmd` 3000ms 잡 타임아웃, Tier 3 CLI `zoom_behavior` 일관 적용
  - Neovim `VeryLazy` 매핑 회수 및 `VERSION` SSOT 검증 도입
- **보안·파서 대칭성 및 에지 케이스 하드닝** (`#19`, `#20`, `#22`, `#24`, `#26`)
  - C99 스택 프레임 경량화(`-Wframe-larger-than=8192`), `\uXXXX`/64KB 초과/서버 hang 폴백 안정화
  - POSIX `sh` `awk` JSON 파서의 `\u00XX`, `\b`/`\f`, `ENVIRON` 정규식 백슬래시 처리 C99 대칭 확보
  - 내부 split 스왑 시 `bufhidden=wipe` / `nofile` / `nohidden` / `winfixbuf` / floating / `cmdwin` / `BufWinLeave` 보호 및 롤백
  - Herdr Desktop exit-0 JSON 에러(`ok=false`/`error`) 및 멀티라인/CRLF 응답 파싱 방어

---

## [0.1.1] - 2026-12-11

### Fixed
- LazyVim 등 배포판의 `VeryLazy` 이후 `<C-h/j/k/l>` 기본 매핑 덮어쓰기 회수 (`#11`, `#12`)
- `plugin_root()` 경로 계산 정확도 수정 (`#11`, `#12`)

---

## [0.1.0] - 2026-12-11

### Added
- Phase 1 MVP 초기 릴리스 (`#1` ~ `#10`)
  - 외부 의존성 0 단일 C99 Unix Socket 라우터(`native/herdr_nav.c`) 및 `jq` 무의존 POSIX `sh` 폴백(`bin/herdr-nav.sh`)
  - Neovim 0.10+ (`vim.uv.new_pipe`) 및 Classic Vim 8+/9+ (`ch_open('unix:...')`) 3단계 백엔드
  - `$TMUX` 공존 폴백, `zoom_behavior`(`preserve`/`disable`/`unzoom`), `save_on_switch`, Floating/passthrough/terminal 가드
  - `:checkhealth herdr_navigator`, `:HerdrNavigatorConfig`, `:help herdr-navigator`, 격리 Herdr E2E 테스트

[0.2.0]: https://github.com/gdtknight/vim-herdr-navigator/compare/v0.1.1...v0.2.0
[0.1.1]: https://github.com/gdtknight/vim-herdr-navigator/compare/v0.1.0...v0.1.1
[0.1.0]: https://github.com/gdtknight/vim-herdr-navigator/releases/tag/v0.1.0
