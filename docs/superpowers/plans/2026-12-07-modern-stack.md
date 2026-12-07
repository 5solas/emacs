# 모던 스택 6개 영역 구현 계획

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 검색·자동완성, Git, C/Rust/Python/TS 코딩, 셸 스크립트, Org, LLM 기능을 모듈 6개로 추가한다.

**Architecture:** 영역마다 `user-lisp/init-<영역>.el` 모듈과 `test/init-<영역>-test.el` 테스트 한 쌍. `init.el`은 Task 0에서 만든 모듈 목록을 순서대로 `require`한다. Task 1~6은 서로의 파일을 건드리지 않으므로 별도 worktree에서 병렬로 구현할 수 있다.

**Tech Stack:** GNU Emacs 31.1 (Windows 11, ko_KR, cp949 콘솔), package.el + use-package, ERT, MELPA/GNU ELPA/NonGNU ELPA.

**Spec:** `docs/superpowers/specs/2026-12-07-modern-stack-design.md`

## Global Constraints

- 모든 `.el` 첫 줄: `;;; <파일명> --- <설명> -*- lexical-binding: t; coding: utf-8; -*-`. 줄바꿈은 LF.
- `when-let`/`if-let` 금지(`when-let*`/`if-let*`). `user-lisp-test-modules-compile-without-warnings`가 경고를 실패로 처리함.
- 공개 심볼 접두사는 `init-<영역>-`. 모듈은 `(provide 'init-<영역>)`으로 끝남.
- 주석은 기존 스타일(한국어, "~함" 종결).
- 패키지는 `use-package :ensure t`. 시작을 늦추지 않도록 `:defer`/`:hook`/`:commands`/`:bind`로 지연 로드.
- 시작할 때 `*Warnings*`가 생기면 실패. 확인: `emacs --batch --init-directory=<루트> --user "" --eval '(princ (if (get-buffer "*Warnings*") (with-current-buffer "*Warnings*" (buffer-string)) "clean"))'` (Task 0의 "모듈 없음" 경고는 다른 Task 모듈이 아직 없는 worktree에서만 허용).
- 담당 파일 외 수정 금지. `init.el`, `user-lisp/init-env.el`, `test/test-helper.el`, `test/run-tests.el`은 Task 0 소유.
- 패키지가 필요한 테스트는 `test-helper`로 초기화하고, 패키지·외부 도구·tree-sitter 문법이 없으면 `skip-unless`로 건너뜀.
- 전체 테스트: `emacs -Q --batch -l test/run-tests.el` (종료 코드 0).
- 커밋 메시지 끝에 `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review Focus

1. cp949 파일과 UTF-8 파일이 섞인 폴더를 ripgrep으로 검색 → UTF-8 결과 줄은 깨지지 않아야 함. (Task 1 테스트)
2. 언어 서버나 도구가 PATH에 없는 상태에서 소스 파일 열기 → 오류로 파일 열기가 실패하면 안 되고 안내만 나와야 함. (Task 3 테스트)
3. 패키지가 이미 설치된 상태로 재시작 → Eglot/Org 업그레이드 확인이 네트워크 접속이나 재설치를 하면 안 됨. (Task 3, 5 테스트)
4. 경로에 공백과 한글이 있는 `.bat` → Blinter·실행 명령이 올바르게 인용되고, 한글이 든 새 `.bat`은 cp949로 저장되어야 함. (Task 4 테스트)
5. 게이트웨이 주소를 설정하지 않은 상태에서 `C-c l` 명령 → 설정 방법을 알려 주는 `user-error`가 나와야 함(스택 트레이스 아님). (Task 6 테스트)

---

### Task 0: 공통 준비 (코디네이터가 직접 수행)

**Files:**
- Create: `test/test-helper.el`
- Modify: `init.el` (모듈 목록 로드), `user-lisp/init-env.el` (`init-env-required-tools`)

**Interfaces:**
- Produces:
  - `test-helper-project-root` (변수, 문자열): 저장소 루트 경로.
  - `(test-helper-initialize-packages)`: `package-user-dir`를 `<루트>/elpa`로, `package-archives`를 init.el과 같게 두고 `package-initialize`. 네트워크 접속 없음.
  - `(test-helper-package-available-p PACKAGE)` → t/nil: 초기화 후 `(locate-library (symbol-name PACKAGE))`.
  - init.el의 `init-feature-modules` 목록: `'(init-completion init-git init-prog init-shell init-org init-llm)`. 없는 모듈은 `display-warning`으로 "모듈 없음: <이름>" 경고 후 계속.

