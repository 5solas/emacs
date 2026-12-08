# 편집 키·최근 파일·시작 시간·코딩 에이전트 설계

## 의도
일상 편집에서 자주 쓰는 동작을 한 손(왼손)으로 할 수 있게 하고, Emacs를 열자마자 최근 작업으로 돌아갈 수 있게 한다. 동작을 바꾸지 않는 범위에서 시작 시간을 줄이고, 지난 작업에서 남긴 로드맵 3단계(코딩 에이전트, citre)와 저장소 정리를 마친다. 원칙은 README의 컨셉을 따른다: 내장 기능 우선, 기능마다 모듈 하나와 테스트, Windows·한국어 기본, 비밀값은 저장소 밖.

## 목표 / 비목표 / 실패 조건
- 목표: 아래 6개 항목이 이 PC(Windows 11, Emacs 31.1, 한국어 키보드)에서 동작한다.
- 비목표: Emacs 기본 편집 키 체계 교체(CUA, ergoemacs, 모달 편집), dashboard 같은 다기능 시작 화면, `package` 로드 자체를 시작에서 빼는 작업, portable dump·native-comp, 원격(TRAMP) 대응, 회사 게이트웨이에 Claude Code 연결.
- 실패 조건: 시작할 때 `*Warnings*`가 생김, 기존 테스트가 깨짐, 기존 키(`C-w`, `M-w`, `C-y`, `C-/`, `C-?`)의 동작이 바뀜, 시작 시간이 늘어남, 비밀값(API 키)이 저장소나 로그에 남음.

## 공통 구조 (기존 규칙 유지)
- 항목마다 `user-lisp/init-<영역>.el`과 `test/init-<영역>-test.el` 한 쌍. 새 모듈은 `init-modules.el`의 `init-feature-modules`에 추가.
- 패키지는 `use-package :ensure t`, 처음 쓸 때 로드(`:commands`, `:bind`, `:hook`). Emacs 31에서 `:ensure`가 컴파일 시점에만 실행되는 문제 때문에 기존 모듈처럼 로드 시점에 펼친다(`docs/superpowers/plans/2026-12-07-modern-stack.md`의 "계획과 달라진 점" 참고).
- 패키지·외부 도구가 없으면 테스트는 `skip-unless`.
- 전역 제약은 지난 계획의 Global Constraints를 그대로 따른다(파일 머리줄, `when-let*`, 접두사, 한국어 주석, 경고 없는 컴파일).

## 항목별 설계

### 1. 편집 키 (`init-editing.el`)
조사 결과(커뮤니티): 기본 키 중 붙여넣기(`C-y`)만 두 손이 필요하다. 한국어 키보드는 오른쪽 Alt·Ctrl이 한/영·한자 키라 오른손 Ctrl도 쓸 수 없다. `C-Insert`/`S-Insert`/`S-Delete`는 기본으로 복사/붙여넣기/잘라내기에 묶여 있다(이 PC에서 확인).

- `M-z` → `yank`(붙여넣기). 원래 `zap-to-char`는 `M-Z`로 옮긴다. `M-z`로 붙인 직후 `M-y`(`yank-pop`)가 그대로 동작해야 한다.
- `C-z` → `undo`, `C-S-z` → `undo-redo`. 원래 `C-z`의 `suspend-frame`은 바인딩에서 뺀다.
- vundo(GNU ELPA): 실행 취소 기록을 트리로 본다. 처음 쓸 때 로드. 키는 빌더 재량(제안: `C-x u`를 vundo로 바꾸면 기존 undo 키가 하나 줄어들므로, 비어 있는 키를 쓰거나 `C-x u`를 vundo로 하고 문서에 명시).
- 기존 키(`C-w`, `M-w`, `C-y`, `C-/`, `C-?`, `C-M-_`)는 그대로 둔다.
- 한글 입력기(3벌식 390)가 켜진 상태에서도 위 키가 같은 명령을 실행해야 한다(Meta·Ctrl 조합은 입력기를 거치지 않음).
- 문서: `C-Insert`/`S-Insert`/`S-Delete`도 안내.

**고려한 방식**: CUA(`C-c`/`C-v`, `C-v` 스크롤을 잃음), `M-v`에 붙여넣기(자주 쓰는 스크롤을 잃음), easy-kill/whole-line-or-region(복사만 편해지고 붙여넣기 문제는 남음), 키맵 전체 교체(기본 키 유지 원칙과 충돌). 실행 취소는 undo-tree(큰 파일 성능·기록 손상 보고)를 제외하고 내장 명령 + vundo를 골랐다.

