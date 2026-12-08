# 편집 키·최근 파일·시작 시간·코딩 에이전트·citre 구현 계획

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 한 손 붙여넣기·실행 취소 키, 최근 파일 시작 화면, 동작을 바꾸지 않는 시작 시간 단축, agent-shell 코딩 에이전트(Claude Code·Gemini CLI·회사 게이트웨이용 Qwen Code), Eglot에 이어지는 citre를 추가하고 저장소를 정리한다.

**Architecture:** 기능마다 `user-lisp/init-<영역>.el` 모듈과 `test/init-<영역>-test.el` 한 쌍을 더하고 `init-feature-modules`에 등록한다. 시작 시간은 `early-init.el`, `emacs-jira-bridge.el`(메뉴를 새 파일로 분리), `init-org.el`을 고친다. 모든 작업은 브랜치 하나(`hgjo/w17-editing-startup-agents`)에서 Task마다 커밋하고 끝에 `main`에 `--no-ff` 머지한다.

**Tech Stack:** GNU Emacs 31.1 (Windows 11, 한국어 키보드, cp949 콘솔), package.el + use-package, ERT, GNU ELPA(vundo, citre는 MELPA/NonGNU 중 설치되는 곳), MELPA(agent-shell, acp, shell-maker), npm 전역(@agentclientprotocol/claude-agent-acp, @qwen-code/qwen-code), universal-ctags.

**Spec:** `docs/superpowers/specs/2026-12-08-editing-startup-agents-design.md`

## Global Constraints

- 모든 `.el` 첫 줄: `;;; <파일명> --- <설명> -*- lexical-binding: t; coding: utf-8; -*-`. 줄바꿈 LF. 모듈은 `(provide '<이름>)`으로 끝남.
- `when-let`/`if-let` 금지(`when-let*`/`if-let*`). `user-lisp-test-modules-compile-without-warnings`가 경고를 실패로 처리함.
- 공개 심볼 접두사 `init-<영역>-`, 내부 `init-<영역>--`. 주석은 한국어 "~함" 종결.
- 패키지는 `use-package :ensure t`를 기존 모듈처럼 `(eval '(use-package ...) t)`로 로드 시점에 펼치고, `:commands`/`:bind`/`:defer`로 처음 쓸 때 로드. 컴파일 중 ELPA 대체 내장 패키지(xref, eglot, flymake, jsonrpc, project, org)를 로드하지 않음.
- 패키지·외부 도구가 없으면 테스트는 `skip-unless`. 패키지 테스트는 `test-helper-initialize-packages` 사용. 네트워크 접속 없음.
- 시작할 때 `*Warnings*`가 생기면 실패. 확인: `emacs --batch --init-directory=<루트> --user "" --eval '(princ (if (get-buffer "*Warnings*") (with-current-buffer "*Warnings*" (buffer-string)) "clean"))'`
- 전체 테스트: `emacs -Q --batch -l test/run-tests.el` (종료 코드 0). 파일 하나: `emacs -Q --batch -l test/<파일> -f ert-run-tests-batch-and-exit`.
- 기존 키 `C-w`, `M-w`, `C-y`, `C-/`, `C-?`, `C-M-_`, `C-x u`(vundo로 바꾸지 않음, 아래 Task 1) 동작 유지.
- API 키는 환경 변수·인자로만 전달하고 파일(저장소·홈 설정 포함)·로그·`*Messages*`에 남기지 않음.
- 커밋 메시지 끝에 `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- 문서 갱신은 `AGENTS.md` 규칙을 따름: 각 Task가 자기 기능의 README·`docs/usage.md`·`docs/update.md` 갱신을 같은 커밋에 넣고, `AGENTS.md`의 완료 확인 목록을 통과해야 Task 완료.
- `init-feature-modules` 최종 값: `'(init-font init-input init-editing init-completion init-recent init-git init-prog init-tags init-shell init-org init-llm init-agent)`. 각 Task는 자기 모듈을 이 순서 위치에 넣고 `test/init-modules-test.el`의 기대값도 함께 고침.

## Review Focus

