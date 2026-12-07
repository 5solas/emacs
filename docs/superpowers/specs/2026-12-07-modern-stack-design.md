# 모던 스택 6개 영역 도입 설계

## 의도
현재 설정은 Jira DC 작업과 그 기반만 다룬다. 여기에 코딩, 검색, 셸 스크립트, Git, Org, LLM 작업을 더해 Emacs 하나로 일상 개발을 할 수 있게 한다. 원칙은 README의 컨셉을 따른다: 내장 기능 우선, 기능마다 모듈 하나와 테스트, Windows·한국어 기본, 비밀값은 저장소 밖.

## 목표 / 비목표 / 실패 조건
- 목표: 아래 6개 영역이 이 PC(Windows 11, Emacs 31.1, native-comp 없음)에서 실제로 동작한다.
- 비목표: 테마·아이콘, 노트 시스템(Denote·org-node), 고스트 텍스트(copilot·minuet), 코딩 에이전트, evil.
- 실패 조건: 시작할 때 `*Warnings*`가 생김, 기존 Jira 기능이나 한글 인코딩 테스트가 깨짐, 시작 시간이 체감될 만큼 늘어남(전후 `emacs-init-time`을 측정해 보고).

## 공통 구조 (결정)
- 영역마다 `user-lisp/init-<영역>.el`과 `test/init-<영역>-test.el` 한 쌍, 브랜치 하나(`hgjo/w5-…`부터), `main`에 `--no-ff` 머지 후 푸시.
- 패키지는 `use-package :ensure t`로 설치하고, 시작을 늦추지 않도록 `:defer`, `:hook`, `:commands`로 지연 로드.
- 패키지가 필요한 테스트는 `test/test-helper.el`이 저장소의 `elpa/`로 package.el을 초기화한 뒤 실행하고, 패키지나 외부 도구가 없으면 skip.
- 외부 도구 설치(승인됨): scoop(shellcheck, shfmt, universal-ctags), npm 전역(bash-language-server, typescript-language-server, typescript), uv(Blinter).
- 새 도구는 `init-env-required-tools`에 추가.

## 영역별 설계

### 1. 검색·탐색·자동완성 (`init-completion.el`)
- vertico, orderless, marginalia, consult, embark(+embark-consult), corfu(+popupinfo, history), cape.
- 맞물림 설정: `completion-styles '(orderless basic)`, 파일은 `partial-completion`, Eglot 후보는 orderless + `cape-wrap-buster`, `tab-always-indent 'complete`, `text-mode-ispell-word-completion nil`.
- Corfu 자동 팝업은 `prog-mode`에서만 켠다(한글 IME 조합과의 간섭을 피하기 위함, 실측 전까지).
- `rg` 출력은 UTF-8로 고정해, cp949 파일과 UTF-8 파일이 섞인 검색에서도 UTF-8 결과는 깨지지 않게 한다. `xref-search-program`은 ripgrep.
- 키: consult 표준(`C-x b`, `M-y`, `M-s r`, `M-s l`, `M-g i`), embark `C-.`, xref 결과는 `consult-xref`.

### 2. Git (`init-git.el`)
- magit(`C-x g`). Windows 성능을 위해 `magit-git-executable`은 scoop shim이 아닌 실제 `git.exe`로 지정.

### 3. C/Rust/Python/TS 코딩 (`init-prog.el`)
- tree-sitter: `treesit-enabled-modes`로 c, c++, rust, python, typescript, tsx, bash 전환. 문법은 `M-x init-prog-install-grammars`로 한 번에 설치(gcc 사용).
- Eglot은 GNU ELPA 1.26 이상으로 올림. 서버: clangd, rust-analyzer(clippy), Python은 ty, TS는 typescript-language-server.
- 저장 시 자동 포맷은 하지 않는다. `C-c c f`로 포맷(Eglot, Python은 `ruff format`). 코드 액션·이름 바꾸기는 1.25+의 `refactor` 명령에 바인딩.
- 디버깅: dape. C/Rust는 설치된 lldb-dap, Python은 프로젝트 venv의 debugpy(없으면 안내).
- 테스트: 실제 서버를 batch에서 띄워 초기화와 진단 수신까지 확인(서버가 없으면 skip).

### 4. Bash/PowerShell/Batch (`init-shell.el`)
- `.sh`는 bash-ts-mode + bash-language-server(ShellCheck 진단, shfmt 포맷 포함).
- `.ps1/.psm1/.psd1`은 powershell.el + PowerShell Editor Services(`M-x powershell-install-langserver`로 1회 설치). 디버거는 지원하지 않음.
- `.bat/.cmd`는 bat-mode, `C-c C-l`로 Blinter 린트(compile), `C-c C-c`로 실행. 배치 파일은 cp949로 저장.
- 셸: `M-x init-shell-pwsh`, `M-x init-shell-git-bash`.

### 5. Org (`init-org.el`)
- Org를 GNU ELPA 9.8.13 이상으로 올림.
- `org-jira/` 파일을 에이전다에 포함하고, org-ql + org-super-agenda로 "Jira 대시보드"(열린 이슈, 오늘 일정, 최근 7일 시간 기록) 구성.
- 시간 기록 유지(`org-clock-persist`). `C-c j` 메뉴에 `a`(대시보드), `t`(시간 기록을 Jira 작업 로그로 전송) 추가.
- 실제 Jira DC에 작업 로그를 보내는 동작은 서버 없이 검증할 수 없으므로 미검증으로 남김.

### 6. LLM (`init-llm.el`)
- gptel + 사내 OpenAI 호환 게이트웨이(사용자 선택).
- 주소·엔드포인트·모델 목록은 `custom.el`에 두는 사용자 옵션(`init-llm-gateway-host`, `-endpoint`, `-models`). 키는 auth-source(`machine <host>`).
- 게이트웨이 주소가 없으면 백엔드를 만들지 않고, 사용 시 설정 방법을 안내하는 오류를 낸다.
- 키: `C-c l` 접두사(대화, 보내기, 다시 쓰기, 메뉴).
- 테스트는 가짜 주소와 임시 authinfo로 백엔드 구성과 키 조회까지만 확인. 실제 게이트웨이 호출은 미검증.

## 순서
1 → 2 → 3 → 4 → 5 → 6. 1의 완성 설정을 3이 쓰고, 3의 Eglot을 4가 쓰기 때문.

## 빌더에게 맡기는 것
세부 키 바인딩 충돌 조정, 패키지별 기본값, 테스트의 구체적 형태.

## 구현 상태 (2026-12-07)

6개 영역과 추가 요구사항(3벌식 390 입력, Monoplex KR Nerd Font)을 모두 구현했다. 설계와 달라진 점은 계획 문서의 "구현 결과"에 있다. 요약:

- TypeScript는 typescript-language-server 대신 기본으로 `tsc --lsp`(TypeScript 7)를 쓰고, 프로젝트에 TypeScript 5·6이 있을 때만 typescript-language-server를 쓴다.
- clangd는 빌드 설정이 없을 때 MinGW 대상으로 검사한다.
- 실제 Jira 작업 로그 전송과 실제 사내 게이트웨이 호출은 설계대로 미검증으로 남았다.