### 2. 최근 파일 시작 화면 (`init-recent.el`)
- 내장 `recentf`. 최대 50개 저장. 제외: `elpa/`, `org-jira/` 아래 파일, 원격(TRAMP) 경로, 임시 폴더 파일, `COMMIT_EDITMSG` 같은 Git 임시 파일. 목록 파일(`recentf`)은 이미 `.gitignore`에 있다.
- 시작 화면: 직접 만든 버퍼(패키지 없음)에 최근 파일 20개를 번호와 함께 표시.
  - 1~10번은 숫자 키 `1`~`9`, `0`으로 연다.
  - 11~20번은 커서를 옮겨 Enter 또는 마우스 클릭으로 연다(1~10번도 Enter·클릭 가능).
  - `g` 새로 고침, `q` 닫기. 화면 위쪽에 `C-x C-r` 안내.
  - 목록이 비어 있으면 빈 상태를 안내하는 문구를 보여 준다.
- 띄우지 않는 경우: 명령줄로 파일을 지정해 시작, `emacsclient`로 연 프레임, batch 실행.
- 키: `C-x C-r` → `consult-recent-file`(원래 `find-file-read-only`), `C-c r` → 시작 화면 다시 열기.
- 시작 시간: `recentf` 목록 읽기 외에는 시작 시 하는 일이 없어야 한다. 측정해 보고.

**고려한 방식**: dashboard(프로젝트·일정까지 보이지만 패키지와 시작 시간이 늘어남), 시작하자마자 미니버퍼 검색(가볍지만 매번 닫아야 함). 최근 파일만 필요하다는 결정에 따라 직접 만든 화면을 골랐다.

### 3. 시작 시간 단축 (안전한 조정만)
측정(batch, `--user ""`, 따뜻한 캐시): init 약 0.83초. 큰 항목:
- `browse-url` 로드 약 0.15초(단독 0.31초). 로드할 때 firefox·chromium·lynx 등의 실행 파일을 `exec-path` 69개 폴더에서 찾는 defcustom 초기값 계산 때문. Windows는 `browse-url-default-windows-browser`를 쓰므로 그 결과를 쓰지 않는다. `package`를 로드하는 과정에서 `browse-url`이 함께 로드된다.
- `emacs-jira-bridge` 약 0.14초. 최상단에서 `dired`(0.065초), `transient`(0.065초)를 `require`한다.
- `user-lisp/` 자동 로드 재생성은 약 0.01초로 대상 아님.

조치:
- `browse-url`이 로드되기 전에 PATH 검색을 하는 브라우저 프로그램 변수(firefox, chromium, chrome, text browser 등)를 미리 정해 검색을 건너뛴다. 정할 값은 원래 기본값 계산의 마지막 대체값과 같게 해서, Windows에서 `browse-url`의 동작이 바뀌지 않게 한다. 위치는 `init.el`에서 `(require 'package)` 전(또는 `early-init.el`).
- `emacs-jira-bridge`의 `dired`, `transient` 로드를 처음 쓸 때로 미룬다. `C-c j` 메뉴와 각 명령의 동작·키는 그대로.
- `init-org.el`도 최상단에서 `transient`를 로드하고 로드할 때 `transient-append-suffix`로 `C-c j` 메뉴에 항목을 붙이므로, 이 확장도 메뉴가 정의될 때로 미룬다(설계자 결정: 이것까지 해야 `transient` 0.065초가 줄어듦). 메뉴 정의(`transient-define-prefix`)도 처음 쓸 때 로드되도록 떼거나 미룬다. 메뉴 항목·순서·키는 그대로이고, 관련 `init-org` 테스트는 새 로드 시점에 맞게 고친다.
- 측정: 고치기 전후로 batch `emacs-init-time` 3회와 GUI 시작 시간(`emacs-init-time`을 시작 직후 출력) 3회씩. 결과를 문서에 기록.

**고려한 방식**: 시작에서 `package` 로드를 아예 빼는 방식(0.1~0.15초 추가 절감)은 첫 설치·quickstart 경로를 건드려 위험하므로 제외. portable dump·native-comp는 패키지를 바꿀 때마다 다시 만들어야 해서 제외.