1. 다른 프로그램에서 복사한 뒤 `M-z` → 시스템 클립보드 내용이 붙고, 바로 `M-y`를 누르면 이전 kill로 바뀌어야 함. (Task 1 테스트 `init-editing-test-m-z-then-m-y`)
2. 최근 목록에 지워진 파일이 있음 → 시작 화면에 나오지 않아야 하고, 화면을 여는 데 오류가 없어야 함. (Task 2 `init-recent-test-skips-missing-files`)
3. 한글·공백이 든 경로(`D:/작업 폴더/메모.txt`) → 시작 화면에 그대로 보이고 숫자 키로 열려야 함. (Task 2 `init-recent-test-korean-path`)
4. 명령줄로 파일을 주고 시작 → 그 파일만 보이고 최근 파일 화면이 창을 나누거나 앞을 가리면 안 됨. (Task 2 `init-recent-test-not-shown-with-file`)
5. 게이트웨이 호스트에 포트가 있음(`llm-gw.example.com:8443`) → `OPENAI_BASE_URL`이 `https://llm-gw.example.com:8443/v1`이고, 키는 `*Messages*`에 없어야 함. (Task 5 `init-agent-test-qwen-port-and-no-key-leak`)

---

### Task 1: 편집 키 (`init-editing`)

**Files:**
- Create: `user-lisp/init-editing.el`, `test/init-editing-test.el`
- Modify: `user-lisp/init-modules.el` (목록), `test/init-modules-test.el` (기대값)

**Interfaces:**
- Produces: 전역 키 `M-z`→`yank`, `M-Z`→`zap-to-char`, `C-z`→`undo`, `C-S-z`→`undo-redo`, `C-c u`→`vundo`(지금 비어 있는 키). `C-x u`는 `undo` 그대로.

- [x] **Step 1: 브랜치 생성** — `git switch -c hgjo/w17-editing-startup-agents` (main 최신 커밋에서).
- [x] **Step 2: 실패하는 테스트 작성** (`test/init-editing-test.el`)
  - `init-editing-test-keys`: `(keymap-global-lookup "M-z")`가 `yank`, `"M-Z"`가 `zap-to-char`, `"C-z"`가 `undo`, `"C-S-z"`가 `undo-redo`, `"C-c u"`가 `vundo`, `"C-y"`가 `yank`, `"M-w"`가 `kill-ring-save`, `"C-/"`가 `undo`, `"C-x u"`가 `undo`.
  - `init-editing-test-m-z-then-m-y`: 임시 버퍼에서 `kill-new "first"`, `kill-new "second"` 후 `execute-kbd-macro (kbd "M-z")` → 버퍼가 `"second"`, 이어서 `(kbd "M-y")` → 버퍼가 `"first"`. (`interprogram-paste-function`은 nil로 let 바인딩)
  - `init-editing-test-undo-redo`: 버퍼에 `"a"` 삽입·`undo-boundary`·`"b"` 삽입 후 `C-z` 매크로 → `"a"`, `C-g` 없이 `C-S-z` → `"ab"`. (`buffer-undo-list` 활성화, `transient-mark-mode` 무관)
  - `init-editing-test-korean-input-method`: `(activate-input-method "korean-hangul390")` 상태에서 `M-z`가 여전히 붙여넣기(첫 테스트와 같은 확인).
- [x] **Step 3: 실행해 실패 확인** — `emacs -Q --batch -l test/init-editing-test.el -f ert-run-tests-batch-and-exit` → 키 조회가 nil이어서 FAIL.
- [x] **Step 4: 구현** — `keymap-global-set`으로 위 키 지정. vundo는 `(eval '(use-package vundo :ensure t :commands vundo :bind ("C-c u" . vundo)) t)`. 모듈 주석에 `C-Insert`/`S-Insert`/`S-Delete` 기본 키 언급. `init-feature-modules`에 `init-editing` 추가(Global Constraints 순서).
- [x] **Step 5: 통과 확인** — 같은 명령 PASS, 전체 테스트 PASS, 시작 경고 `clean`.
- [x] **Step 6: 문서** — usage.md에 편집 키 절(새 절, 목차 연결: `M-z`, `M-Z`, `C-z`, `C-S-z`, `C-c u`, 기본 `C-Insert`/`S-Insert`/`S-Delete`)과 단축키 요약, README 기능 표·디렉터리 구조, update.md 2절(vundo).
- [x] **Step 7: 커밋** — 위 파일과 문서 → `Add one-hand paste and undo/redo keys with vundo`.

