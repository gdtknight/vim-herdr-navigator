---
id: src-herdr-default-config
type: source
raw_source: "raw/herdr-default-config.toml"
aliases:
  - "Herdr 0.9.5 Default Config"
tags:
  - source
  - herdr
  - config
  - keybindings
created: 2026-12-10
updated: 2026-12-10
sources: []
status: active
---

# Source: Herdr 0.9.5 Default Configuration (`config.toml`)

- **원본 파일**: `raw/herdr-default-config.toml` (`herdr 0.9.5 --default-config` 추출)
- **설정 경로**: `~/.config/herdr/config.toml` (`HERDR_CONFIG_PATH`로 경로 재정의 가능)

---

## 핵심 발췌

### 1. `[keys]` 키바인딩 체계
- **Prefix 기본값**: `prefix = "ctrl+b"` (`f12`, `esc`, `-` 등 변경 가능).
- **문법 구분**:
  - Prefix 기반: `"prefix+h"` 형태.
  - 직접 단축키(direct terminal-mode shortcut): `"ctrl+h"`, `"ctrl+alt+n"` 등 prefix 없이 직접 바인딩 가능.
  - 신뢰도 높은 직접 바인딩: `ctrl+letter`, function key, 명시적 modifier 조합 (`alt+...`, `cmd/super`는 호스트 터미널 의존).
- **기본 Pane 이동·레이아웃 키**:
  - `focus_pane_left = "prefix+h"`
  - `focus_pane_down = "prefix+j"`
  - `focus_pane_up = "prefix+k"`
  - `focus_pane_right = "prefix+l"`
  - `cycle_pane_next = "prefix+tab"`, `cycle_pane_previous = "prefix+shift+tab"`
  - `last_pane = ""` (기본 미바인딩, 전역 직전 pane 왕복 용도)
  - `zoom = "prefix+z"`, `resize_mode = "prefix+r"`, `resize_pane_{left,down,up,right} = ""`
- **Navigate 모드**: `navigate_pane_{left,down,up,right} = "h"|"j"|"k"|"l"` (`focus_pane_*`와 독립).

### 2. `[[keys.command]]` 커스텀 명령 바인딩
- 동일한 키 문법으로 외부 실행 액션 매핑 가능.
- 지원 `type`:
  - `"shell"`: 백그라운드 detached 실행.
  - `"pane"`: 임시 pane 실행 후 종료 시 자동 닫힘.
  - `"popup"`: 탭 레이아웃 변경 없이 세션 모달 터미널 실행.
  - `"plugin_action"`: 설치된 Herdr 플러그인 액션 호출 (공식 문서 확인).
- **제약 확인**: 기본 `focus_pane_*` 설정에는 tmux의 `if-shell` 같은 내장 조건부 포워딩 구문 미존재. 조건부 키 라우팅은 `[[keys.command]]` (`shell` 또는 `plugin_action`) 기반 구현 필요.

### 3. 기타 설계 연관 설정
- `[remote].manage_ssh_config = true`: `herdr --remote` 연결 시 SSH control socket 재사용.
- `[experimental].allow_nested = false`: 중첩 Herdr 실행 제어.
- `[experimental].switch_ascii_input_source_in_prefix = false`: macOS/Windows IME 입력 시 prefix 모드 ASCII 자동 전환.

---

## 연관 위키 페이지
- [[herdr]]
- [[herdr-ipc-and-routing]]
- [[edge-and-zoom-semantics]]
- [[vim-herdr-navigator-design-options]]
