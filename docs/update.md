# 업데이트 방법

업데이트 대상마다 방법이 다릅니다.

| 대상 | 어디에 있나 | 방법 |
|---|---|---|
| 이 설정 저장소 | Git | `git pull` |
| MELPA/ELPA 패키지 | `elpa/` (Git 추적 안 함) | `M-x package-upgrade-all` (2절) |
| Emacs 본체 | scoop | `scoop update emacs` (3절) |
| 외부 도구 | scoop, npm, uv, rustup | 각 도구의 업데이트 명령 (4절) |
| tree-sitter 문법 | `tree-sitter/` (Git 추적 안 함) | 지우고 `M-x init-prog-install-grammars` (5절) |
| PowerShell 언어 서버 | `.cache/powershell/` (Git 추적 안 함) | `M-x powershell-install-langserver` 다시 실행 (5절) |

어떤 업데이트를 했든 마지막에는 **테스트 실행 → Emacs 재시작 → 환경 점검** 순서로 확인합니다.

```powershell
emacs -Q --batch -l test/run-tests.el
```

## 1. 설정 저장소 업데이트

```powershell
cd D:\work\emacs\main
git pull
emacs -Q --batch -l test/run-tests.el
```

Emacs를 다시 시작하면 `user-lisp/`의 바뀐 모듈이 자동으로 다시 컴파일됩니다. 시작 시 `load-prefer-newer`가 켜져 있으므로, `.elc`가 낡았더라도 새 `.el`이 로드됩니다.

다른 PC에서 처음 받을 때는 `elpa/`가 비어 있으므로 첫 시작에 GNU ELPA와 MELPA에서 패키지 약 40개를 설치합니다(약 4~5분, 인터넷 필요). 새 버전의 설정이 새 패키지를 쓰면, 다음 시작 때 그 패키지만 자동으로 설치됩니다.

## 2. 패키지 업데이트

Emacs 안에서:

| 방법 | 명령 |
|---|---|
| 전부 업데이트 | `M-x package-upgrade-all` |
| 하나만 | `M-x package-upgrade` (Emacs 31부터 패키지 이름 심볼만 받음) |
| 목록에서 골라서 | `M-x list-packages` → `U`(업데이트 표시) → `x`(실행) |
| 목록 새로고침 | `M-x package-refresh-contents` (Emacs 31에서는 직접 실행하면 비동기로 돌아감) |

업데이트 후에는 Emacs를 다시 시작하고 `C-c j v`로 Jira 연동을 확인합니다.

**패키지 활성화 정보(quickstart).** 시작을 빠르게 하려고 설치된 패키지의 활성화 정보를 `package-quickstart.el` 한 파일에 모아 둡니다. Emacs 안에서 설치·업데이트·삭제하면 이 파일이 자동으로 다시 만들어집니다. 탐색기 등으로 `elpa/` 안의 폴더를 직접 지우거나 옮겼다면 `M-x package-quickstart-refresh`를 실행하고 다시 시작하세요. 시작 중 설치하다가 Emacs를 닫아 파일에 빠진 패키지가 있으면, 다음 시작 때 자동으로 활성화하고 파일을 다시 만듭니다.

**Emacs에 내장된 패키지의 새 버전 (Eglot, Org).** 내장 패키지는 `package-upgrade-all`의 대상이 아닙니다. 이 설정은 시작할 때 Eglot 1.26 이상(`init-prog`)과 Org 9.8.13 이상(`init-org`)이 설치되어 있는지 확인하고, 없을 때만 GNU ELPA에서 서명을 확인해 설치합니다. 이미 설치되어 있으면 네트워크에 접속하지 않습니다. 그보다 새 버전으로 올리려면 `M-x package-upgrade RET eglot`(또는 `org`) 후 다시 시작합니다. Eglot 업그레이드에 실패하면 `elpa/init-prog-eglot-upgrade-failed` 파일이 생기고 이후로는 시도하지 않으므로, 원인을 해결한 뒤 `M-x init-prog-ensure-eglot-version`으로 다시 시도합니다.

**citre.** C/C++에서 `M-.`가 Eglot 다음으로 tags 파일을 찾을 때 쓰는 패키지로, MELPA에서 `init-tags`가 처음 시작할 때 설치합니다. `package-upgrade-all`로 업데이트하고, 문제가 있으면 `elpa/citre-*`를 지우고 다시 시작합니다. citre가 부르는 `ctags`·`readtags`(universal-ctags)는 `scoop update universal-ctags`(4절의 `scoop update *`)로 올립니다. 만들어 둔 tags 파일은 자동으로 갱신되지 않으므로 코드가 많이 바뀌면 `M-x citre-update-this-tags-file`로 다시 만듭니다.

**vundo.** `C-c u`로 쓰는 실행 취소 트리 패키지로, GNU ELPA에서 `init-editing`이 처음 시작할 때 설치합니다. 다른 패키지와 같이 `package-upgrade-all`로 업데이트하고, 문제가 있으면 `elpa/vundo-*`를 지우고 다시 시작합니다.

