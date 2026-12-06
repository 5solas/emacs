# 업데이트 방법

업데이트 대상은 네 가지이고, 각각 방법이 다릅니다.

| 대상 | 어디에 있나 | 방법 |
|---|---|---|
| 이 설정 저장소 | Git | `git pull` |
| MELPA/ELPA 패키지 | `elpa/` (Git 추적 안 함) | `M-x package-upgrade-all` |
| Emacs 본체 | scoop | `scoop update emacs` |
| 외부 도구 | scoop, npm, uv 등 | 각 도구의 업데이트 명령 |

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

다른 PC에서 처음 받을 때는 `elpa/`가 비어 있으므로 첫 시작에 MELPA에서 패키지를 설치합니다(인터넷 필요).

## 2. 패키지 업데이트

Emacs 안에서:

| 방법 | 명령 |
|---|---|
| 전부 업데이트 | `M-x package-upgrade-all` |
| 하나만 | `M-x package-upgrade` (Emacs 31부터 패키지 이름 심볼만 받음) |
| 목록에서 골라서 | `M-x list-packages` → `U`(업데이트 표시) → `x`(실행) |
| 목록 새로고침 | `M-x package-refresh-contents` (Emacs 31에서는 직접 실행하면 비동기로 돌아감) |

업데이트 후에는 Emacs를 다시 시작하고 `C-c j v`로 Jira 연동을 확인합니다.

**Emacs에 내장된 패키지를 새 버전으로 올릴 때** (예: Eglot 1.26, Org 9.8.13): 내장 패키지는 기본적으로 업데이트 대상이 아닙니다. 설정 모듈에서 `use-package`에 `:pin gnu`를 붙여 GNU ELPA 버전을 명시적으로 설치합니다. 이 작업은 로드맵 1단계에서 모듈로 추가할 예정입니다.

**문제가 생기면:** `elpa/`는 Git이 추적하지 않으므로 Git으로 되돌릴 수 없습니다. 해당 패키지 폴더(`elpa/<패키지>-<버전>`)를 지우고 Emacs를 다시 시작하면 `use-package :ensure`가 최신 버전으로 다시 설치합니다.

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
scoop update *          # scoop으로 설치한 도구 전체
```

도구가 새로 필요해지거나 이름이 바뀌면 `init-env-required-tools`에도 반영합니다(`user-lisp/init-env.el`). PATH가 바뀐 경우 Emacs를 다시 시작해야 `exec-path`에 반영됩니다.

## 5. 설정 기능 추가하기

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
4. **`init.el`에 연결:** `(require 'init-<기능>)`과 필요하면 설정 함수 호출.
5. **확인:** `emacs -Q --batch -l test/run-tests.el` 통과, 실제로 Emacs를 시작해 `*Warnings*`가 없는지 확인.
6. **커밋과 통합:** 기능 단위로 커밋하고 `git merge --no-ff`로 통합 브랜치에 합칩니다.

### 실제 시작 과정을 그대로 확인하는 방법

창을 띄우지 않고 `early-init.el` → `user-lisp/` → `init.el` 전체를 실행해 볼 수 있습니다.

```powershell
emacs --batch --init-directory=D:/work/emacs/main --user "" --eval '(princ (if (get-buffer "*Warnings*") "warnings" "clean"))'
```

`clean`이 출력되면 시작 중 경고가 없는 것입니다. PowerShell에서는 Lisp 식을 작은따옴표로 감싸야 합니다.