### 4. 코딩 에이전트 (`init-agent.el`)
- agent-shell(+ acp.el). 처음 쓸 때 로드. `C-c a`로 에이전트를 골라 시작.
- 에이전트 3개:
  - **Claude Code**: 이미 로그인된 개인 계정. 어댑터 `@agentclientprotocol/claude-agent-acp`(npm 전역) 필요.
  - **Gemini CLI**: 개인 계정. ACP를 직접 지원.
  - **Qwen Code**(`@qwen-code/qwen-code`, npm 전역): 회사 OpenAI 호환 게이트웨이 전용. 게이트웨이 주소 형태는 `https://<호스트>/v1`(예: 사용자 제공 `https://h-llm-gw.auto-hmg.io/v1` 형태).
- 회사 게이트웨이 설정은 gptel(`init-llm.el`)과 하나로 쓴다. 따로 입력하지 않는다.
  - 주소: `init-llm-gateway-protocol` + `://` + `init-llm-gateway-host` + `/v1` → `OPENAI_BASE_URL`.
  - 키: auth-source의 같은 항목(`machine <host> login apikey`) → `OPENAI_API_KEY`. 키는 에이전트 프로세스 환경으로만 넘기고 어떤 파일(저장소, 홈의 도구 설정 파일 포함)·로그·메시지에도 남기지 않는다. 키가 아닌 설정(인증 방식 선택 등)은 Qwen Code가 홈 폴더의 자기 설정 파일에 저장해도 된다(설계자 결정). 설치된 버전이 키를 파일에 써야만 동작하면 구현을 멈추고 사용자에게 묻는다.
  - 모델: `init-llm-gateway-models`의 첫 모델 → `OPENAI_MODEL`.
  - 주소·모델·키가 없으면 `init-llm`과 같은 방식으로 설정 방법을 알려 주는 `user-error`.
- 필요한 외부 프로그램이 없으면 설치 명령을 알려 주는 `user-error`(파일 열기·시작을 막지 않음). 새 도구는 `init-env-required-tools`에 넣지 않는다(선택 기능이므로). 빌더 재량으로 `init-env-check`에 선택 항목으로 표시해도 됨.
- 설치(구현할 때 진행, 승인됨): `npm install -g @agentclientprotocol/claude-agent-acp @qwen-code/qwen-code`.
- 확장 여지: 게이트웨이가 Anthropic 형식(`/v1/messages`)을 지원하는 것이 확인되면 Claude Code를 게이트웨이로 연결하는 설정을 나중에 추가할 수 있게, 에이전트 정의를 목록 형태로 둔다. 이번에는 구현하지 않는다.
- 검증: 실제 회사 게이트웨이 호출은 미검증으로 남긴다. 테스트는 환경 변수 구성(주소·모델·키 전달, 키 미노출)과 설정 누락 시 안내까지. 가능하면 로컬 가짜 OpenAI 호환 서버로 Qwen Code 연결을 확인(외부 도구가 없으면 skip).
- 참고: agent-shell의 실제 변수·함수 이름(예: Qwen 환경 변수 설정 방식, 에이전트 시작 명령)은 설치된 버전의 README와 소스에서 확인할 것. 조사 보고서(`reports/`)의 예시 변수명은 미검증이다.

**고려한 방식**: Claude Code·Gemini CLI를 회사 게이트웨이로 연결(각각 Anthropic·Gemini 형식만 받아 OpenAI 호환 주소에 직접 연결 불가), Codex(사용자 지정 주소는 되지만 게이트웨이의 Responses API 지원이 불확실). OpenAI 호환 주소를 직접 받는 Qwen Code를 골랐다.

