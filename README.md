# Emacs 설정 (Windows · 한국어 · Jira Data Center)

Windows 11의 한국어 환경에서 쓰는 GNU Emacs 31 개인 설정입니다. 사내 Jira Data Center 연동을 중심으로, 검색·자동완성, Git, C/C++/Rust/Python/TypeScript 개발, Bash/PowerShell/Batch, Org 대시보드, 사내 LLM 게이트웨이, 한글 3벌식 390 입력까지 일상 개발 작업을 Emacs 하나에서 하도록 구성했습니다.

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
| 시작 성능 | 시작 중 GC와 파일 핸들러 일시 중지, 패키지 활성화 정보 캐시(quickstart). `browse-url` PATH 검색 생략·Jira 메뉴 지연 로드. 시작 약 0.7초(batch, GUI는 약 1.0초) | `early-init.el`, `user-lisp/init-quickstart.el` |
| 패키지 서명 확인 | Git for Windows의 gpg로도 GNU ELPA 서명 확인이 되도록 경로 변환 | `user-lisp/init-package.el` |
| 모듈 로더 | 기능 모듈을 차례로 로드. 하나가 실패해도 경고만 남기고 나머지는 계속 | `user-lisp/init-modules.el` |
| 한글 인코딩 자동 판별 | UTF-8로 읽을 수 있으면 UTF-8, 아니면 cp949. 파일과 외부 프로그램 출력 모두 적용 | `user-lisp/init-coding.el` |
| 환경 점검 | native-comp, 동적 모듈, tree-sitter, SQLite, 필요한 외부 도구 확인 (`M-x init-env-check`) | `user-lisp/init-env.el` |
| 기본 글꼴 | 영문·한글·고정폭을 Monoplex KR Nerd Font로 통일 (없으면 그대로). `M-x init-font-select`로 Jetendard, Yeomil Mono, Source Han Mono K 중 선택·저장 | `user-lisp/init-font.el` |
| 한글 입력 | Emacs 내장 3벌식 390 입력기. `C-\`, `S-SPC`, 한/영 키로 전환, 한자 키로 한자 변환 | `user-lisp/init-input.el` |
| 편집 키 | 한 손 붙여넣기 `M-z`(`M-Z`는 zap), 실행 취소 `C-z`·다시 실행 `C-S-z`, 실행 취소 트리 vundo `C-c u` | `user-lisp/init-editing.el` |
| 검색·탐색·자동완성 | vertico, orderless, marginalia, consult, embark, corfu, cape. ripgrep/fd/xref 한글 검색 | `user-lisp/init-completion.el` |
| 최근 파일 시작 화면 | 인자 없이 시작하면 최근 파일 20개 화면(숫자 키로 열기), `C-x C-r` 전체 검색, `C-c r` 다시 열기 | `user-lisp/init-recent.el` |
| Git | Magit (`C-x g`), scoop shim 대신 실제 git.exe 사용 | `user-lisp/init-git.el` |
| 코딩 | tree-sitter 모드, Eglot(ty, rust-analyzer, clangd, TypeScript 7), ruff 포맷, dape 디버거(lldb-dap, debugpy) | `user-lisp/init-prog.el` |
| C/C++ tags 탐색 | `M-.`/`M-?`가 Eglot(clangd)에서 못 찾으면 citre(universal-ctags tags 파일)로 이어 찾음 | `user-lisp/init-tags.el` |
| 셸 스크립트 | Bash(bash-language-server, ShellCheck, shfmt), PowerShell(PowerShell Editor Services), Batch(Blinter 검사, 실행) | `user-lisp/init-shell.el` |
| Org | GNU ELPA의 Org 9.8.13 이상, org-ql·org-super-agenda Jira 대시보드, 시간 기록을 Jira 작업 로그로 전송 | `user-lisp/init-org.el` |
| LLM | gptel로 사내 OpenAI 호환 게이트웨이 사용 (`C-c l`). 키는 authinfo에서만 읽음 | `user-lisp/init-llm.el` |
| 코딩 에이전트 | agent-shell로 Claude Code·Gemini CLI(개인 로그인), Qwen Code(사내 게이트웨이) 사용 (`C-c a`). 키는 프로세스 환경 변수로만 전달 | `user-lisp/init-agent.el` |
| Jira 통합 | `C-c j` 메뉴 하나로 jira.el(이슈 조회)과 org-jira(Org 동기화)를 함께 사용, PAT Bearer 인증 | `user-lisp/emacs-jira-bridge.el`, `user-lisp/emacs-jira-bridge-menu.el` |

## 디렉터리 구조

```text
.
├── early-init.el          ; 시작 성능 설정 (init.el보다 먼저 실행)
├── init.el                ; 인코딩 → 패키지 → Org → Jira → 기능 모듈 순으로 로드
├── user-lisp/             ; 설정 모듈. Emacs 31이 시작 시 자동으로 byte-compile
│   ├── init-coding.el     ; 한글 인코딩 정책
│   ├── init-env.el        ; 환경 점검
│   ├── init-package.el    ; gpg 경로 변환 (패키지 서명 확인)
│   ├── init-quickstart.el ; quickstart 파일 갱신 시점 조정·복구
│   ├── init-modules.el    ; 기능 모듈 목록과 로더
│   ├── init-font.el       ; 기본 글꼴
│   ├── init-input.el      ; 3벌식 390 입력
│   ├── init-editing.el    ; 한 손 붙여넣기·실행 취소 키
│   ├── init-completion.el ; 검색·탐색·자동완성
│   ├── init-recent.el     ; 최근 파일 시작 화면
│   ├── init-git.el        ; Magit
│   ├── init-prog.el       ; C/C++/Rust/Python/TypeScript
│   ├── init-tags.el       ; C/C++ 정의 찾기 Eglot → citre
│   ├── init-shell.el      ; Bash/PowerShell/Batch
│   ├── init-org.el        ; Org 최신화, Jira 대시보드, 작업 로그
│   ├── init-llm.el        ; gptel + 사내 게이트웨이
│   ├── init-agent.el      ; 코딩 에이전트(agent-shell) C-c a
│   ├── emacs-jira-bridge.el
│   └── emacs-jira-bridge-menu.el ; C-c j transient 메뉴 (처음 쓸 때 로드)
├── test/                  ; ERT 테스트. run-tests.el이 전부 실행
├── docs/                  ; 사용 방법, 업데이트 방법, 설계·구현 계획(superpowers/)
└── AGENTS.md              ; 작업 규칙 (기능을 바꿀 때마다 사용자 문서 갱신)
```

Git이 추적하지 않는 것:
- 설치물: `elpa/`(패키지), `tree-sitter/`(문법), `.cache/`(PowerShell 언어 서버), `package-quickstart.el`, `*.elc`, `user-lisp/.user-lisp-autoloads.el`
- 개인 설정·비밀값: `custom.el`, `.authinfo*`, `request/`(Jira 세션 쿠키), `server/`(emacsclient 인증 키)
- 실행 중 생기는 파일: `org-jira/`(동기화된 이슈), `org-clock-save.el`, `org-persist/`, `projects.eld`, `transient/`, `url/`, citre tags 파일(`tags`, `.tags`) 등

`test/gitignore-test.el`이 이 목록을 확인합니다.

## 빠른 시작

```powershell
scoop bucket add extras
scoop install emacs git
git clone https://github.com/5solas/emacs.git D:\work\emacs\main
runemacs --init-directory=D:/work/emacs/main
```

처음 시작할 때 GNU ELPA와 MELPA에서 패키지 약 40개를 자동으로 설치합니다(약 4~5분, 인터넷 필요). 그 뒤에는 1초 안에 시작합니다. 외부 도구(ripgrep, 언어 서버 등) 설치와 처음 한 번 할 일(tree-sitter 문법, PowerShell 언어 서버, Jira·LLM 설정)은 [docs/usage.md](docs/usage.md#1-설치와-실행)를 보세요.

테스트 실행:

```powershell
emacs -Q --batch -l test/run-tests.el
```

## 진행 상황과 앞으로의 방향

| 단계 | 상태 | 내용 |
|---|---|---|
| 0. 기반 | 완료 | early-init, `user-lisp/` 구조, 환경 점검, 한글 인코딩 자동 판별, 테스트 실행기 |
| 1. 편집 코어 | 완료 | corfu/cape/orderless 자동완성, vertico/consult/embark 검색, Eglot + tree-sitter(C/Rust/Python/TypeScript), Org 9.8.13, Magit |
| 2. 개발 확장 | 완료 | Bash/PowerShell/Batch, dape 디버거, gptel(사내 게이트웨이), 3벌식 390 입력, 기본 글꼴 |
| 3. 고급 | 완료 | org-ql 기반 Jira 대시보드, 작업 시간 기록 전송, 대형 C 코드용 citre(Eglot 다음으로 tags 탐색), 코딩 에이전트(agent-shell: Claude Code, Gemini CLI, 사내 게이트웨이 Qwen Code) |

설계와 구현 기록은 [docs/superpowers/](docs/superpowers/)에 있습니다. 실제 사내 서버로는 아직 확인하지 못한 동작이 세 가지 있습니다: Jira 작업 로그 전송(`C-c j t`), LLM 게이트웨이 호출(가짜 로컬 서버로만 검증), 게이트웨이를 쓰는 Qwen Code 호출(가짜 주소로 ACP 연결·인증까지만 확인). Claude Code·Gemini CLI 대화(`C-c a`)도 자동 테스트로는 확인하지 않았습니다(개인 계정으로 직접 확인 필요). 또 citre의 대화형 tags 파일 만들기(`M-x citre-update-this-tags-file`)는 GUI에서 직접 확인하지 않았습니다(`ctags -R`로 만든 tags 파일로의 이어 찾기는 테스트로 확인).
