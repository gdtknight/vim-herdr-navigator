---
id: herdr-ipc-and-routing
type: concept
aliases:
  - "Herdr IPC 및 키 라우팅"
  - "Herdr Socket Protocol & Key Routing"
tags:
  - concept
  - ipc
  - socket
  - routing
  - herdr
created: 2026-12-10
updated: 2026-12-10
sources:
  - "[[src-herdr-default-config]]"
  - "[[src-herdr-api-schema-v22]]"
  - "[[src-herdr-cli-subcommands]]"
  - "[[src-herdr-cli-skill]]"
  - "[[src-experiment-herdr-095-probe]]"
status: active
---

# Herdr IPC 통신 및 키 라우팅 (IPC & Key Routing)

`vim-herdr-navigator`는 두 방향의 통신 경로를 보유:
1. **Herdr → 라우터(외부 인터셉트 경로)**: `config.toml`의 `[[keys.command]]`로 `Ctrl+h/j/k/l` 가로채기.
2. **Neovim → Herdr(내부 에지 위임 경로)**: Neovim 플러그인이 Herdr 서버에 `pane.focus_direction` 요청.

---

## 1. 외부 키 인터셉트 경로 (`config.toml`)

Herdr의 기본 `focus_pane_*` 키바인딩은 조건 분기를 지원하지 않으므로 `[[keys.command]]` 활용 필수.

### 옵션 A: `type = "shell"` (경량 헬퍼 스크립트/바이너리 호출)
```toml
[[keys.command]]
key = "ctrl+h"
type = "shell"
command = "<router-helper> left"
```
- **특징**: 백그라운드 detached 실행. 별도 Herdr 플러그인 설치 절차 없이 `config.toml` 스니펫만으로 적용 가능.
- **환경변수 주입 (실측 확인, [[src-experiment-herdr-095-probe]])**: `HERDR_ACTIVE_PANE_ID`, `HERDR_ACTIVE_TAB_ID`, `HERDR_ACTIVE_WORKSPACE_ID`, `HERDR_SOCKET_PATH`, `HERDR_BIN_PATH`가 자동 주입되므로 `pane.current` 추가 조회 불필요.
- **주의**: 매 키 입력마다 프로세스 생성 발생 → 셸 스크립트 내 다중 `herdr` CLI 호출 대비 경량 소켓 헬퍼 사용 시 지연시간 대폭 절감 가능.

### 옵션 B: `type = "plugin_action"` (Herdr 공식 플러그인 패키지)
```toml
[[keys.command]]
key = "ctrl+h"
type = "plugin_action"
command = "vim-herdr-navigator.navigate_left"
```
- **특징**: `herdr-plugin.toml` 매니페스트 기반 패키징·배포 가능.
- **주의**: Herdr 플러그인 생명주기 및 실행 오버헤드 실측 확인 필요 (로컬 `herdr 0.9.5` 기준 플러그인 실행 방식 검증 과제).

---

## 2. 통신 전송 계층 (Transport): Direct Socket vs CLI

| 비교 항목 | Direct NDJSON Socket (`HERDR_SOCKET_PATH`) | `herdr` CLI (`HERDR_BIN_PATH`) |
| :--- | :--- | :--- |
| **프로토콜** | Unix Domain Socket / Named Pipe + 줄바꿈 구분 JSON (`{"id","method","params"}\n`) | `herdr pane focus --direction left --current` |
| **지연시간 (macOS 20회 실측)** | **1회 0.47~0.51ms**, **2회 0.72ms** (max 0.99ms, 스파이크 없음) | **1회 6.22~6.40ms** (초기 콜드 스파이크 118ms), **2회 합계 ~12.6ms** |
| **연결 수명주기 (실측 확정)** | **요청 1건당 1연결** (서버가 1회 응답 후 소켓 종료; 재사용 시 `BrokenPipeError`) | 매 명령마다 CLI 프로세스 기동 + 소켓 연결 |
| **호환성·안정성** | Protocol 22 스키마 변경 시 클라이언트 갱신 필요, Windows Named Pipe 분기 필요 | `herdr` 바이너리가 버전/플랫폼/원격 전달 자동 추상화 |
| **구현 난이도** | 중간 (JSON 파싱·소켓 프레이밍·에러 처리 직접 작성) | 매우 낮음 |

---

## 3. Protocol 22 핵심 페이로드 예시

### `pane.process_info` 요청·응답 (Tagged Enum 래퍼 확인)
```json
{"id":"1","method":"pane.process_info","params":{"pane_id":"w1:p2"}}
```
- 응답: `{"id":"1","result":{"type":"pane_process_info","process_info":{"pane_id":"w1:p2","foreground_processes":[{"name":"nvim","argv0":"nvim",...}]}}}`
- 참고: 요청 1건마다 새 소켓 연결을 맺고 1줄 송신 → 1줄 수신 후 종료.

### `pane.focus_direction` 요청
```json
{"id":"2","method":"pane.focus_direction","params":{"direction":"left","pane_id":"w1:p1"}}
```

### `pane.send_keys` 요청
```json
{"id":"3","method":"pane.send_keys","params":{"pane_id":"w1:p1","keys":["ctrl+h"]}}
```

---

## 연관 문서
- [[herdr]]
- [[src-herdr-api-schema-v22]]
- [[bidirectional-navigation-handshake]]
- [[nvim-detection-strategies]]
- [[neovim-lua-plugin-architecture]]
- [[vim-herdr-navigator-design-options]]