### 5. citre (`init-prog.el`에 추가 또는 `init-tags.el`, 빌더 재량)
- universal-ctags(`ctags`, `readtags`)는 이미 설치되어 있다.
- C/C++(`c-ts-mode`, `c++-ts-mode`)에서 정의 이동(`M-.`)과 참조 찾기(`M-?`)는 Eglot(clangd) 결과가 없으면 자동으로 citre(tags)로 이어서 찾는다(사용자 결정). xref는 버퍼마다 처음 응답한 백엔드 하나만 쓰므로 `xref-backend-functions`에 순서대로 넣는 것으로는 안 된다. Eglot과 citre를 합친 xref 백엔드를 만든다: Eglot 결과가 비어 있으면 citre 결과를 반환. Eglot 결과가 있으면 Eglot 결과만 쓴다. Eglot이 꺼져 있거나 서버가 없을 때는 citre만으로 찾는다. tags 파일이 없으면 citre 쪽은 조용히 빈 결과(오류 아님).
- 테스트: Eglot 결과 있음/없음, tags 파일 있음/없음 조합을 가짜 백엔드로 확인. 실제 clangd·ctags가 있으면 작은 C 프로젝트로 통합 확인(없으면 skip).
- tags 파일은 자동으로 만들지 않는다. 명령(`citre-update-this-tags-file` 등)으로 직접 만들고, 만드는 방법을 문서에 안내. tags 파일 이름이 Git에 섞이지 않도록 `.gitignore`(이 저장소) 안내.
- 처음 쓸 때 로드해서 시작 시간에 영향 없게.

### 6. 저장소 정리
- `main`에 이미 합쳐진 브랜치(로컬 `hgjo/w*` 17개, `worktree-wf_*` 11개, 원격 `origin/hgjo/w*`)를 삭제한다.
- 합쳐지지 않은 `hgjo/modern-config`(로컬·원격, 커밋 2개, 2026-12-06 시점에서 갈라진 이전 방식)와 작업 폴더 `.claude/worktrees/modern-config`를 삭제한다.
- 되돌리기 어려운 작업이므로 실행 직전에 삭제할 목록을 사용자에게 보여 주고 다시 확인받는다.
- `docs/superpowers/plans/2026-12-07-modern-stack.md`에서 완료된 Task 0~6, 8~9의 체크박스를 `[x]`로 갱신한다.

## 문서
- README와 `docs/usage.md`에 새 키(편집 키, `C-x C-r`, `C-c r`, `C-c a`, citre), 시작 화면, 에이전트 설정(회사 게이트웨이 공용 설정), 시작 시간 측정 결과를 반영한다. 푸시 전에 갱신.

## 남은 미검증
- 실제 회사 게이트웨이를 통한 Qwen Code 호출.
- 기존 미검증 항목(Jira 작업 로그 전송, gptel 게이트웨이 호출)은 그대로.

## 빌더에게 맡기는 것
- 각 모듈의 내부 함수 이름과 테스트 구성, vundo 키, citre를 넣을 파일.
- 시작 화면 버퍼의 모양(위 동작을 만족하는 범위에서).
- 브라우저 프로그램 변수를 미리 정하는 정확한 위치와 변수 목록(Emacs 31.1 `browse-url.el`에서 PATH 검색을 하는 defcustom 전부).
- 항목별 작업 순서와 브랜치 분할. 단, 시작 시간 측정은 최근 파일 기능을 넣은 뒤에 최종값을 잰다.

## 추가: 글꼴 프리셋 (2026-12-09 승인)

### 7. 글꼴 프리셋 (`init-font.el` 확장)
- 의도: 한글을 지원하는 코딩 글꼴 여러 개 중에서 골라 쓴다. 영문·한글을 한 글꼴 안에서 맞춘 글꼴만 프리셋으로 두어 2칸 정렬이 깨지지 않게 한다.
- 프리셋: "Monoplex KR Nerd Font"(기본값 유지), "Jetendard", "Yeomil Mono", "Source Han Mono K".
- `M-x init-font-select`: 프리셋 중 설치된 글꼴만 후보로 보여 주고, 고르면 바로 적용(기존 `init-font-apply` 방식: default·fixed-pitch·한글 fontset)한 뒤 `init-font-family`를 `custom.el`에 저장해 다음 시작에도 유지. 그래픽 프레임이 아니거나 설치된 프리셋이 없으면 이유를 알려 줌. 전용 키는 두지 않음.
- 설치(사용자 승인): Source Han Mono K는 `scoop install nerd-fonts/Source-Han-Mono-K`(OFL-1.1). Yeomil Mono는 GitHub `taevel02/yeomil-mono` 릴리스의 TTF를 사용자 글꼴 폴더에 설치(라이선스·글꼴 이름을 저장소에서 확인, OFL이 아니거나 이름이 다르면 멈추고 보고). Jetendard는 이미 설치됨.
- 한자: Source Han Mono K는 한자를 포함. 나머지는 지금처럼 Windows 대체 글꼴.
- 비목표: 영문·한글 글꼴을 따로 고르는 조합(한글 2칸 정렬이 깨질 수 있어 제외).