- [ ] 외부 도구 설치: `scoop install shellcheck shfmt universal-ctags`, `npm install -g bash-language-server typescript-language-server typescript`, `uv tool install Blinter`.
- [ ] `init-env-required-tools`에 `"shellcheck" "shfmt" "bash-language-server" "typescript-language-server" "tsc" "blinter" "ty" "ruff" "lldb-dap"` 추가.
- [ ] `test/test-helper.el` 작성, init.el 모듈 로더 추가, 전체 테스트 통과, 커밋 후 `main`에 머지.
- [ ] 기준 시작 시간 측정: `(emacs-init-time)` 3회.

### Task 1: 검색·탐색·자동완성 (`init-completion`)

**Files:** Create `user-lisp/init-completion.el`, `test/init-completion-test.el`

**Interfaces:**
- Produces: `init-completion-rg-coding-system` (상수, `utf-8`). 다른 Task는 이 모듈의 심볼을 쓰지 않음.

- [ ] **테스트 작성** (`test/init-completion-test.el`, 패키지 없으면 skip):
  - `init-completion-test-styles`: `completion-styles` = `'(orderless basic)`, `(alist-get 'file completion-category-overrides)` = `'((styles partial-completion))`.
  - `init-completion-test-corfu-only-in-prog-mode`: `global-corfu-modes` = `'(prog-mode)`.
  - `init-completion-test-keys`: `C-x b`→`consult-buffer`, `M-y`→`consult-yank-pop`, `M-s r`→`consult-ripgrep`, `M-s l`→`consult-line`, `M-g i`→`consult-imenu`, `C-.`→`embark-act`.
  - `init-completion-test-xref-uses-consult`: xref 로드 후 `xref-show-xrefs-function` = `consult-xref`, `xref-search-program` = `ripgrep`.
  - `init-completion-test-rg-mixed-encoding` (Review Focus 1, rg 필요): 임시 폴더에 cp949 파일(`"검색어 레거시"`)과 UTF-8 파일(`"검색어 유니코드"`)을 만들고, `init-coding-setup` 적용 상태에서 `rg 검색어`를 `call-process`로 실행 → 결과에 `"검색어 유니코드"`가 그대로 있어야 함. 한글 인자는 이스케이프해서 넘기거나 ASCII 패턴 사용.
- [ ] 실패 확인 → 구현 → 통과 확인.
- [ ] 구현 요점: 디자인 1절의 맞물림 설정 그대로. `tab-always-indent 'complete`, `text-mode-ispell-word-completion nil`, Eglot 후보에 `cape-wrap-buster`(`with-eval-after-load 'eglot`), `process-coding-system-alist`에 `rg` → `(utf-8-dos . utf-8-unix)`.
- [ ] 전체 테스트, 시작 경고 확인, 커밋(브랜치 `hgjo/w5-completion`).

### Task 2: Git (`init-git`)

**Files:** Create `user-lisp/init-git.el`, `test/init-git-test.el`

**Interfaces:**
- Produces: `(init-git-real-executable &optional SHIM-DIRECTORY)` → 문자열 또는 nil. scoop shim(`<dir>/git.shim`의 `path = "..."` 줄)을 해석해 실제 `git.exe` 경로를 반환, shim이 없으면 `(executable-find "git")`.

- [ ] **테스트**: `init-git-test-resolves-scoop-shim`(임시 폴더에 `git.shim` 작성 → 그 경로 반환), `init-git-test-falls-back-to-executable-find`, `init-git-test-key`(`C-x g`→`magit-status`), `init-git-test-magit-reads-repo`(임시 git 저장소에서 `(magit-toplevel)`이 그 경로, magit 없으면 skip), `init-git-test-executable-is-real`(Windows에서 `magit-git-executable`이 `shims` 폴더가 아님).
- [ ] 실패 확인 → 구현 → 통과 → 시작 경고 확인 → 커밋(브랜치 `hgjo/w6-git`).

### Task 3: C/Rust/Python/TS 코딩 (`init-prog`)

**Files:** Create `user-lisp/init-prog.el`, `test/init-prog-test.el`

