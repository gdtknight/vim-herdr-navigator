---
id: nvim-detection-strategies
type: concept
aliases:
  - "Neovim 활성 판별 전략"
  - "is_vim Detection"
tags:
  - concept
  - detection
  - process-info
  - marker-file
created: 2026-12-10
updated: 2026-12-10
sources:
  - "[[src-herdr-api-schema-v22]]"
  - "[[src-vim-tmux-navigator]]"
  - "[[src-multiplexer-nav-patterns]]"
status: active
---

# Neovim 활성 판별 전략 (Detection Strategies)

Herdr가 `Ctrl+h/j/k/l` 입력을 가로챘을 때 현재 포커스된 pane이 Neovim 인스턴스인지 판별하는 3가지 기술적 대안과 트레이드오프.

---

## 전략 비교

| 전략 | 메커니즘 | 장점 | 단점 · 리스크 |
| :--- | :--- | :--- | :--- |
| **A. `pane.process_info` API 조회** | Herdr Socket API `pane.process_info`의 `foreground_processes[].name` / `argv0` 정규식 매칭 (`n?vim`) | • Herdr 서버 공식 API (Protocol 22)<br>• `SIGKILL`·크래시·`Ctrl+Z` suspend 시 stale 상태 없음<br>• Neovim 측 추가 훅 불필요<br>• 원격 세션(`--remote`)에서도 서버가 직접 판별 | • 매 키 입력마다 소켓 조회 1회 추가<br>• SSH 내부에서 원격 실행된 `nvim`은 로컬 `foreground_processes`에 `ssh`로만 노출 |
| **B. PID 마커 파일 (`XDG_CACHE_HOME`)** | Neovim `VimEnter`/`VimResume` 시 `$XDG_CACHE_HOME/herdr/nvim-panes/<pane_id>`에 PID 기록, `VimLeave`/`VimSuspend` 시 삭제 | • 로컬 파일 `stat` + `kill -0`만으로 극저지연 판별<br>• 커스텀 바이너리명/래퍼에 무관하게 정확 | • 비정상 종료 시 stale 파일 정리 로직 필요<br>• `:terminal` 포그라운드 전환 시 `nvim` 자체가 유지되므로 별도 처리 필요<br>• 원격 호스트 간 파일시스템 비공유 |
| **C. `pane.report_metadata` 토큰** | Neovim `autocmd`에서 `pane.report_metadata`로 커스텀 토큰(예: `nvim=1`) 등록·해제 | • Herdr 서버 메모리 상태에 저장되어 원격 세션과 동기화 가능<br>• 로컬 파일 I/O 불필요 | • 여전히 조회 시 API 호출 필요 (`pane.get` / `pane.current`)<br>• Neovim 강제 종료 시 TTL(`ttl_ms`) 또는 하트비트 설계 필요 |

---

## 핵심 설계 판단 포인트

1. **로컬 기준 1차 후보**:
   - **직접 Unix Socket 클라이언트(Rust/경량 바이너리 또는 Lua/Python)**가 `pane.process_info`를 호출하면 소켓 왕복 1~2ms 내 판별 가능 → 별도 마커 파일 관리 없이 가장 깨끗한 단일 진실 원천(SSOT).
2. **셸 스크립트(`type = "shell"`) 라우터 사용 시**:
   - 매 키 입력마다 `herdr pane process-info` CLI를 서브프로세스로 띄우면 지연시간이 체감될 수 있음 → 이 경우 마커 파일(전략 B) 또는 초경량 소켓 헬퍼 바이너리(전략 A + 직접 소켓)가 유리.
3. **SSH 내부 원격 Neovim 특수 케이스**:
   - 로컬 Herdr pane 안에서 `ssh` 접속 후 원격 `nvim` 실행 시 `pane.process_info`는 `ssh`로 보임. 원격 Neovim 지원 요구 여부에 따라 전략 선택 달라짐.

---

## 연관 문서
- [[herdr]]
- [[herdr-community-nav-plugins]]
- [[bidirectional-navigation-handshake]]
- [[herdr-ipc-and-routing]]
- [[vim-herdr-navigator-design-options]]