### Task 2: 최근 파일 시작 화면 (`init-recent`)

**Files:**
- Create: `user-lisp/init-recent.el`, `test/init-recent-test.el`
- Modify: `user-lisp/init-modules.el`, `test/init-modules-test.el`

**Interfaces:**
- Produces:
  - `init-recent-display-count` (defcustom, 기본 20), `init-recent-buffer-name` (defconst `"*최근 파일*"`).
  - `(init-recent-files) → list of string`: `recentf-list`에서 존재하는 로컬 파일만, 앞에서부터 최대 `init-recent-display-count`개.
  - `(init-recent-show) → buffer` (interactive, `C-c r`): 버퍼를 만들어 보여 주고 반환.
  - `(init-recent--should-show-at-startup-p buffer) → boolean`: `noninteractive`가 아니고 `(daemonp)`가 아니며 BUFFER가 파일을 방문하지 않는 `*scratch*`일 때 t.
  - `init-recent-mode` (special-mode 파생): `1`~`9`,`0` → 1~10번 열기, `RET`/마우스 → 그 줄 파일 열기, `g` 새로 고침, `q` 닫기.
- Consumes: `consult-recent-file` (init-completion이 설치한 consult, autoload).

- [ ] **Step 1: 실패하는 테스트 작성** (`test/init-recent-test.el`, 임시 폴더에 실제 파일 생성)
  - `init-recent-test-recentf-settings`: 모듈 로드 후 `recentf-mode`가 켜짐, `recentf-max-saved-items` = 50, `recentf-exclude`가 `elpa/x.el`, `org-jira/PROJ.org`, `/ssh:host:/a`, `(temporary-file-directory 아래 파일)`, `.git/COMMIT_EDITMSG`를 제외함(`recentf-include-p`로 확인).
  - `init-recent-test-limits-to-20`: 파일 25개를 `recentf-list`에 두면 `(length (init-recent-files))` = 20이고 순서 유지.
  - `init-recent-test-skips-missing-files`: 지운 파일이 목록에서 빠지고 `init-recent-show`가 오류 없음.
  - `init-recent-test-korean-path`: `작업 폴더/메모.txt` 경로가 버퍼 텍스트에 그대로 나오고, 버퍼에서 `1` 키 매크로로 그 파일이 열림(`buffer-file-name` 비교).
  - `init-recent-test-keys-11th`: 11번째 파일 줄로 이동해 `RET` → 그 파일이 열림. 숫자 키는 10개까지(`0`=10번).
  - `init-recent-test-empty`: `recentf-list` nil → 버퍼에 빈 목록 안내 문구가 있고 오류 없음.
  - `init-recent-test-global-keys`: `C-x C-r` → `consult-recent-file`, `C-c r` → `init-recent-show`.
  - `init-recent-test-startup-predicate`: `noninteractive` t면 nil, `*scratch*`이고 `noninteractive` nil(let 바인딩)이면 t, 파일 방문 버퍼면 nil.
  - `init-recent-test-not-shown-with-file`: 하위 프로세스 `emacs --batch --init-directory=<루트> --user "" <임시파일>` 후 `(get-buffer "*최근 파일*")`가 nil(batch 기본 확인). `EMACS_TEST_GUI=1`일 때만: GUI로 `emacs --init-directory=<루트> <임시파일> -l <결과기록.el>`을 실행하고, 결과기록.el이 `emacs-startup-hook` 뒤(`run-at-time 1`)에 창 목록의 버퍼 이름을 결과 파일에 쓰고 종료 → 창이 1개이고 그 버퍼가 임시파일. 같은 방식으로 파일 없이 시작하면 `*최근 파일*`이 보이는지도 확인(`init-recent-test-shown-without-file`).
- [ ] **Step 2: 실패 확인** — 단일 파일 실행 FAIL.
- [ ] **Step 3: 구현** — `recentf`는 `(recentf-mode 1)`을 `after-init-hook`에서 켬. 시작 화면은 `emacs-startup-hook`에서 `(init-recent--should-show-at-startup-p (window-buffer))`이면 `init-recent-show`로 전환(`initial-buffer-choice`는 쓰지 않음: 명령줄 파일과 창을 나누고 emacsclient에도 적용되기 때문). 시작 화면이 보일 때는 `inhibit-startup-screen`을 t로 둠. 줄마다 파일 경로를 텍스트 속성으로 저장. 머리 줄에 `C-x C-r: 전체 검색`.
- [ ] **Step 4: 통과 확인** — 단일·전체 테스트 PASS, 시작 경고 `clean`.
- [ ] **Step 5: 문서** — usage.md 최근 파일 절(시작 화면 키, 띄우지 않는 경우, `C-x C-r`, `C-c r`)과 단축키 요약, README 기능 표·디렉터리 구조.
- [ ] **Step 6: 커밋** — `Show the 20 most recent files at startup with C-x C-r search`.

