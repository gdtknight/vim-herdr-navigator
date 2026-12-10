---
id: neovim-lua-plugin-architecture
type: concept
aliases:
  - "Neovim Lua 플러그인 아키텍처"
  - "Plugin Layer Design"
tags:
  - concept
  - neovim
  - lua
  - architecture
created: 2026-12-10
updated: 2026-12-10
sources:
  - "[[src-multiplexer-nav-patterns]]"
  - "[[src-vim-tmux-navigator]]"
  - "[[src-herdr-cli-skill]]"
status: active
---

# Neovim Lua 플러그인 아키텍처 (`vim-herdr-navigator`)

Neovim(Lua) 중심으로 깔끔한 모듈 경계와 테스트 가능성(Unit + Integration)을 확보하기 위한 내부 계층 설계 초안.

---

## 권장 모듈 계층 (`lua/herdr_navigator/`)

```text
lua/herdr_navigator/
├── init.lua          # 공개 API: setup(opts), navigate(dir), left/down/up/right/previous
├── config.lua        # 기본 옵션, 스키마 검증, 기본 키매핑 등록
├── navigator.lua     # Core 창 이동 로직 (wincmd, 에지 판별, floating/save_on_switch 정책)
├── herdr/
│   ├── env.lua       # HERDR_ENV, HERDR_SOCKET_PATH, HERDR_PANE_ID, HERDR_BIN_PATH 감지
│   ├── socket.lua    # vim.uv.new_pipe 기반 NDJSON 직결 클라이언트 (Protocol 22)
│   └── cli.lua       # vim.system 기반 `herdr pane ...` 폴백/대안 클라이언트
└── marker.lua        # (선택) PID 마커 파일 또는 pane.report_metadata 수명주기 훅
```

---

## 핵심 설계 원칙

1. **전송 계층 추상화 (Transport Interface)**:
   - `navigator.lua`는 `backend.focus(dir)`, `backend.is_zoomed()`, `backend.edges()` 같은 얇은 인터페이스에만 의존.
   - `socket.lua`(주력, 초저지연)와 `cli.lua`(폴백/Windows 호환)를 교체 가능하게 분리.
   - 단위 테스트 시 Mock Backend 주입만으로 전체 이동·에지·줌 로직 검증 가능.
2. **비동기·논블로킹 우선**:
   - 외부 Herdr 포커스 이동(`pane.focus_direction`)은 UI 블로킹 방지를 위해 비동기 호출(`vim.uv` 또는 `vim.system`) 기본 채택.
   - 단, `disable_when_zoomed`처럼 이동 전 상태 확인이 필요한 경우 짧은 타임아웃(예: 50~100ms) 보호 장치 필수.
3. **Zero-Overhead 비-Herdr 환경**:
   - `vim.env.HERDR_ENV ~= "1"`일 때는 순수 Neovim `wincmd`만 실행하고 소켓/CLI/마커 로직 완전 비활성화.
4. **Neovim 표준 플러그인 규약**:
   - `lazy.nvim` 지연 로딩 친화적 구조 (`cmd = { "HerdrNavigateLeft", ... }`, `keys = { "<C-h>", ... }`).
   - `:checkhealth herdr_navigator` (`lua/herdr_navigator/health.lua`) 제공: `HERDR_ENV`, `HERDR_SOCKET_PATH` 연결, `herdr` 버전/Protocol 22 호환성, `config.toml` 키바인딩 점검.

---

## 연관 문서
- [[neovim]]
- [[smart-splits-nvim]]
- [[herdr-ipc-and-routing]]
- [[edge-and-zoom-semantics]]
- [[vim-herdr-navigator-design-options]]