**Interfaces:**
- Produces:
  - `init-prog-grammar-languages` (defcustom): `'(c cpp rust python typescript tsx bash)`.
  - `(init-prog-install-grammars)` (interactive): 없는 문법만 설치하고 설치한 언어 목록 반환. 문법 소스와 고정 리비전은 `treesit-language-source-alist`에 명시.
  - `(init-prog-ensure-eglot-version)`: ELPA Eglot이 1.26 미만이거나 없을 때만 설치(`package-install-upgrade-built-in` 바인딩). 이미 충족하면 아무것도 하지 않고 nil 반환.
  - `(init-prog-format-buffer)` (interactive, `C-c c f`): Python 모드는 `ruff format -`로 버퍼 포맷, 그 외는 `eglot-format-buffer`.
  - 키: `C-c c a` 코드 액션, `C-c c r` 이름 바꾸기(Eglot 1.25+의 `refactor`/`refactor-rename`, 없으면 `eglot-code-actions`/`eglot-rename`).
- Consumes: 없음(Task 4가 `bash` 문법을 이 목록에 의존하지만 함수는 쓰지 않음).

- [ ] **테스트**:
  - `init-prog-test-server-programs`: `python-ts-mode`→`("ty" "server")`, `rust-ts-mode`→rust-analyzer + `:check (:command "clippy")`, `c-ts-mode`→clangd, `typescript-ts-mode`→`("typescript-language-server" "--stdio")`.
  - `init-prog-test-enabled-modes`: `treesit-enabled-modes`에 c/c++/rust/python/typescript/tsx 모드 포함.
  - `init-prog-test-eglot-upgrade-is-noop-when-satisfied` (Review Focus 3): ELPA Eglot ≥ 1.26 설치 상태에서 `package-install`을 호출하지 않음(`cl-letf`로 호출 감지만, 동작은 실제 함수).
  - `init-prog-test-python-diagnostics` (ty·python 문법 필요): 임시 프로젝트의 `x: int = "s"` 파일을 열고 `eglot-ensure` → 서버 연결과 Flymake 진단 1개 이상을 최대 30초 대기.
  - `init-prog-test-c-diagnostics` (clangd·c 문법 필요): 문법 오류가 있는 `.c` 파일로 같은 확인.
  - `init-prog-test-ruff-format`: 지저분한 Python 버퍼 → `init-prog-format-buffer` 후 `ruff format` 결과와 같음.
  - `init-prog-test-missing-server-does-not-break-open` (Review Focus 2): `exec-path`에 ty가 없을 때 `.py` 파일 열기가 오류 없이 끝남.
- [ ] 실패 확인 → 구현 → 통과. 문법은 worktree에서 `init-prog-install-grammars`로 설치해 테스트.
- [ ] dape: `lldb-dap`(C/Rust), `debugpy`(Python) 구성. 실행 테스트는 하지 않고 `dape-configs`에 항목이 있는지만 확인.
- [ ] 시작 경고 확인 → 커밋(브랜치 `hgjo/w7-prog`).

### Task 4: Bash/PowerShell/Batch (`init-shell`)

**Files:** Create `user-lisp/init-shell.el`, `test/init-shell-test.el`

**Interfaces:**
- Produces:
  - `(init-shell-blinter-command FILE)` → 문자열(인용 포함).
  - `(init-shell-bat-run-command FILE)` → 문자열 `cmd.exe /d /c "<경로>"`.
  - `M-x init-shell-pwsh`, `M-x init-shell-git-bash`.
- Consumes: `bash` tree-sitter 문법(없으면 `sh-mode` 유지).

- [ ] **테스트**:
  - `init-shell-test-auto-modes`: `.sh`→bash-ts-mode(문법 있을 때)/sh-mode, `.ps1`→powershell-mode, `.bat`/`.cmd`→bat-mode.
  - `init-shell-test-bat-saved-as-cp949` (Review Focus 4): 경로에 공백과 한글이 있는 새 `.bat`에 한글을 넣어 저장 → 바이트가 cp949.
  - `init-shell-test-blinter-command-quotes-path` (Review Focus 4): 공백·한글 경로가 올바르게 인용됨.
  - `init-shell-test-blinter-runs` (blinter 필요): 문제가 있는 `.bat`에 실제 Blinter를 실행해 줄 번호가 포함된 출력.
  - `init-shell-test-bash-diagnostics` (bash-language-server·shellcheck·bash 문법 필요): `echo $foo` 스크립트에서 Eglot을 통해 ShellCheck 진단(SC2086) 수신.
  - `init-shell-test-bat-keys`: bat-mode에서 `C-c C-l`, `C-c C-c` 바인딩.