**agent-shell.** `C-c a` 코딩 에이전트에 쓰는 패키지로, MELPA에서 `init-agent`가 처음 시작할 때 의존 패키지 `acp`, `shell-maker`와 함께 설치합니다. `package-upgrade-all`로 업데이트합니다. agent-shell은 자주 바뀌므로 업데이트 뒤 `C-c a`로 에이전트가 시작되는지 확인하고, 문제가 있으면 `elpa/agent-shell-*`를 지우고 다시 시작합니다.

**서명 확인.** GNU ELPA 패키지는 gpg로 서명을 확인한 뒤 설치합니다. Git for Windows에 들어 있는 gpg(MSYS 빌드)는 `D:/...` 같은 Windows 경로를 이해하지 못하는데, `user-lisp/init-package.el`이 자동으로 `/d/...` 형식으로 바꿔 줍니다. 서명 키는 `elpa/gnupg/`에 있습니다.

**문제가 생기면:** `elpa/`는 Git이 추적하지 않으므로 Git으로 되돌릴 수 없습니다. 해당 패키지 폴더(`elpa/<패키지>-<버전>`)를 지우고 `M-x package-quickstart-refresh` 후 Emacs를 다시 시작하면 최신 버전으로 다시 설치됩니다. 전부 새로 받으려면 Emacs를 끈 상태에서 `elpa/`와 `package-quickstart.el`을 지우고 시작합니다.

## 3. Emacs 본체 업데이트

```powershell
scoop update emacs
```

업데이트 후 반드시 확인할 것:

1. **테스트 실행:** `emacs -Q --batch -l test/run-tests.el`
2. **환경 점검:** Emacs에서 `M-x init-env-check`. 같은 31.1이라도 scoop 빌드에 따라 native-comp 지원 여부가 달라집니다. GNU가 배포하는 `31.1_1` 빌드에는 native-comp가 없습니다.
3. **바이트 코드 재생성:** Emacs 메이저 버전이 바뀌었다면(예: 31 → 32) 기존 `.elc`는 호환되지 않을 수 있습니다.
   - 설정 모듈: `C-u M-x prepare-user-lisp` (전부 강제로 다시 컴파일)
   - 패키지: `M-x package-recompile-all`
4. **새 버전의 호환성 변경 확인:** Emacs의 `etc/NEWS`에서 "Incompatible" 항목을 확인합니다. Emacs 31에서 이 설정과 관련된 변경은 다음과 같았습니다.
   - `lexical-binding` 쿠키가 없는 파일은 경고 → 모든 `.el`의 첫 줄에 쿠키를 둠
   - `if-let`/`when-let`은 obsolete → `if-let*`/`when-let*` 사용
   - `*-ts-mode-indent-offset` 변수 이름이 `*-ts-indent-offset`으로 바뀜

바이트 컴파일 경고는 `user-lisp-test.el`이 실패로 잡아 주므로, 1번 테스트에서 대부분 드러납니다.

## 4. 외부 도구 업데이트

```powershell
scoop update *                       # scoop으로 설치한 도구 전체 (git, ripgrep, fd, llvm, gcc, nodejs, uv, pwsh 등)
rustup update                        # Rust와 rust-analyzer
uv tool upgrade --all                # ty, ruff, Blinter
npm update -g                        # typescript(tsc), typescript-language-server, bash-language-server, claude-agent-acp, qwen-code, gemini-cli
```

- 글꼴 프리셋(`M-x init-font-select`): Source Han Mono K는 `scoop install nerd-fonts/Source-Han-Mono-K`로 설치하고 `scoop update *`로 올립니다. Yeomil Mono는 scoop 매니페스트가 없어 수동으로 관리합니다. GitHub `taevel02/yeomil-mono` 릴리스의 `YeomilMono-TTF.zip`을 받아 LICENSE(OFL)와 글꼴 이름("Yeomil Mono")을 확인한 뒤 TTF 파일만 `%LOCALAPPDATA%\Microsoft\Windows\Fonts`에 복사하고, `HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Fonts`에 `Yeomil Mono Regular (TrueType)` 같은 이름으로 파일 경로를 등록합니다(저장소의 스크립트는 실행하지 않음). 새 릴리스가 나오면 같은 파일을 덮어쓰고 Emacs를 다시 시작합니다.
- 코딩 에이전트(`C-c a`): `npm install -g @agentclientprotocol/claude-agent-acp @qwen-code/qwen-code @google/gemini-cli`로 설치하고 `npm update -g`로 올립니다. 업데이트 뒤 `qwen --help`, `gemini --help`에서 ACP 옵션 이름을 확인합니다. 이 설정은 Qwen Code를 `qwen --acp`로(`init-agent--qwen-acp-command`), Gemini CLI를 agent-shell 기본값 `gemini --experimental-acp`로 실행합니다. 옵션 이름이 바뀌면 이 값들을 고칩니다.