### Task 3: 시작 시간 단축

**Files:**
- Modify: `early-init.el`, `user-lisp/emacs-jira-bridge.el:3-8,352-374`, `user-lisp/init-org.el:13,262-270`, `test/init-org-test.el:380-390`
- Create: `user-lisp/emacs-jira-bridge-menu.el`, `test/startup-test.el`

**Interfaces:**
- Produces: 피처 `emacs-jira-bridge-menu`(transient 메뉴 `emacs-jira-menu` 정의). `emacs-jira-bridge.el`은 `(autoload 'emacs-jira-menu "emacs-jira-bridge-menu" nil t)`만 두고 `dired`·`transient`·`browse-url`을 최상단에서 require하지 않음. `emacs-jira-setup-global-keybindings`는 그대로.
- Consumes: `init-org--add-jira-menu-suffixes`는 `(with-eval-after-load 'emacs-jira-bridge-menu ...)`에서 실행.

- [ ] **Step 1: 기준 측정** — 고치기 전 batch `emacs-init-time` 3회(`emacs --batch --init-directory=<루트> --user "" --eval '(princ (emacs-init-time "%.3f"))'`)와 GUI 3회(`runemacs --init-directory=<루트> --eval '(run-at-time 1 nil (lambda () (append-to-file (format "%s\n" (emacs-init-time "%.3f")) nil "<스크래치>/gui-time.txt") (kill-emacs)))'`) 기록.
- [ ] **Step 2: 실패하는 테스트 작성** (`test/startup-test.el`, 하위 프로세스로 실제 init 실행)
  - `startup-test-heavy-features-not-loaded`: 시작 후 `(featurep 'transient)`, `(featurep 'dired)`가 모두 nil.
  - `startup-test-browse-url-programs`: 시작 후 `browse-url-firefox-program` = `"firefox"`, `browse-url-chrome-program` = `"chromium"`, `browse-url-chromium-program` = `"chromium"`, `browse-url-text-browser` = `"lynx"`, 그리고 `browse-url-browser-function`이 `-Q`로 띄운 Emacs의 값과 같음.
  - `startup-test-jira-menu-still-works`: 시작 후 `(keymap-global-lookup "C-c j")`가 `emacs-jira-menu`, `(require 'emacs-jira-bridge-menu)` 뒤 `(transient-get-suffix 'emacs-jira-menu "a")`, `"t"`, `"w"`가 모두 non-nil(Org 항목 포함, 순서는 기존 테스트가 확인).
  - `init-org-test.el`의 메뉴 테스트는 먼저 `(require 'emacs-jira-bridge-menu)` 하도록 고침.
- [ ] **Step 3: 실패 확인** — `startup-test-heavy-features-not-loaded` FAIL(지금은 transient·dired 로드됨).
- [ ] **Step 4: 구현**
  - `early-init.el`: 위 네 변수를 `setq`로 미리 지정(설명 주석: Emacs 31.1 browse-url.el이 로드 시 PATH 검색, Windows는 `browse-url-default-windows-browser`를 씀, 값은 검색 실패 시 기본값과 같음).
  - `emacs-jira-bridge.el`: `transient-define-prefix`를 새 파일로 옮기고 require 정리. 필요한 함수는 `declare-function`.
  - `init-org.el`: `(require 'transient)` 제거, `transient-get-suffix`/`transient-append-suffix`는 `declare-function`, 마지막 호출을 `with-eval-after-load 'emacs-jira-bridge-menu`로.