- [ ] 실패 확인 → 구현 → 통과 → 시작 경고 확인 → 커밋(브랜치 `hgjo/w8-shell`).
- [ ] PowerShell 언어 서버는 `M-x powershell-install-langserver`로 설치. 설치되어 있으면 진단 수신 테스트, 없으면 skip.

### Task 5: Org (`init-org`)

**Files:** Create `user-lisp/init-org.el`, `test/init-org-test.el`

**Interfaces:**
- Produces:
  - `(init-org-ensure-org-version)`: ELPA Org가 9.8.13 미만이거나 없을 때만 설치. 이미 충족하면 nil. 내장 Org가 이미 로드된 세션에서는 설치하지 않고 재시작 안내 경고.
  - `(init-org-jira-dashboard)` (interactive): `org-agenda-custom-commands`의 `"j"` 실행.
  - `C-c j` 메뉴에 `transient-append-suffix`로 `a`(`init-org-jira-dashboard`), `t`(`org-jira-update-worklogs-from-org-clocks`) 추가. `emacs-jira-bridge.el`은 수정하지 않음.
- Consumes: `emacs-jira-menu` (transient, `user-lisp/emacs-jira-bridge.el`), `org-jira-working-dir`.

- [ ] **테스트**:
  - `init-org-test-org-version` (ELPA Org 설치 시): `org-version` ≥ "9.8.13".
  - `init-org-test-upgrade-is-noop-when-satisfied` (Review Focus 3).
  - `init-org-test-dashboard-renders`: 임시 `org-jira-working-dir`에 TODO 이슈 하나와 최근 CLOCK 줄이 있는 파일 → `"j"` 에이전다 버퍼에 두 블록 제목과 그 이슈 제목이 보임.
  - `init-org-test-menu-suffixes`: `(transient-get-suffix 'emacs-jira-menu "a")`, `"t"` 존재.
  - `init-org-test-clock-persist`: `org-clock-persist` = `'history`.
- [ ] 실패 확인 → 구현 → 통과 → 시작 경고 확인 → 커밋(브랜치 `hgjo/w9-org`).

### Task 6: LLM (`init-llm`)

**Files:** Create `user-lisp/init-llm.el`, `test/init-llm-test.el`

**Interfaces:**
- Produces:
  - defcustom `init-llm-gateway-host` (nil 또는 문자열, 예 `"llm-gw.example.com"`), `init-llm-gateway-endpoint` (기본 `"/v1/chat/completions"`), `init-llm-gateway-models` (심볼 목록, 기본 nil), `init-llm-gateway-protocol` (기본 `"https"`).
  - `(init-llm-setup-backend)` → gptel 백엔드 또는 nil. 이름 `"사내 게이트웨이"`, 키는 `gptel-api-key-from-auth-source`(`machine <host>`).
  - `(init-llm-ensure-backend)` → 백엔드, 없으면 `user-error` "LLM 게이트웨이 주소가 없습니다. custom.el에 init-llm-gateway-host를 설정하세요."
  - 키 `C-c l l` 대화 버퍼, `C-c l s` 보내기, `C-c l r` 다시 쓰기, `C-c l m` 메뉴. 모두 먼저 `init-llm-ensure-backend` 호출.

- [ ] **테스트**:
  - `init-llm-test-no-host-gives-guidance` (Review Focus 5): 주소 nil에서 네 명령 모두 위 문구의 `user-error`.
  - `init-llm-test-backend-from-settings`: 가짜 주소·모델 → 백엔드의 host/endpoint/protocol/models 일치, `gptel-model`은 첫 모델.
  - `init-llm-test-key-from-authinfo`: 임시 authinfo(`machine llm-gw.example.com login apikey password test-key`) → 백엔드 키 조회 결과 `"test-key"`.
  - `init-llm-test-keys`: 네 키 바인딩.
- [ ] 실패 확인 → 구현 → 통과 → 시작 경고 확인 → 커밋(브랜치 `hgjo/w10-llm`).
- [ ] 실제 게이트웨이 호출은 미검증.

### Task 8: 한글 3벌식 390 입력 (`init-input`) — 추가 요구사항

**Files:** Create `user-lisp/init-input.el`, `test/init-input-test.el`

