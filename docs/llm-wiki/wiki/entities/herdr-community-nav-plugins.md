---
id: herdr-community-nav-plugins
type: entity
aliases:
  - "Herdr Community Neovim Navigators"
  - "herdr-nvim-aware"
  - "herdr-splits.nvim"
  - "vim-herdr-navigation"
tags:
  - entity
  - herdr
  - ecosystem
  - reference
created: 2026-12-10
updated: 2026-12-10
sources:
  - "[[src-multiplexer-nav-patterns]]"
  - "[[src-paulbkim-vim-herdr-navigation]]"
status: active
---

# Herdr 커뮤니티 Neovim 내비게이션 구현체

Herdr + Neovim/Vim 조합에서 창 이동·키 포워딩 문제를 선행 해결한 커뮤니티 프로젝트군.

---

## 주요 프로젝트 비교

| 프로젝트 | 실제 구현 방식 | 주요 기능 | 한계 · 차별화 지점 |
| :--- | :--- | :--- | :--- |
| **`paulbkim-dev/vim-herdr-navigation`** *(원문 검증 완료)* | `herdr-plugin.toml` (`plugin_action`) + `bash navigate.sh` + `herdr pane process-info` + `jq`; 에디터는 40줄 스니펫(`editor/nvim.lua`, `editor/vim.vim`) | `Ctrl+h/j/k/l` 이동, stale `HERDR_BIN_PATH` 방어(`navigate.sh`), `$TMUX`/Herdr Desktop 폴백, `HERDR_NAV_PASSTHROUGH_RE` | • 키당 4개 프로세스 스폰(`bash`+`herdr`×2+`jq`, ~25~35ms+)<br>• `jq` 필수 의존<br>• Neovim 측 동기 `vim.fn.system()` 블로킹<br>• Zoom·저장·Floating·Terminal·`:checkhealth` 부재 |
| **`KoalaVim/herdr-nvim-aware`** | Neovim 활성 pane 감지 시 키 포워딩, 비활성 시 Herdr 레이아웃 액션 수행 | 이동 + 분할·닫기·줌·스크롤 통합 | 네비게이션을 넘어 범용 Neovim-aware 키 라우터 지향 |
| **`lmilojevicc/herdr-splits.nvim`** | `smart-splits.nvim` 스타일 이동·리사이즈 통합 | Smart unzoom, wrap-around, non-file 피커 트랩 방지 | 에지·줌·사이드바 UX 완성도 중시 |
| **`bojackduy/nvim-herdr-navigation`** 등 마커 계열 | `$XDG_CACHE_HOME/herdr/nvim-panes/` PID 마커 파일 기반 판별 | `Ctrl+h/j/k/l` 경량 이동 | 비정상 종료(SIGKILL)·원격 세션에서 stale 마커 관리 필요 |

> **출처 대조 기록**: 초기 2차 웹 요약([[src-multiplexer-nav-patterns]])에서 `paulbkim-dev/vim-herdr-navigation`을 마커 파일 계열로 분류했으나, 저장소 원문 직접 확인([[src-paulbkim-vim-herdr-navigation]])을 통해 `herdr pane process-info` + `jq` 기반임이 확정되어 정정 반영.

---

## `vim-herdr-navigator` 설계로 흡수할 실전 교훈

1. `herdr-plugin.toml` (`plugin_action`) + `type = "shell"` 양쪽 지원 (`HERDR_PANE_ID`·`HERDR_ACTIVE_PANE_ID` 공용 처리).
2. `herdr update` 후 stale `HERDR_BIN_PATH` 방어 로직을 라우터와 에디터 CLI 폴백 양쪽에 적용.
3. `$TMUX` 공존 폴백 및 `HERDR_NAV_PASSTHROUGH_RE` (비-Vim TUI 패스스루) 지원.
4. 전달 키를 `ctrl+h/j/k/l`로 하드코딩하지 않고 `--key` 인자로 확장 가능하게 설계.

---

## 연관 문서
- [[src-multiplexer-nav-patterns]]
- [[src-paulbkim-vim-herdr-navigation]]
- [[herdr]]
- [[nvim-detection-strategies]]
- [[herdr-ipc-and-routing]]
- [[vim-herdr-navigator-architecture-adr]]
- [[vim-herdr-navigator-design-options]]