- TypeScript: 전역 `tsc`가 7 이상이면 `tsc --lsp`를 언어 서버로 씁니다. 프로젝트의 `node_modules`에 TypeScript 5·6이 있으면 그 프로젝트에서는 `typescript-language-server`를 씁니다.
- Python 디버거(debugpy)는 프로젝트마다 설치하므로 프로젝트에서 `uv sync --upgrade` 등으로 올립니다.
- 업데이트 후 언어 서버가 이상하면 해당 버퍼에서 `M-x eglot-reconnect`.

도구가 새로 필요해지거나 이름이 바뀌면 `init-env-required-tools`에도 반영합니다(`user-lisp/init-env.el`). PATH가 바뀐 경우 Emacs를 다시 시작해야 `exec-path`에 반영됩니다.

## 5. tree-sitter 문법과 PowerShell 언어 서버

**tree-sitter 문법.** `M-x init-prog-install-grammars`는 아직 없는 문법만 설치합니다. 문법은 Emacs 31.1의 ts 모드와 맞는 커밋으로 고정되어 있습니다(`user-lisp/init-prog.el`의 문법 목록). Emacs를 업데이트했거나 고정 커밋을 바꿨다면, Emacs를 끈 상태에서 `tree-sitter/` 폴더의 `.dll`을 지우고 Emacs를 시작해 다시 실행합니다(git과 gcc 필요). 설치할 언어 목록은 `init-prog-grammar-languages`로 바꿀 수 있습니다.

**PowerShell Editor Services.** `.cache/powershell/`에 설치되어 있습니다. 새 버전으로 바꾸려면 Emacs를 끈 상태에서 그 폴더를 지우고 `M-x powershell-install-langserver`를 다시 실행합니다.

## 6. 설정 기능 추가하기

새 기능은 다음 순서로 추가합니다. 기존 모듈들도 모두 이 방식으로 만들었습니다.

1. **브랜치 만들기:** `git switch -c <이름>/<작업명>`
2. **테스트 먼저 작성:** `test/init-<기능>-test.el`. 실패하는 것을 확인합니다.
3. **모듈 작성:** `user-lisp/init-<기능>.el`
   ```elisp
   ;;; init-<기능>.el --- 한 줄 설명 -*- lexical-binding: t; coding: utf-8; -*-

   ;; 이 모듈이 왜 필요한지

   (defun init-<기능>-setup ()
     "...")

   (provide 'init-<기능>)
   ```
   - 첫 줄의 `lexical-binding` 쿠키는 필수입니다. 없으면 Emacs 31이 경고합니다.
   - 아직 설치되지 않았을 수 있는 패키지의 변수와 함수는 `defvar`, `declare-function`으로 선언해 컴파일 경고를 막습니다.
   - MELPA 패키지를 `use-package :ensure t`로 쓸 때 주의: Emacs 31은 패키지를 활성화하기 전에 `user-lisp/`를 컴파일하므로, 그대로 쓰면 설치가 컴파일할 때 한 번만 시도되고 실행할 때는 일어나지 않습니다. 기존 모듈처럼 `use-package` 식을 실행 시점에 펼치세요(예: `init-completion--use-package` 매크로, `(eval '(use-package ...) t)`).
   - Emacs에 내장되어 있으면서 GNU ELPA에 새 버전이 있는 패키지(xref, eglot, flymake, jsonrpc, project, org)는 컴파일 중에 로드하면 안 됩니다. `with-eval-after-load`로 설정하세요. `user-lisp-test.el`이 이를 확인합니다.
4. **연결:** `user-lisp/init-modules.el`의 `init-feature-modules` 목록에 모듈 이름을 추가합니다. 모듈은 로드만으로 설정이 끝나야 합니다(로드 시 오류는 경고로 바뀌고 다른 모듈은 계속 로드됨).
5. **확인:** `emacs -Q --batch -l test/run-tests.el` 통과, 실제로 Emacs를 시작해 `*Warnings*`가 없는지 확인.
6. **문서 갱신:** 같은 작업 안에서 README, `docs/usage.md`, `docs/update.md`의 해당 부분을 갱신합니다. 갱신할 곳과 확인 목록은 [AGENTS.md](../AGENTS.md)에 있습니다.
7. **커밋과 통합:** 기능 단위로 커밋하고 `git merge --no-ff`로 통합 브랜치에 합칩니다.

### 실제 시작 과정을 그대로 확인하는 방법

창을 띄우지 않고 `early-init.el` → `user-lisp/` → `init.el` 전체를 실행해 볼 수 있습니다.

```powershell
emacs --batch --init-directory=D:/work/emacs/main --user "" --eval '(princ (if (get-buffer "*Warnings*") "warnings" "clean"))'
```

`clean`이 출력되면 시작 중 경고가 없는 것입니다. PowerShell에서는 Lisp 식을 작은따옴표로 감싸야 합니다.