**Interfaces:**
- Produces:
  - `default-input-method` = `"korean-hangul390"` (Emacs 내장 3벌식 390 입력기).
  - 전환 키: `C-\`(기본), `S-SPC`, 한/영 키(Windows에서의 키 이름을 확인해 바인딩. 후보 `<kana>`, `<Hangul>`), 한자 키(`<kanji>`/`<Hangul_Hanja>`)는 `hangul-to-hanja-conversion`.
  - Windows OS IME와의 충돌 처리: Emacs 입력기를 켤 때 OS IME가 한국어 조합 상태면 이중 조합이 되므로, 가능한 API(예: `w32-set-ime-open-status`)를 확인해 Emacs 입력기 사용 중에는 OS IME를 닫는다. API가 없으면 docs에 안내.

- [ ] **테스트**:
  - `init-input-test-default-method`: `default-input-method` = `"korean-hangul390"`.
  - `init-input-test-390-layout`: 임시 버퍼에서 입력기를 켜고 `execute-kbd-macro`로 3벌식 390 키 시퀀스를 넣으면 기대한 음절이 입력됨(예: 390 배열에서 "한"과 "글"을 만드는 키 시퀀스를 hangul.el의 `hangul390-keymap`으로 계산해 확인).
  - `init-input-test-toggle-keys`: `S-SPC`와 한/영 키가 `toggle-input-method`에 바인딩.
  - `init-input-test-corfu-not-triggered-by-composition` 은 하지 않음(Task 1의 prog-mode 한정 설정으로 대응).
- [ ] 실패 확인 → 구현 → 통과 → 시작 경고 확인 → 커밋(브랜치 `hgjo/w11-input`).
- [ ] docs/usage.md에 넣을 안내 문구(한/영 키, OS IME를 영문으로 둘 것)를 커밋 메시지나 보고에 포함.

### Task 9: 기본 글꼴 Monoplex KR Nerd Font (`init-font`) — 추가 요구사항

**Files:** Create `user-lisp/init-font.el`, `test/init-font-test.el`

**Interfaces:**
- Produces:
  - defcustom `init-font-family` = `"Monoplex KR Nerd Font"` (설치 확인됨: Regular/Bold/Italic/BoldItalic, `%LOCALAPPDATA%\Microsoft\Windows\Fonts` 또는 `%WINDIR%\Fonts`), defcustom `init-font-height` = `110`.
  - `(init-font-apply &optional FRAME)`: 그래픽 프레임이고 `(find-font (font-spec :family init-font-family))`가 있을 때만 `default`·`fixed-pitch` face와 한글(`'hangul`) fontset을 이 글꼴로 설정하고 t 반환. 글꼴이 없으면 경고 없이 nil(다른 PC에서 시작이 깨지지 않게).
  - 데몬/`emacsclient -c`에서도 적용되도록 `server-after-make-frame-hook`(또는 `after-make-frame-functions`)에 연결. 시작 시 깜빡임을 줄이려면 `default-frame-alist`의 `font` 항목도 고려.
- [ ] **테스트**(batch에는 그래픽 프레임이 없음):
  - `init-font-test-defaults`: 두 defcustom 기본값.
  - `init-font-test-noop-without-graphic-frame`: batch에서 `init-font-apply`가 오류 없이 nil.
  - `init-font-test-hooked-for-new-frames`: 새 프레임 훅에 등록됨.
  - `init-font-test-real-gui` (Windows에서 GUI Emacs를 잠깐 띄울 수 있으면): `runemacs`/`emacs`를 `--init-directory`로 띄워 `(face-attribute 'default :family)`가 `"Monoplex KR Nerd Font"`이고 한글 문자 `?한`의 실제 글꼴(`font-at`)도 같은 family인지 파일로 기록한 뒤 종료. 화면이 잠깐 뜨는 테스트이므로 `:tags '(:gui)`를 달고 기본 실행에서는 환경 변수 `EMACS_TEST_GUI=1`일 때만 실행.
- [ ] 실패 확인 → 구현 → 통과 → 시작 경고 확인 → 커밋(브랜치 `hgjo/w12-font`).

### Task 7: 통합 (코디네이터)

- [x] 브랜치 8개(Task 1~6, 8, 9)를 순서대로 `main`에 `--no-ff` 머지.
- [x] 본 작업 디렉터리에서 실제 시작(패키지 설치), `init-prog-install-grammars`, PowerShell 언어 서버 설치.
- [x] 전체 테스트 통과, 시작 경고 없음, 시작 시간 측정 비교.
- [x] README/docs 갱신(새 기능, 키, 설정 방법).
- [x] 푸시(사전 승인됨).

## 구현 결과 (2026-12-07)

모든 Task를 구현했고, 통합 브랜치(`hgjo/w13-integration`)에서 교차 모듈 문제와 리뷰 지적 사항을 고친 뒤 `main`에 합쳤다.