- [ ] **Step 5: 통과 확인** — 전체 테스트 PASS(`emacs-jira-test`, `init-org-test` 포함), 시작 경고 `clean`, GUI에서 `C-c j`로 메뉴가 열리고 `a`/`t` 항목이 보임(수동 확인).
- [ ] **Step 6: 문서** — README 디렉터리 구조(`emacs-jira-bridge-menu.el`)와 "시작 성능" 행의 시간(이 Task의 측정값, 최종값은 Task 6에서 다시 갱신), usage.md의 처음 시작 설명에 바뀐 점이 있으면 반영.
- [ ] **Step 7: 커밋** — `Skip browse-url PATH scan and load the Jira menu on first use`.

### Task 4: citre를 Eglot 뒤에 잇기 (`init-tags`)

**Files:**
- Create: `user-lisp/init-tags.el`, `test/init-tags-test.el`
- Modify: `user-lisp/init-modules.el`, `test/init-modules-test.el`, `.gitignore`(`tags`, `.tags` 등 citre 기본 tags 파일 이름 추가), `test/gitignore-test.el`

**Interfaces:**
- Produces:
  - `init-tags-modes` (defcustom, `'(c-ts-mode c++-ts-mode c-mode c++-mode)`).
  - `(init-tags-xref-backend) → 'init-tags 또는 nil`: `init-tags-modes` 버퍼에서 `'init-tags`.
  - xref 백엔드 `init-tags`의 `cl-defmethod`: `xref-backend-identifier-at-point`, `xref-backend-definitions`, `xref-backend-references`, `xref-backend-identifier-completion-table`. 각 메서드는 Eglot이 이 버퍼를 관리하면(`eglot-managed-p`) Eglot 백엔드(`'eglot`) 결과를 먼저 구하고, 비었거나 Eglot이 없으면 citre 백엔드(`'citre`) 결과를 반환. citre 쪽 식별자는 Eglot 식별자 문자열을 그대로 넘기지 말고, 점(point)에서 구한 경우 citre의 `xref-backend-identifier-at-point`로 다시 구함. tags 파일이 없어 citre가 오류를 내면 빈 결과.
  - 훅: 모드 훅과 `eglot-managed-mode-hook`에서 `(add-hook 'xref-backend-functions #'init-tags-xref-backend nil t)` — Eglot이 자기 백엔드를 버퍼 로컬 맨 앞에 넣은 뒤에도 `init-tags`가 맨 앞에 오도록.
- Consumes: citre(`(eval '(use-package citre :ensure t :defer t) t)`, `citre-config`는 쓰지 않음 — 자동 활성화 대신 위 백엔드가 호출).

- [x] **Step 1: 실패하는 테스트 작성** — 가짜 백엔드 두 개(`init-tags-test-eglot`, `init-tags-test-citre`)를 `cl-defmethod`로 정의하고 `cl-letf`로 `init-tags--primary-backend`/`init-tags--fallback-backend`(내부 함수, 백엔드 심볼 반환)를 바꿔 끼움:
  - `init-tags-test-primary-wins`: 둘 다 결과가 있으면 primary 결과만.
  - `init-tags-test-fallback-when-empty`: primary 빈 목록 → fallback 결과. definitions와 references 둘 다.
  - `init-tags-test-fallback-error-is-empty`: fallback이 `error` → 빈 목록, 오류 없음.
  - `init-tags-test-backend-first`: `c-ts-mode` 버퍼(문법 없으면 `c-mode`)에서 `(xref-find-backend)`가 `init-tags`.
  - `init-tags-test-real-ctags` (skip unless `ctags`·citre 있음): 임시 C 프로젝트(`a.c`에 `int foo(void)`, `b.c`에서 호출)에 `ctags -R`로 tags 생성, Eglot 없이 `xref-backend-definitions`가 `a.c`의 위치를 반환.
- [x] **Step 2: 실패 확인.**
- [x] **Step 3: 구현** — 위 Interfaces 그대로. `M-.`/`M-?`는 xref 기본 키를 그대로 씀.
- [x] **Step 4: 통과 확인** — 단일·전체 PASS, 시작 경고 `clean`, `init-prog-test`의 Eglot 테스트가 깨지지 않음.
- [x] **Step 5: 문서** — usage.md 10절에 citre(tags 만들기 `M-x citre-update-this-tags-file`, `M-.`/`M-?`가 Eglot 다음 citre로 이어지는 동작), README 기능 표·디렉터리 구조·진행 상황(citre 완료), update.md 2절(citre).
- [x] **Step 6: 커밋** — `Fall back from Eglot to citre tags for C/C++ xref`.

