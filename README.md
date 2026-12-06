# Emacs 설정 (Windows · 한국어 · Jira Data Center)

Windows 11의 한국어 환경에서 쓰는 GNU Emacs 31 개인 설정입니다. 사내 Jira Data Center를 Emacs 안에서 다루는 기능이 중심이고, 앞으로 LLM, 여러 언어 개발 환경, Org 고도화를 단계적으로 더해 갈 기반을 갖추고 있습니다.

- 사용 방법: [docs/usage.md](docs/usage.md)
- 업데이트 방법: [docs/update.md](docs/update.md)

## 컨셉

이 설정은 다섯 가지 원칙을 따릅니다.

1. **내장 기능 우선, MELPA는 빈자리만.** Emacs 31에는 Eglot(LSP), tree-sitter 문법 자동 설치, `user-lisp/` 자동 컴파일, Org 9.8, which-key 등이 이미 들어 있습니다. 내장 기능으로 되는 일에는 외부 패키지를 쓰지 않습니다.
2. **기능마다 모듈 하나, 모듈마다 테스트.** 설정 코드는 `user-lisp/`에 기능별 파일로 나눕니다. 각 모듈은 `test/`에 ERT 테스트를 둡니다. 컴파일 경고가 하나라도 있으면 테스트가 실패합니다.
3. **Windows와 한국어를 기본 환경으로 취급.** cp949와 UTF-8이 섞이는 문제, Windows 프로세스 성능, scoop으로 설치한 도구를 예외 상황이 아니라 기본 전제로 다룹니다.
4. **비밀값은 저장소 밖에.** Jira Personal Access Token 같은 인증 정보는 `.authinfo(.gpg)`에만 두고, 서버 주소처럼 환경마다 다른 값은 환경 변수나 `custom.el`에 둡니다. 둘 다 Git이 추적하지 않습니다.
5. **측정한 것만 믿기.** 설정값은 이 PC에서 실제로 동작을 확인한 뒤 넣습니다. 예를 들어 cmd를 거친 출력이 실제로는 대부분 UTF-8이라는 측정 결과에 따라, 프로그램별 인코딩 고정 대신 자동 판별을 택했습니다.

## 현재 기능

| 기능 | 설명 | 위치 |
|---|---|---|
| 시작 성능 | 시작 중 GC와 파일 핸들러 일시 중지, LSP용 프로세스 버퍼 확대 | `early-init.el` |
| 한글 인코딩 자동 판별 | UTF-8로 읽을 수 있으면 UTF-8, 아니면 cp949. 파일과 외부 프로그램 출력 모두 적용 | `user-lisp/init-coding.el` |
| 환경 점검 | native-comp, 동적 모듈, tree-sitter, SQLite, 필요한 외부 도구 확인 (`M-x init-env-check`) | `user-lisp/init-env.el` |
| Jira 통합 | `C-c j` 메뉴 하나로 jira.el(이슈 조회)과 org-jira(Org 동기화)를 함께 사용, PAT Bearer 인증 | `user-lisp/emacs-jira-bridge.el` |

## 디렉터리 구조

```text
.
├── early-init.el          ; 시작 성능 설정 (init.el보다 먼저 실행)
├── init.el                ; 인코딩 → 패키지 → 모듈 → Jira 순으로 로드
├── user-lisp/             ; 설정 모듈. Emacs 31이 시작 시 자동으로 byte-compile
│   ├── init-coding.el     ; 한글 인코딩 정책
│   ├── init-env.el        ; 환경 점검
│   └── emacs-jira-bridge.el
├── test/                  ; ERT 테스트. run-tests.el이 전부 실행
└── docs/                  ; 사용 방법, 업데이트 방법
```

Git이 추적하지 않는 것: `elpa/`(설치된 패키지), `org-jira/`(동기화된 이슈), `custom.el`, `.authinfo*`, `*.elc`, `user-lisp/.user-lisp-autoloads.el`.

## 빠른 시작

```powershell
scoop bucket add extras
scoop install emacs git
git clone https://github.com/5solas/emacs.git D:\work\emacs\main
runemacs --init-directory=D:/work/emacs/main
```

처음 시작할 때 MELPA에서 jira.el과 org-jira를 자동으로 설치합니다. Jira 서버 주소와 토큰 설정은 [docs/usage.md](docs/usage.md#2-jira-연결-설정)를 보세요.

테스트 실행:

```powershell
emacs -Q --batch -l test/run-tests.el
```

## 앞으로의 방향

| 단계 | 내용 |
|---|---|
| 0. 기반 (완료) | early-init, `user-lisp/` 구조, 환경 점검, 한글 인코딩 자동 판별, 테스트 실행기 |
| 1. 편집 코어 | corfu/cape/orderless 자동완성, vertico/consult/embark 검색, Eglot + tree-sitter(C/Rust/Python), Org 9.8.13 |
| 2. 개발 확장 | Bash/PowerShell/Batch 지원, dape 디버거, gptel(LLM) |
| 3. 고급 | 코딩 에이전트(agent-shell), org-ql 기반 Jira 대시보드와 작업 시간 기록, 대형 C 코드용 citre |

각 단계는 이전 단계의 환경 점검 결과에 따라 달라질 수 있습니다. 예를 들어 이 PC에서는 native-comp를 쓸 수 없고 universal-ctags가 없다는 결과가 나왔습니다.
