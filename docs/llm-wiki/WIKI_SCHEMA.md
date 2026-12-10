# vim-herdr-navigator Wiki Schema

**도메인**: Neovim & Herdr TUI Seamless Pane Navigation Design  
**생성일**: 2026-12-10  
**타겟 프로젝트**: `vim-herdr-navigator` (`herdr-tui` + `nvim` 조합 `Ctrl+h/j/k/l` 통합 창 이동 플러그인 및 연동 설정)

---

## 1. 계층 및 수정 규칙

1. **`raw/` (불변 원본 계층)**:
   - 로컬 `herdr` CLI 1차 출력(`--default-config`, `--skill`, `api schema`, 서브커맨드 도움말)과 외부 레퍼런스 아카이브 저장.
   - LLM은 읽기 전용으로만 접근하며 원본 파일 내용 수정·삭제 금지.
   - 신규 버전(`herdr` 업그레이드 등) 반영 시 기존 원본 덮어쓰기 대신 버전 표기 신규 파일 추가 또는 변경 이력 명시.
2. **`wiki/` (LLM 유지보수 지식 계층)**:
   - LLM이 요약(`sources/`), 엔티티(`entities/`), 개념(`concepts/`), 종합(`syntheses/`), 시각화(`visuals/*.excalidraw.md`), 색인(`index.md`), 로그(`log.md`)를 직접 작성·갱신.
   - 기술 문서는 서술형 종결어미(`~했습니다`, `~합니다`, `~입니다`, `~했다`, `~한다`)와 1인칭 표현을 배제한 간결한 명사형·개조식 문장 유지.
   - 모든 기술 주장·메서드명·필드명은 `raw/` 원문 근거 기반 작성(추측 금지).
3. **`WIKI_SCHEMA.md` (운영 규약)**:
   - 설계 진전 및 구현 전환에 맞춰 사용자·LLM이 함께 개정.

---

## 2. 파일·링크·시각화 규칙

- 파일명은 소문자 kebab-case 사용 (`예: bidirectional-navigation-handshake.md`).
- 파일명 충돌 방지:
  - `wiki/sources/` 문서는 `raw/` 파일명과 충돌하지 않도록 `src-` 접두사 부여 (`예: src-herdr-api-schema-v22.md`).
  - 모든 위키 페이지의 파일명(stem)은 볼트 전역에서 고유 유지.
- 모든 콘텐츠 페이지 상단에 YAML Frontmatter(`id`, `type`, `aliases`, `tags`, `created`, `updated`, `sources`, `status`) 필수 기재.
  - `type: source` 페이지는 `raw_source: "raw/<filename>"` 필드 필수 추가.
  - 모순·미검증 가설이 있는 페이지는 `status: needs-review` 표기.
- 위키 내부 연결은 `[[wikilink]]` 사용 (필요 시 경로 포함 `[[concepts/name]]`).
- 구조·흐름·비교 시각화 시 `wiki/visuals/<slug>.excalidraw.md` 생성 후 본문에 `![[<slug>.excalidraw]]` 임베드.
- `.excalidraw.md`는 `excalidraw_gen.py`로 생성·검증하며 Prettier 등 범용 포매터 적용 금지.

---

## 3. 도메인 특화 분류 기준

- **`wiki/sources/`**: `raw/` 원본 1건당 1개 요약 페이지. 버전·프로토콜 번호·핵심 스펙 발췌 중심.
- **`wiki/entities/`**: 구체적 소프트웨어·도구·플러그인(`herdr`, `neovim`, `vim-tmux-navigator`, `smart-splits-nvim`, 커뮤니티 구현체).
- **`wiki/concepts/`**: 구현과 독립적인 설계 원리·메커니즘(양방향 핸드셰이크, 프로세스 판별, IPC 라우팅, 경계·줌 시맨틱, Lua 플러그인 계층).
- **`wiki/syntheses/`**: 멀티플렉서 비교표, 아키텍처 대안 트레이드오프, ADR 초안, 설계 미결 질문 역축적.

---

## 4. 표준 작업 절차

- **Ingest**: `raw/` 원본 정독 → `wiki/sources/src-<slug>.md` 생성 → `entities/`·`concepts/` 갱신 및 모순 기록 → 필요 시 Excalidraw 시각화 추가 → `wiki/index.md` 갱신 → `wiki/log.md` 기록.
- **Query**: `wiki/index.md` 탐색 → 관련 페이지 정독 → `[[Page]]` 출처 포함 답변 → 설계 결정·비교 분석은 `wiki/syntheses/`로 역축적.
- **Lint**: `wiki_tool.py lint` 정적 검사(깨진 링크·고아 페이지·프론트매터·Excalidraw 스키마) + 의미적 모순·구식 API 스펙·개념 누락 점검 → `wiki/log.md` 기록.