### Task 5: 코딩 에이전트 (`init-agent`)

**Files:**
- Create: `user-lisp/init-agent.el`, `test/init-agent-test.el`
- Modify: `user-lisp/init-llm.el`(공개 함수 2개 추가), `test/init-llm-test.el`, `user-lisp/init-modules.el`, `test/init-modules-test.el`

**Interfaces:**
- Produces (init-llm):
  - `(init-llm-gateway-base-url) → string 또는 nil`: `(concat init-llm-gateway-protocol "://" host (string-remove-suffix "/chat/completions" init-llm-gateway-endpoint))`. 호스트가 없으면 nil.
  - `(init-llm-gateway-api-key) → string`: `auth-source-pick-first-password :host host :user "apikey"`. 없으면 기존과 같은 문구의 `user-error`. 호스트가 없으면 `init-llm-missing-host-message`로 `user-error`. gptel 경로(`init-llm--api-key`)는 바꾸지 않음.
- Produces (init-agent):
  - `init-agent-definitions` (defcustom, alist `(이름 . 시작함수)`): `(("Claude Code" . init-agent-start-claude-code) ("Gemini CLI" . init-agent-start-gemini) ("Qwen Code (회사 게이트웨이)" . init-agent-start-qwen))`. 나중에 게이트웨이용 Claude Code를 항목 하나로 추가할 수 있는 구조.
  - `(init-agent-start) ` (interactive, `C-c a`): `completing-read`로 고르고 해당 함수 호출.
  - `(init-agent--require-executable program install-hint)`: `executable-find` 실패 시 `user-error "%s이(가) 없습니다. 설치: %s"`.
  - `init-agent-start-claude-code`: `claude-agent-acp` 확인(설치 안내 `npm install -g @agentclientprotocol/claude-agent-acp`), `agent-shell-anthropic-authentication`을 `(agent-shell-anthropic-make-authentication :login t)`로 두고 `agent-shell-anthropic-start-claude-code`.
  - `init-agent-start-gemini`: `gemini` 확인, `:login t` 인증, `agent-shell-google-start-gemini`. 설치된 gemini의 ACP 플래그(`--experimental-acp` 또는 `--acp`)를 `gemini --help`로 확인해 `agent-shell-google-gemini-acp-command`가 맞는지 점검.
  - `(init-agent--qwen-environment) → list of "NAME=VALUE"`: `OPENAI_BASE_URL`(=`init-llm-gateway-base-url`), `OPENAI_MODEL`(=`(symbol-name (car init-llm-gateway-models))`). 키는 넣지 않음. 모델이 없으면 `user-error "init-llm-gateway-models에 모델을 설정하세요"`.
  - `init-agent-start-qwen`: `qwen` 확인(안내 `npm install -g @qwen-code/qwen-code`), `let`으로 `agent-shell-qwen-environment`(`agent-shell-make-environment-variables`로 위 값)과 `agent-shell-qwen-authentication`(`(agent-shell-qwen-make-authentication :openai-api-key <키>)`, 함수 값을 받으면 `#'init-llm-gateway-api-key`)을 바인딩하고 `agent-shell-qwen-start`. 전역 변수에 키를 저장하지 않음.
- Consumes: agent-shell(MELPA, `(eval '(use-package agent-shell :ensure t :defer t) t)`; 시작 함수 안에서 필요한 하위 파일을 `require`).