**계획과 달라진 점**

- **use-package `:ensure`의 실행 시점.** Emacs 31은 패키지 활성화와 MELPA 등록 전에 `user-lisp/`를 byte-compile하므로, `:ensure`가 컴파일할 때 한 번만 실행되고 `.elc`에 남지 않는다. 각 모듈은 `use-package` 식을 로드 시점에 펼친다(`eval` 또는 모듈 전용 매크로). `user-lisp-test.el`은 모듈마다 새 `emacs -Q`에서 컴파일해, 경고가 나거나 ELPA로 대체되는 내장 패키지(xref, eglot, flymake, jsonrpc, project, org)를 컴파일 중에 로드하면 실패한다.
- **TypeScript 서버.** 설치된 `tsc` 7.0.2는 네이티브 구현이라 tsserver가 없어 typescript-language-server가 시작되지 않는다. `init-prog-typescript-contact`가 버퍼 위치에서 가장 가까운 `node_modules/typescript`를 보고, TypeScript 5·6이면 typescript-language-server, 아니면 `tsc --lsp --stdio`를 쓴다. tsc 7이 AppData 전체 감시를 요청해 수 분 동안 멈추던 문제와, ty가 전역 site-packages를 감시해 서버 종료 때마다 약 5초 멈추던 문제는 TypeScript·Python 서버에 한해 프로젝트 밖 감시를 거절해 해결했다(`init-prog-project-only-watch-modes`). 다른 서버는 Eglot 기본값을 유지한다.
- **clangd.** `compile_commands.json`이 없을 때 MSVC 대상으로 검사해 표준 헤더를 찾지 못하므로, Windows에서 gcc가 있으면 gcc 대상(`gcc -dumpmachine`, 이 PC는 `x86_64-w64-mingw32`)을 기본 플래그로 준다. `--query-driver`는 PATH에 있는 gcc 폴더의 `gcc.exe`/`g++.exe`만 허용한다(저장소가 지정한 임의의 컴파일러를 실행하지 않도록).
- **추가 모듈.** `init-modules`(모듈 로더, 실패를 경고로), `init-package`(MSYS gpg의 `--homedir` 경로 변환. 없으면 GNU ELPA 서명 확인이 실패함), `init-quickstart`(`package-quickstart`로 시작 6.6초 → 약 0.85초. 시작 중 설치로 인한 갱신은 시작 뒤로 미루고, 갱신이 사라진 경우 다음 시작에서 복구).
- **ripgrep 출력 인코딩.** rg/fd 출력은 `(utf-8-dos . locale)`로 읽는다(검색어 인자는 cp949로 넘김). Emacs 31의 xref ripgrep 명령은 `xargs`를 쓰는데 Windows PATH에는 없으므로 Git for Windows의 `xargs.exe`를 찾아 쓴다.
- **dape.** Python 디버깅의 `runInTerminal` 실행 인자는 cp949로 인코딩해, 한글 경로 프로젝트에서도 실행된다.
- **실행 중 생기는 비밀 파일.** `request/`(Jira 세션 쿠키), `server/`(emacsclient 키), `projects.eld`, `org-persist/` 등을 `.gitignore`에 추가하고 `test/gitignore-test.el`로 확인한다.

**검증**

- 전체 테스트: `emacs -Q --batch -l test/run-tests.el` 통과(`EMACS_TEST_GUI=1`, `EMACS_TEST_NETWORK=1` 포함).
- 새로 클론한 복사본: 첫 시작에 패키지 설치 후 경고 없음, 이후 시작 약 0.9초, 경고 없음.
- 시작 시간: 이 작업 전 약 0.69초 → 모듈 8개 추가 후 약 0.85초.

**미검증·미대응으로 남은 것**

- 실제 Jira DC로 작업 로그 전송(`init-org-send-worklogs`).
- 원격(TRAMP) 폴더에서 `C-x p g`: xargs 절대 경로 치환이 원격에도 적용되어 동작하지 않을 수 있음.
- 실제 사내 LLM 게이트웨이 호출(로컬 가짜 OpenAI 호환 서버로 요청·인증 헤더·스트리밍·한글만 확인).
- Windows의 Microsoft 한국어 IME가 켜진 상태에서 한/영 키가 Emacs로 전달되는지는 IME 설정에 따라 다름(사용 문서에 안내).

**남은 작업(로드맵 3단계)**: 코딩 에이전트(agent-shell), 대형 C 코드용 citre.
