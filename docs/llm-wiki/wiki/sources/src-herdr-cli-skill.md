---
id: src-herdr-cli-skill
type: source
raw_source: "raw/herdr-cli-skill.md"
aliases:
  - "Herdr 0.9.5 Agent Skill"
tags:
  - source
  - herdr
  - cli
  - env
created: 2026-12-10
updated: 2026-12-10
sources: []
status: active
---

# Source: Herdr 0.9.5 Built-in Agent Skill (`herdr --skill`)

- **원본 파일**: `raw/herdr-cli-skill.md` (`herdr 0.9.5 --skill` 추출)
- **목적**: Herdr 내부 실행 프로세스가 현재 세션·pane을 안전하게 식별하고 제어하기 위한 공식 계약

---

## 핵심 발췌

### 1. Herdr 환경 감지 및 호출자 컨텍스트
- 관리되는 모든 pane에 아래 환경변수 자동 주입:
  - `HERDR_ENV=1`: Herdr 관리 pane 내부 실행 여부 판별의 1차 기준.
  - `HERDR_WORKSPACE_ID`: 현재 워크스페이스 ID (예: `w1`).
  - `HERDR_TAB_ID`: 현재 탭 ID (예: `w1:t1`).
  - `HERDR_PANE_ID`: 현재 pane ID (예: `w1:p1`).
- ID 정책:
  - 불투명(opaque) 안정 핸들 사용, 닫힌 tab/pane ID 재사용 금지.
  - 다른 워크스페이스로 `pane move` 시 새 `pane_id` 부여 (이동된 프로세스 상속 컨텍스트만 구 ID 임시 해석).

### 2. `--current` 타겟팅 원칙
- 호출자 pane 기준 동작 시 반드시 `--current` 플래그 또는 명시적 `$HERDR_PANE_ID` 전달 권장.
- 타겟 생략 시 UI 포커스 pane(다른 클라이언트 또는 사용자 포커스)에 작용할 위험 존재.

### 3. CLI 에러·종료 코드 및 프로토콜 주의사항
- 대부분의 제어 명령은 JSON 출력 반환.
- 에러 규약:
  - 서버 에러: `stderr` JSON 출력 + 종료 코드 `1`.
  - CLI 문법 에러: 종료 코드 `2`.
- 원격(`--machine`, `--remote`) 환경:
  - ID는 단일 서버 스코프 한정.
  - 클라이언트-서버 버전 불일치 시 `herdr status` 확인 필요.

---

## 연관 위키 페이지
- [[herdr]]
- [[herdr-ipc-and-routing]]
- [[neovim-lua-plugin-architecture]]