- [x] **Step 1: 외부 도구 설치(승인됨)** — `npm install -g @agentclientprotocol/claude-agent-acp @qwen-code/qwen-code` 후 `claude-agent-acp --help`, `qwen --version`이 실행되는지 확인. Qwen Code가 키를 파일에 써야만 동작하면 여기서 멈추고 사용자에게 보고.
- [x] **Step 2: 실패하는 테스트 작성**
  - `init-llm-test-base-url`: host `"llm-gw.example.com"` → `"https://llm-gw.example.com/v1"`, endpoint `"/api/v1/chat/completions"` → `".../api/v1"`, host nil → nil.
  - `init-llm-test-gateway-api-key`: 임시 authinfo(`machine llm-gw.example.com login apikey password sk-test`)로 `"sk-test"`, 항목 없으면 `user-error`.
  - `init-agent-test-key`: `(keymap-global-lookup "C-c a")` = `init-agent-start`.
  - `init-agent-test-qwen-environment`: `OPENAI_BASE_URL=https://llm-gw.example.com/v1`, `OPENAI_MODEL=model-a` 포함, `sk-test` 미포함.
  - `init-agent-test-qwen-port-and-no-key-leak`: 호스트 `llm-gw.example.com:8443` → base URL `https://llm-gw.example.com:8443/v1`. `agent-shell-qwen-start`를 `cl-letf`로 바꿔 그 시점의 `agent-shell-qwen-environment`·`agent-shell-qwen-authentication`을 기록 → 인증에 키가 전달되고, 실행 뒤 `*Messages*`에 `sk-test`가 없고, 호출 뒤 전역 `agent-shell-qwen-authentication`이 바뀌지 않음.
  - `init-agent-test-missing-host`: host nil → `user-error`, 메시지가 `init-llm-missing-host-message`.
  - `init-agent-test-missing-executable`: `executable-find`를 nil로 → `user-error` 메시지에 `npm install -g @qwen-code/qwen-code`.
  - agent-shell이 없으면 시작 함수 테스트는 skip(환경·키 테스트는 agent-shell 없이 동작해야 함).
- [x] **Step 3: 실패 확인.**
- [x] **Step 4: 구현** — 위 Interfaces. agent-shell 변수·함수는 설치된 소스에서 이름을 확인(조사 시점: `agent-shell-qwen-environment`, `agent-shell-qwen-authentication`, `agent-shell-qwen-make-authentication`, `agent-shell-make-environment-variables`, `agent-shell-qwen-start`, `agent-shell-anthropic-start-claude-code`, `agent-shell-google-start-gemini`).
- [x] **Step 5: 통과 확인** — 단일·전체 PASS, 시작 경고 `clean`, 시작 시 `agent-shell`이 로드되지 않음(`startup-test`에 `(featurep 'agent-shell)` nil 확인 추가).
- [ ] **Step 6: 수동 확인** — GUI에서 `C-c a` → Claude Code, Gemini CLI가 각각 대화 버퍼를 열고 한글 질문에 응답(개인 계정). 가능하면 로컬 가짜 OpenAI 호환 서버(init-llm 테스트의 것)로 Qwen Code 연결 확인, 안 되면 미검증으로 기록. — 진행: Qwen Code는 가짜 주소(`http://127.0.0.1:9`)로 ACP 연결·openai 인증·세션 생성까지 확인(대화는 보내지 않음, `~/.qwen`에 키 없음). Claude Code·Gemini CLI의 GUI 대화 확인은 남음.
- [x] **Step 7: 문서** — usage.md 새 절 "코딩 에이전트"(`C-c a`, npm 설치, Claude·Gemini 첫 로그인, 회사 게이트웨이는 13절 gptel 설정 공용, 미검증: 실제 게이트웨이의 Qwen 호출)와 목차·단축키 요약, README 기능 표·디렉터리 구조·진행 상황(agent-shell 완료)·미검증 문장, update.md 2절(agent-shell)·4절(npm 전역 도구 업데이트).
- [x] **Step 8: 커밋** — `Add agent-shell with Claude Code, Gemini CLI and gateway Qwen Code`.

### Task 6: 측정·문서 대조·통합

**Files:**
- Modify: `README.md`, `docs/usage.md`, `docs/superpowers/plans/2026-12-08-editing-startup-agents.md`(구현 결과 절), `docs/superpowers/plans/2026-12-07-modern-stack.md`(Task 0~6, 8~9 체크박스 `[x]`)

- [ ] **Step 1: 최종 측정** — Task 3 Step 1과 같은 방법으로 batch·GUI 각 3회. 시작 시간이 기준보다 늘었으면 원인을 찾아 고친 뒤 다시 측정.
- [ ] **Step 2: 문서 대조** — 기능별 문서는 각 Task에서 이미 갱신됨. 여기서는 최종 시작 시간을 README에 반영하고, `AGENTS.md` 완료 확인 목록으로 문서 전체를 코드와 대조(키·명령 이름, 목차 앵커, 미검증 항목). 이 계획의 "구현 결과" 절 작성.
- [ ] **Step 3: 전체 확인** — 전체 테스트(`EMACS_TEST_GUI=1` 포함) PASS, 시작 경고 `clean`.
- [ ] **Step 4: 커밋 후 머지** — 문서 커밋, `git switch main && git merge --no-ff hgjo/w17-editing-startup-agents`. 푸시는 사용자 확인 후.

