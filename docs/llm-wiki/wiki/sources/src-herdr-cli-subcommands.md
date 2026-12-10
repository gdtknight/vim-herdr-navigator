---
id: src-herdr-cli-subcommands
type: source
raw_source: "raw/herdr-cli-subcommands.txt"
aliases:
  - "Herdr 0.9.5 CLI Subcommands"
tags:
  - source
  - herdr
  - cli
created: 2026-12-10
updated: 2026-12-10
sources: []
status: active
---

# Source: Herdr 0.9.5 CLI Subcommands (`pane`, `api`, `config`)

- **원본 파일**: `raw/herdr-cli-subcommands.txt` (`herdr 0.9.5` 각 그룹 도움말 추출)

---

## 핵심 발췌

### 1. Pane 제어 CLI (`herdr pane`)
- **방향 이동**: `herdr pane focus --direction left|right|up|down [--pane ID|--current]`
- **프로세스 조회**: `herdr pane process-info [--pane ID|--current]`
- **경계·이웃 조회**:
  - `herdr pane edges [--pane ID|--current]`
  - `herdr pane neighbor --direction left|right|up|down [--pane ID|--current]`
  - `herdr pane layout [--pane ID|--current]`
  - `herdr pane current [--pane ID|--current]`
- **키 전달**: `herdr pane send-keys <pane_id> <key> [key ...]`
- **줌·리사이즈·스왑**:
  - `herdr pane zoom [<pane_id>|--pane ID|--current] [--toggle|--on|--off]`
  - `herdr pane resize --direction left|right|up|down [--amount FLOAT] [--pane ID|--current]`
  - `herdr pane swap --direction left|right|up|down [--pane ID|--current]`
- **메타데이터**: `herdr pane report-metadata <pane_id> --source ID --token NAME=VALUE`

### 2. 설정 검증 및 API 검사 CLI
- `herdr config check`: `config.toml` 문법 및 키바인딩 유효성 진단.
- `herdr server reload-config`: 실행 중 서버에 `config.toml` 즉시 반영.
- `herdr api snapshot`: 런타임 전체 상태 JSON 스냅샷 출력.
- `herdr api schema [--json | --output PATH]`: 바이너리 내장 프로토콜 스키마 추출.

---

## 연관 위키 페이지
- [[herdr]]
- [[herdr-ipc-and-routing]]
- [[src-herdr-api-schema-v22]]
