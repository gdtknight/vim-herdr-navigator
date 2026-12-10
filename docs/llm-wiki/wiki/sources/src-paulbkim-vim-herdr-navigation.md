---
id: src-paulbkim-vim-herdr-navigation
type: source
raw_source: "raw/ref-paulbkim-vim-herdr-navigation.md"
aliases:
  - "paulbkim-dev/vim-herdr-navigation Source Inspection"
tags:
  - source
  - reference
  - benchmark
  - herdr-ecosystem
  - c99
created: 2026-12-10
updated: 2026-12-10
sources: []
status: active
---

# Source: `paulbkim-dev/vim-herdr-navigation` 원문 검증 및 C99 라우터 벤치마크

- **원본 파일**: `raw/ref-paulbkim-vim-herdr-navigation.md`
- **출처**: https://github.com/paulbkim-dev/vim-herdr-navigation (`master`) + 로컬 macOS 런타임 벤치마크

---

## 핵심 발췌

### 1. 원문 정정 (기존 2차 요약과 충돌 해소)
- 기존 `raw/ref-multiplexer-nav-patterns.md`의 웹 요약은 `paulbkim-dev/vim-herdr-navigation`을 PID 마커 파일 방식으로 분류했으나, 실제 원문은 **`herdr-plugin.toml` (`plugin_action`) + `bash navigate.sh` + `herdr pane process-info` + `jq`** 구조임이 확인됨.

### 2. 강점 및 실전 방어 패턴
- `herdr-plugin.toml` (`herdr plugin link`)로 `config.toml`에 절대 경로 없이 `plugin_action` 바인딩 가능.
- `herdr update` 후 stale `HERDR_BIN_PATH` (`.../herdr (deleted)`) 방어(`-x` 검사 후 `PATH` 폴백).
- `$TMUX` 공존 폴백(`TmuxNavigate*`), `HERDR_NAV_PASSTHROUGH_RE` (비-Vim TUI 패스스루), Classic Vim (`editor/vim.vim`) 및 Herdr Desktop (`HC_TERMINAL_ID`) 지원.

### 3. 한계 및 알려진 이슈
- Herdr 측 매 키 입력마다 **4개 프로세스 스폰**(`bash` + `herdr`×2 + `jq`, ~25~35ms+) 및 `jq` 필수 의존.
- Neovim 측 동기식 `vim.fn.system()` 호출(UI 블로킹), `zoom_behavior`/`save_on_switch`/Floating 보호/Terminal 모드/`:checkhealth` 부재.
- Open Issues: 에디터 측 stale `HERDR_BIN_PATH` 미방어(#15), 에러 무시(#17), 임의 키바인딩 미지원(#11).

### 4. 로컬 C99 및 런타임 기동 벤치마크 (macOS)
- `/bin/sh`: `5.11ms` / `nvim -l`: `25.16ms` / `python3`: `39.01ms`.
- 최소 C99 바이너리 (`cc -O2`): 빌드 `306.3ms` (16.8KB), 실행 median `5.10ms` (min `3.48ms`) → Socket 2회(`0.72ms`) 합산 **~5.8ms** (120Hz 1프레임 `8.3ms` 이내).

---

## 연관 위키 페이지
- [[herdr-community-nav-plugins]]
- [[herdr-ipc-and-routing]]
- [[vim-herdr-navigator-architecture-adr]]
- [[vim-herdr-navigator-design-options]]