### Task 7: 저장소 정리 (실행 직전 사용자 확인 필수)

- [ ] **Step 1: 목록 확인** — `git branch --merged main`, `git branch -r --merged main`, `git worktree list`로 삭제 대상 출력: 로컬 `hgjo/w*`·`worktree-wf_*`(main, 현재 작업 브랜치 제외), 원격 `origin/hgjo/w*`, 그리고 `hgjo/modern-config`(로컬·원격)와 `.claude/worktrees/modern-config`.
- [ ] **Step 2: 사용자에게 목록을 보여 주고 확인받기.**
- [ ] **Step 3: 삭제** — `git worktree remove .claude/worktrees/modern-config`, `git branch -d <합쳐진 것들>`, `git branch -D hgjo/modern-config`, `git push origin --delete <원격 브랜치들>`.
- [ ] **Step 4: 확인** — `git branch -a`에 main과 남기기로 한 브랜치만 남음.

### Task 8: 글꼴 프리셋 (Task 6 전에 실행)

**Files:**
- Modify: `user-lisp/init-font.el`, `test/init-font-test.el`, `docs/usage.md`(7절·단축키 요약 없음), `docs/update.md`(글꼴 설치·업데이트), `README.md`(기능 표)

**Interfaces:**
- Produces:
  - `init-font-presets` (defcustom, `'("Monoplex KR Nerd Font" "Jetendard" "Yeomil Mono" "Source Han Mono K")`).
  - `(init-font-available-presets &optional frame) → list of string`: `find-font`로 설치 확인된 프리셋만, 순서 유지.
  - `(init-font-select family)` (interactive, `completing-read`로 설치된 프리셋 중 선택): `init-font-family`를 FAMILY로 두고 `init-font-apply`, 성공하면 `customize-save-variable`로 저장. 적용 실패 시 저장하지 않고 이유를 `user-error`로 알림.

- [ ] **Step 1: 글꼴 설치** — `scoop install nerd-fonts/Source-Han-Mono-K`. Yeomil Mono는 GitHub 릴리스 TTF를 `%LOCALAPPDATA%\Microsoft\Windows\Fonts`에 복사하고 HKCU 글꼴 레지스트리에 등록(scoop 글꼴 매니페스트와 같은 방식). LICENSE가 OFL이고 family 이름이 "Yeomil Mono"인지 확인, 아니면 멈추고 보고. PowerShell `InstalledFontCollection`으로 두 이름이 보이는지 확인.
- [ ] **Step 2: 실패하는 테스트 작성**
  - `init-font-test-presets-default`: `init-font-presets`가 위 네 이름, `init-font-family` 기본값은 "Monoplex KR Nerd Font".
  - `init-font-test-available-filters`: `find-font`를 `cl-letf`로 "Jetendard"만 있게 → `("Jetendard")`.
  - `init-font-test-select-applies-and-saves`: `init-font-apply`→t, `customize-save-variable` 기록용으로 바꿈 → `(init-font-select "Yeomil Mono")` 뒤 `init-font-family`가 "Yeomil Mono"이고 저장 호출 인자가 `(init-font-family "Yeomil Mono")`.
  - `init-font-test-select-failure-not-saved`: `init-font-apply`→nil → `user-error`, 저장 호출 없음, `init-font-family`는 원래 값.
  - `EMACS_TEST_GUI=1`일 때만: 실제 GUI에서 설치된 각 프리셋으로 `init-font-apply` 후 `(face-attribute 'default :family)`와 한글 글자 `C-u C-x =`에 해당하는 `(font-at)` family가 그 글꼴.
- [ ] **Step 3: 실패 확인 → Step 4: 구현 → Step 5: 통과 확인**(단일·전체, 시작 경고 `clean`).
- [ ] **Step 6: 문서** — usage.md 7절(프리셋 목록, `M-x init-font-select`, 설치 방법, 한자 표시), update.md(글꼴 설치·업데이트: scoop 글꼴, Yeomil Mono 수동 업데이트), README 기능 표의 글꼴 행.
- [ ] **Step 7: 커밋** — `Add Korean coding font presets with init-font-select`.
