# vim-herdr-navigator Wiki Index

도메인: Neovim & Herdr TUI Seamless Pane Navigation Design  
최종 갱신: 2026-12-10  

> 질의 시 `index.md`에서 관련 페이지를 먼저 선별한 뒤 본문을 정독.  
> 인제스트·시각화·역축적 완료 시 이 카탈로그를 즉시 갱신.

---

## Overview

- [[overview|vim-herdr-navigator Wiki Overview]] — 지식 베이스 전체 구조, 핵심 종합 및 설계 진입 허브

---

## Visuals (Excalidraw)

- [[navigation-handshake-flow.excalidraw|Ctrl+h/j/k/l Bidirectional Handshake Flow]] — Herdr 외부 인터셉트 및 Neovim 내부 에지 위임 의사결정 흐름도
- [[vim-herdr-architecture-options.excalidraw|vim-herdr-navigator Finalized Architecture and IPC Layers]] — C99 소켓 라우터·POSIX `sh` 폴백·Neovim/Vim 하이브리드 플러그인 3계층 확정 아키텍처 다이어그램

---

## Sources

- [[src-herdr-default-config|Herdr 0.9.5 Default Configuration]] — `config.toml` `[keys]`, `[[keys.command]]`, 직접 바인딩 및 `[remote]`/`[experimental]` 원문 요약
- [[src-herdr-cli-skill|Herdr 0.9.5 Built-in Agent Skill]] — `HERDR_ENV=1`, ID 체계, `--current` 타겟팅 및 원격·에러 규약 요약
- [[src-herdr-api-schema-v22|Herdr Socket API Schema (Protocol 22)]] — NDJSON Envelope 및 `pane.focus_direction`, `pane.process_info`, `pane.edges`, `pane.send_keys`, `pane.zoom` 스펙
- [[src-herdr-cli-subcommands|Herdr 0.9.5 CLI Subcommands]] — `herdr pane`, `herdr api`, `herdr config`, `herdr integration` 서브커맨드 일람
- [[src-vim-tmux-navigator|christoomey/vim-tmux-navigator Reference]] — tmux `if-shell` + Vim `wincmd` 핸드셰이크 및 검증된 UX 옵션 계약
- [[src-multiplexer-nav-patterns|Multiplexer & Neovim Navigation Patterns]] — `smart-splits.nvim`, `zellij-nav.nvim`, Herdr 커뮤니티 플러그인(`herdr-nvim-aware`, `herdr-splits.nvim`, `vim-herdr-navigation`) 조사 요약
- [[src-experiment-herdr-095-probe|Herdr 0.9.5 격리 런타임 실측 검증 결과]] — `pane.send_keys` 루프 없음, `HERDR_ACTIVE_PANE_ID` 주입, `preserve_zoom` 기본 동작, 요청당 1연결 Socket(0.47~0.72ms) vs CLI(6.22~12.62ms) 실측 원문 요약
- [[src-paulbkim-vim-herdr-navigation|paulbkim-dev/vim-herdr-navigation 원문 검증 및 C99 벤치마크]] — 저장소 원문 대조(마커 파일 오기 정정), 실전 방어 패턴, C99 0.3초 빌드·5.8ms 지연 벤치마크 요약

---

## Concepts

- [[bidirectional-navigation-handshake|양방향 창 이동 핸드셰이크]] — 외부 인터셉트 → 포워딩/이동 → 내부 에지 위임 2단계 프로토콜 및 무한 루프 방지 조건
- [[nvim-detection-strategies|Neovim 활성 판별 전략]] — `pane.process_info` API vs PID 마커 파일 vs `pane.report_metadata` 토큰 비교
- [[herdr-ipc-and-routing|Herdr IPC 통신 및 키 라우팅]] — `[[keys.command]]` (`shell` vs `plugin_action`) 및 Direct NDJSON Socket vs CLI 전송 계층 비교
- [[edge-and-zoom-semantics|경계·줌·특수창 처리 시맨틱]] — 에지 판별, `zoomed` 정책, `save_on_switch`, `<C-\>`, Floating Window 및 Terminal 모드 예외 처리
- [[neovim-lua-plugin-architecture|Neovim Lua 플러그인 아키텍처]] — `lua/herdr_navigator/` 모듈 계층, Transport 추상화, `lazy.nvim` 및 `:checkhealth` 설계 초안

---

## Entities

- [[herdr|Herdr (herdr-tui)]] — Herdr 0.9.5 토폴로지, 환경변수 계약, 키바인딩, Socket API(v22), 플러그인 시스템
- [[neovim|Neovim (nvim)]] — 창 이동·에지 감지 API, `vim.uv.new_pipe` / `vim.system` IPC, autocmd 생명주기 훅
- [[vim-tmux-navigator|christoomey/vim-tmux-navigator]] — 표준 레퍼런스 구조, 계승할 기능 계약, Herdr 이식 시 갭
- [[smart-splits-nvim|mrjones2014/smart-splits.nvim]] — Core/Backend 분리 패턴, Kitty 소켓 원격 제어, 확장성 시사점
- [[herdr-community-nav-plugins|Herdr 커뮤니티 Neovim 내비게이션 구현체]] — `herdr-nvim-aware`, `herdr-splits.nvim`, `vim-herdr-navigation` 접근법 및 트레이드오프

---

## Syntheses

- [[multiplexer-nav-comparison|멀티플렉서별 Neovim 통합 창 이동 비교]] — tmux / Zellij / WezTerm / Kitty / Herdr 아키텍처 종합 비교표
- [[vim-herdr-navigator-architecture-adr|vim-herdr-navigator 확정 ADR 및 상세 설계서]] — ADR-001~006 확정 결정, C99 + `sh` 폴백·Neovim/Vim 하이브리드·`$TMUX` 공존 상세 인터페이스 및 테스트 명세 (구현 SSOT)
- [[vim-herdr-navigator-design-options|vim-herdr-navigator 설계 대안 및 ADR 후보]] — 초기 5대 설계 대안 검토 및 실측 검증 기록 (확정안은 `vim-herdr-navigator-architecture-adr` 참조)
