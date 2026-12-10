---
id: src-herdr-api-schema-v22
type: source
raw_source: "raw/herdr-api-schema.json"
aliases:
  - "Herdr Socket API Schema Protocol 22"
tags:
  - source
  - herdr
  - api
  - socket
  - protocol-22
created: 2026-12-10
updated: 2026-12-10
sources: []
status: active
---

# Source: Herdr Socket API Schema (Protocol 22)

- **원본 파일**: `raw/herdr-api-schema.json` (`herdr 0.9.5 api schema --output` 추출)
- **메타데이터**: `protocol: 22`, `schema_version: 1`, 총 102개 Request Method 정의

---

## 핵심 발췌

### 1. 메시지 Envelope 규격 (NDJSON over Local Socket)
- **Request**: `{"id": "<string>", "method": "<method_name>", "params": { ... }}`
- **Success Response**: `{"id": "<string>", "result": { ... }}`
- **Error Response**: `{"id": "<string>", "error": { ... }}`

### 2. 창 이동·프로세스 판별 핵심 메서드

| Method | Request Params | 핵심 Response 필드 | 설계 활용처 |
| :--- | :--- | :--- | :--- |
| `pane.focus_direction` | `direction: "left"\|"right"\|"up"\|"down"`, `pane_id?: string\|null` | `changed: bool`, `source_pane_id`, `focused_pane_id?`, `reason?: "no_neighbor"`, `layout` | Neovim 에지 도달 시 Herdr 인접 pane 포커스 이동 |
| `pane.process_info` | `pane_id?: string\|null` | `pane_id`, `shell_pid?`, `tty?`, `foreground_process_group_id?`, `foreground_processes[]` (`pid`, `name`, `argv0`, `argv`, `cmdline`, `cwd`) | 활성 pane 포그라운드 프로세스의 Neovim 여부 판별 |
| `pane.edges` | `pane_id?: string\|null` | `pane_id`, `left`, `right`, `up`, `down` (bool), `layout` | 현재 pane의 외곽 경계 여부 및 줌 상태 조회 |
| `pane.neighbor` | `direction`, `pane_id?: string\|null` | `pane_id`, `direction`, `neighbor_pane_id?`, `layout` | 이동 전 인접 pane 존재 여부 사전 확인 |
| `pane.send_keys` | `pane_id: string`, `keys: string[]` | 전송 결과 | Herdr 인터셉트 시 `ctrl+h/j/k/l`을 Neovim pane으로 포워딩 |
| `pane.send_input` | `pane_id: string`, `text?`, `keys?` | 전송 결과 | 텍스트·키 혼합 입력 전달 |
| `pane.zoom` | `mode?: "toggle"\|"on"\|"off"`, `pane_id?` | `changed`, `zoom_changed`, `zoomed`, `reason?`, `layout` | 줌 해제/유지 정책 제어 |
| `pane.resize` | `direction`, `amount?: float`, `pane_id?` | 레이아웃 갱신 결과 | 향후 스마트 리사이즈 확장 |
| `pane.swap` | `direction` 또는 `source_pane`/`target_pane` | 레이아웃 갱신 결과 | 향후 pane 스왑 확장 |
| `pane.current` | `caller_pane_id?: string\|null` | 현재 pane 상세 | 호출자/포커스 pane 식별 |
| `pane.layout` | `pane_id?: string\|null` | `PaneLayoutSnapshot` (`zoomed: bool`, `focused_pane_id`, `panes[]`, `splits[]`) | 전체 탭 레이아웃 및 `zoomed` 상태 판별 |
| `pane.report_metadata` | `pane_id`, `source`, `tokens` (`max 32`) | 메타데이터 반영 | 커스텀 토큰 기반 Neovim 상태 마킹 대안 |

---

## 연관 위키 페이지
- [[herdr]]
- [[herdr-ipc-and-routing]]
- [[nvim-detection-strategies]]
- [[edge-and-zoom-semantics]]
