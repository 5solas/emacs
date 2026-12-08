# 사용 방법

1. [설치와 실행](#1-설치와-실행)
2. [처음 한 번 할 일](#2-처음-한-번-할-일)
3. [Jira 연결 설정](#3-jira-연결-설정)
4. [Jira 메뉴 (`C-c j`)](#4-jira-메뉴-c-c-j)
5. [한글 인코딩](#5-한글-인코딩)
6. [한글 입력 (3벌식 390)](#6-한글-입력-3벌식-390)
   - [편집 키 (한 손 붙여넣기와 실행 취소)](#6-1-편집-키-한-손-붙여넣기와-실행-취소)
7. [기본 글꼴](#7-기본-글꼴)
8. [검색·탐색·자동완성](#8-검색탐색자동완성)
   - [최근 파일 시작 화면](#8-1-최근-파일-시작-화면)
9. [Git (Magit)](#9-git-magit)
10. [C/C++/Rust/Python/TypeScript 코딩](#10-ccrustpythontypescript-코딩)
11. [셸 스크립트 (Bash/PowerShell/Batch)](#11-셸-스크립트-bashpowershellbatch)
12. [Org와 Jira 대시보드](#12-org와-jira-대시보드)
13. [LLM (사내 게이트웨이)](#13-llm-사내-게이트웨이)
   - [코딩 에이전트](#13-1-코딩-에이전트)
14. [환경 점검](#14-환경-점검-m-x-init-env-check)
15. [테스트](#15-테스트)
16. [문제 해결](#16-문제-해결)
17. [단축키 요약](#17-단축키-요약)

## 1. 설치와 실행

### 필요한 것

| 항목 | 설치 | 쓰는 곳 |
|---|---|---|
| GNU Emacs 31 | `scoop install emacs` (extras 버킷) | 필수 |
| Git for Windows | `scoop install git` | 설정 저장소, Magit, GNU ELPA 서명 확인(gpg), xref 검색(xargs) |
| ripgrep, fd | `scoop install ripgrep fd` | 검색(`M-s r`, `M-s d`, `C-x p g`) |
| gcc (MinGW) | `scoop install gcc` | tree-sitter 문법 컴파일, clangd의 헤더 찾기 |
| LLVM | `scoop install llvm` | clangd(C/C++), lldb-dap(C/C++/Rust 디버깅) |
| Rust | `scoop install rustup` 후 `rustup component add rust-analyzer` | rust-analyzer |
| uv | `scoop install uv` 후 `uv tool install ty ruff Blinter` | Python 언어 서버(ty)·포맷(ruff), Batch 린트(Blinter) |
| Node.js | `scoop install nodejs` 후 `npm install -g typescript bash-language-server typescript-language-server` | TypeScript, Bash 언어 서버 |
| 코딩 에이전트 | `npm install -g @agentclientprotocol/claude-agent-acp @qwen-code/qwen-code @google/gemini-cli` | `C-c a`(Claude Code, Qwen Code, Gemini CLI). 13-1절 |
| ShellCheck, shfmt | `scoop install shellcheck shfmt` | Bash 진단·포맷 |
| universal-ctags | `scoop install universal-ctags` | C/C++ tags 탐색(citre, `ctags`·`readtags`) |
| PowerShell 7 | `scoop install pwsh` | PowerShell 언어 서버, `M-x init-shell-pwsh` |
| Monoplex KR Nerd Font | 글꼴 파일 설치 | 기본 글꼴(없으면 Emacs 기본 글꼴 유지) |
| Jetendard, Yeomil Mono, Source Han Mono K | 7절 | `M-x init-font-select`로 고를 수 있는 글꼴 프리셋(선택) |

빠진 도구는 `M-x init-env-check`로 확인합니다(14절). 도구가 없어도 Emacs는 정상으로 시작하고, 그 도구를 쓰는 기능만 안내 메시지를 냅니다.

### 실행

이 저장소는 그 자체가 Emacs 설정 디렉터리(`user-emacs-directory`)입니다.

**방법 A: 원하는 위치에 두고 `--init-directory`로 실행 (권장)**

```powershell
runemacs --init-directory=D:/work/emacs/main
```

바탕화면이나 시작 메뉴 바로 가기의 "대상"에 위 명령을 넣어 두면 편합니다. 다른 Emacs 설정(예: `~/.config/emacs`의 Doom Emacs)과 함께 쓸 수 있습니다.

**방법 B: 기본 위치에 두기**

`~/.emacs.d`에 클론하면 옵션 없이 `runemacs`만으로 이 설정이 로드됩니다. Windows에서 `~`는 `HOME` 환경 변수가 있으면 그 폴더, 없으면 `%APPDATA%`입니다.

**서버 모드로 쓸 때**

Windows에서는 서버 파일이 설정 디렉터리 아래 `server/server`에 만들어집니다(인증 키가 들어 있으므로 Git이 무시함). 방법 A로 실행했다면 `emacsclientw`에 그 위치를 알려 줘야 합니다.

```powershell
emacs --init-directory=D:/work/emacs/main --bg-daemon
emacsclientw --server-file=D:/work/emacs/main/server/server -c
```

### 처음 시작할 때 일어나는 일

1. `early-init.el`: 시작 성능 설정 적용, 패키지 활성화 정보 파일(`package-quickstart.el`) 사용 설정
2. `user-lisp/`: Emacs 31이 모듈을 byte-compile하고 `.user-lisp-autoloads.el` 생성
3. `init.el`: 인코딩 정책 → 패키지 초기화 → Org 9.8.13 설치 → Jira 패키지 → 기능 모듈 8개 순으로 로드

`elpa/`가 비어 있으면 첫 시작에 GNU ELPA와 MELPA에서 패키지 약 40개를 내려받습니다. 이 PC 기준으로 **약 4~5분** 걸리고 인터넷이 필요합니다. 그 뒤에는 1초 안에 시작합니다(측정: batch 약 0.7초, GUI 약 1.0초). GNU ELPA 패키지는 서명을 확인한 뒤 설치합니다(`elpa/<패키지>.signed` 파일이 생김). Git for Windows의 gpg로도 서명 확인이 되도록 `user-lisp/init-package.el`이 경로를 맞춰 줍니다.

## 2. 처음 한 번 할 일

| 할 일 | 방법 | 필요한 기능 |
|---|---|---|
| tree-sitter 문법 설치 | `M-x init-prog-install-grammars` (git, gcc 필요, 약 30초) | C/C++/Rust/Python/TypeScript/TSX/Bash 강조·들여쓰기 |
| PowerShell 언어 서버 설치 | `M-x powershell-install-langserver` | `.ps1` 진단·완성 |
| Jira 서버 주소와 토큰 | 3절 | `C-c j` |
| LLM 게이트웨이 주소와 키 | 13절 | `C-c l`, `C-c a`의 Qwen Code |
| Claude Code·Gemini CLI 로그인 | 13-1절 | `C-c a` |
| Python 디버거 | 프로젝트에서 `uv add --dev debugpy` | `M-x dape`(Python) |

문법을 설치하지 않으면 해당 파일은 기존 모드(`c-mode`, `python-mode` 등)로 열리고, 언어 서버는 그대로 붙습니다.

## 3. Jira 연결 설정

### 서버 주소

둘 중 하나로 지정합니다. 저장소에 넣지 않습니다.

- 환경 변수: `EMACS_JIRA_SERVER_URL=https://jira.example.com`
  ```powershell
  [Environment]::SetEnvironmentVariable("EMACS_JIRA_SERVER_URL", "https://jira.example.com", "User")
  ```
- 설정 디렉터리의 `custom.el`:
  ```elisp
  (setq emacs-jira-server-url "https://jira.example.com")
  ```

둘 다 없으면 기본값 `https://jira.company.com`이 쓰여 연결이 실패합니다. 주소 끝의 `/`는 자동으로 제거됩니다.

### Personal Access Token

1. Jira 웹에서 **프로필 → Personal Access Tokens**에서 토큰을 만듭니다.
2. 설정 디렉터리에 `.authinfo`(또는 암호화한 `.authinfo.gpg`)를 만들고 한 줄을 넣습니다. `machine`에는 서버 주소에서 `https://`를 뺀 값을 씁니다.
   ```text
   machine jira.example.com login token password <발급받은_토큰>
   ```
3. Emacs에서 `C-c j c`(인증 정보 다시 불러오기)를 실행하거나 Emacs를 다시 시작합니다.

인증 파일은 이 순서로 찾습니다: `<설정 디렉터리>/.authinfo.gpg` → `<설정 디렉터리>/.authinfo` → `~/.authinfo.gpg` → `~/.authinfo` → `~/.netrc`. Jira 요청의 세션 쿠키는 `request/` 폴더에 저장되며 Git이 무시합니다.

### 설정 점검

`C-c j v`를 실행하면 에코 영역에 상태가 나옵니다.

```text
Jira 설정 점검(Config Check): URL=OK (jira.example.com) | jira=OK | org-jira=OK | working-dir=OK | token=OK
```

`token=MISSING`이면 `machine` 값이 서버 주소와 정확히 같은지 확인하세요.

## 4. Jira 메뉴 (`C-c j`)

| 키 | 동작 |
|---|---|
| `i` | 이슈 목록 열기 (jira.el) |
| `d` | 이슈 하나의 상세 화면 (jira.el) |
| `g` | 내 이슈 목록을 Org로 동기화 (org-jira) |
| `o` | 이슈 하나를 Org로 동기화 |
| `r` / `R` | 현재 Org 이슈 / 현재 버퍼의 모든 이슈 새로고침 |
| `D` | 동기화된 Org 파일 폴더(`org-jira/`) 열기 |
| `w` | 웹 브라우저에서 열기 |
| `y` / `u` | 이슈 키 / 이슈 URL 복사 |
| `c` | 인증 정보 다시 불러오기 |
| `v` | 연동 설정 점검 |
| `a` | Jira 대시보드 (12절) |
| `t` | 시간 기록을 Jira 작업 로그로 보내기 (12절) |

**이슈 키 자동 인식.** `d`, `o`, `w`, `y`, `u`는 커서가 있는 곳에서 이슈 키를 찾아 바로 씁니다. 찾는 순서는 다음과 같습니다.

1. Org 항목의 `ID` 속성 (상위 항목에서 이어받음)
2. Org 항목의 `issue-key` 속성
3. Org 제목 안의 키
4. jira.el 화면의 현재 이슈
5. 현재 줄의 텍스트 (커서 위의 키를 우선)
6. 버퍼 이름

키를 찾지 못하면 직접 입력을 받습니다. 찾은 키 대신 다른 키를 입력하려면 `C-u`를 먼저 누릅니다(예: `C-u C-c j w`). 소문자로 입력해도 대문자로 바뀝니다.

## 5. 한글 인코딩

별도 조작 없이 다음처럼 동작합니다.

| 상황 | 동작 |
|---|---|
| 새 파일 저장 | UTF-8 (Windows에서는 줄바꿈 CRLF). 단, 새 배치 파일(`.bat`, `.cmd`)은 cp949 |
| 기존 파일 열기 | UTF-8로 읽을 수 있으면 UTF-8, 아니면 cp949로 판별 |
| cp949 파일 저장 | 원래의 cp949 유지 (UTF-8로 몰래 바뀌지 않음) |
| 외부 프로그램 출력 (cmd, pwsh, python, git 등) | 파일과 같은 규칙으로 판별 |
| ripgrep·fd 검색 결과 | UTF-8로 읽음. 한글 검색어는 Windows 코드 페이지(cp949)로 넘김 |
| Eglot(언어 서버), vc-git, Magit | 자체 지정한 인코딩 사용 |

판별이 틀렸을 때는 `C-x RET r`(`revert-buffer-with-coding-system`)로 인코딩을 지정해 다시 읽습니다. 저장할 인코딩을 바꾸려면 `C-x RET f`(`set-buffer-file-coding-system`)를 씁니다.

**알려진 한계**
- 한 번 실행한 프로그램의 출력 안에 cp949와 UTF-8이 섞이면 전체를 한 인코딩으로 읽기 때문에 깨질 수 있습니다.
- ripgrep은 파일을 UTF-8로 검색하므로, cp949로 저장된 파일 안의 한글은 한글 검색어로 찾지 못합니다.
- cp949로 표현할 수 없는 문자(이모지 등)는 검색어나 실행 인자로 쓸 수 없습니다.

## 6. 한글 입력 (3벌식 390)

한글은 Windows IME 대신 Emacs에 들어 있는 3벌식 390 입력기(`korean-hangul390`)로 입력합니다. 입력기는 처음 켤 때 로드되므로 시작 시간에는 영향이 없습니다.

| 키 | 동작 |
|---|---|
| `C-\` | 한글/영문 전환 (Emacs 기본 키) |
| `S-SPC` (Shift+Space) | 한글/영문 전환 |
| 한/영 키 | 한글/영문 전환. Windows에서는 `<kana>`라는 키 이름으로 들어옵니다 |
| 한자 키 (`<kanji>`). 입력기가 켜져 있으면 `F9`도 | 한글을 한자로 변환. 입력 중이면 방금 입력한 글자를, 입력기가 꺼져 있으면 커서 뒤 글자를 바꿉니다. 목록에서 숫자 키나 `RET`로 고르고, 화살표 키로 이동합니다 |

- 입력기는 버퍼마다 따로 켜고 끕니다. 현재 상태는 모드 줄에 `한390`으로 표시됩니다.
- 검색(`C-s`, `C-r`) 중에도 `S-SPC`, 한/영 키로 검색어 입력기를 전환할 수 있습니다. 검색 중 조합하던 음절은 한자 키로 한자로 바꿀 수 있고, 조합 중이 아닐 때 한자 키는 무시되어 검색이 끝나지 않습니다. 검색 중 켠 입력기는 검색이 끝난 뒤에도 그 버퍼에서 켜진 채로 남습니다(`C-\`와 같음).

**Windows IME 설정**

- Windows IME는 **영문 상태로** 두세요. Emacs 입력기와 Windows IME가 동시에 한글을 조합하면 글자가 두 번 조합되어 깨집니다.
- Emacs 입력기를 켤 때(`C-\`, `S-SPC`, 한/영 키) Windows IME를 자동으로 닫습니다. 그래도 Emacs 입력기가 켜진 상태에서 Windows IME를 한글로 바꾸면 이중 조합이 일어나므로, 그때는 Windows IME를 영문으로 되돌리세요.
- Microsoft 한국어 IME가 켜져 있으면 Windows가 한/영 키를 직접 처리해 Emacs로 넘기지 않을 수 있습니다. 이 경우 `C-\`나 `S-SPC`로 전환하세요. Windows 설정 > 시간 및 언어 > 입력 > 고급 키보드 설정에서 "앱 창마다 다른 입력 방법 사용"을 켜고, Emacs 창에서는 영문 입력을 유지하는 것을 권장합니다.

## 6-1. 편집 키 (한 손 붙여넣기와 실행 취소)

기본 키는 그대로 두고, 왼손 한 손으로 쓸 수 있는 키를 더했습니다. `user-lisp/init-editing.el`이 설정합니다.

| 키 | 동작 |
|---|---|
| `M-z` | 붙여넣기(`yank`). 붙여넣은 직후 `M-y`를 누르면 이전에 복사·잘라낸 내용으로 바뀝니다 |
| `M-Z` | 글자까지 지우기(`zap-to-char`). 원래 `M-z`가 하던 일을 옮긴 것입니다 |
| `C-z` | 실행 취소(`undo`). 원래 `C-z`(창 최소화)는 쓰지 않습니다 |
| `C-S-z` (Ctrl+Shift+z) | 다시 실행(`undo-redo`) |
| `C-c u` | 실행 취소 기록을 트리로 보며 이동(vundo). 처음 쓸 때 로드합니다 |

- 기본 키도 그대로 쓸 수 있습니다: `C-y`(붙여넣기), `M-w`(복사), `C-w`(잘라내기), `C-/`·`C-x u`(실행 취소), `C-?`·`C-M-_`(다시 실행). Windows 방식 키인 `C-Insert`(복사), `S-Insert`(붙여넣기), `S-Delete`(잘라내기)도 Emacs 기본으로 동작합니다.
- 다른 프로그램에서 복사한 내용은 시스템 클립보드를 거쳐 `M-z`로 붙습니다. 직후 `M-y`는 Emacs의 이전 kill로 바뀝니다.
- vundo 화면에서는 `f`/`b`(앞뒤), `n`/`p`(가지 이동), `RET`(그 시점으로 확정), `q`(취소)를 씁니다. 키 이름은 vundo 문서 기준이며 이 설정에서 실제로 눌러 확인하지는 않았습니다(미검증).
- 한글 입력기가 켜져 있어도 `M-z`는 같게 동작합니다(테스트로 확인).

## 7. 기본 글꼴

영문, 한글, 고정폭(`fixed-pitch`) 글꼴을 모두 **Monoplex KR Nerd Font**(11pt)로 맞춥니다. 한글은 fontset에도 같은 글꼴로 지정해 두므로 Emacs가 다른 한글 글꼴로 바꿔 쓰지 않습니다.

- 글꼴이 없는 PC나 터미널(`emacs -nw`)에서는 아무것도 바꾸지 않고, 경고도 남기지 않습니다.
- `emacs --daemon`으로 띄운 뒤 `emacsclient -c`로 연 창에도 자동으로 적용됩니다.
- 이 글꼴에는 한자가 없어서, 한자는 Windows의 다른 글꼴로 표시됩니다.
- 글꼴·크기 바꾸기: `custom.el`에 적습니다. 크기 단위는 1/10pt라서 120이 12pt입니다.
  ```elisp
  (setq init-font-family "Monoplex KR Nerd Font"
        init-font-height 120)
  ```
  실행 중에 바꿨다면 `M-x init-font-apply`로 다시 적용합니다.
- 지금 글꼴 확인: 글자 위에서 `C-u C-x =`.

### 글꼴 프리셋

영문과 한글을 한 글꼴 안에서 맞춘 코딩 글꼴만 프리셋(`init-font-presets`)으로 둡니다. 영문·한글 글꼴을 따로 고르는 조합은 한글 2칸 정렬이 깨질 수 있어 지원하지 않습니다.

| 글꼴 | 설치 | 한자 |
|---|---|---|
| Monoplex KR Nerd Font (기본값) | 글꼴 파일 설치 | Windows 대체 글꼴 |
| Jetendard | 글꼴 파일 설치 | Windows 대체 글꼴 |
| Yeomil Mono (OFL-1.1) | GitHub `taevel02/yeomil-mono` 릴리스의 TTF를 설치(`docs/update.md` 4절) | Windows 대체 글꼴 |
| Source Han Mono K (OFL-1.1) | `scoop install nerd-fonts/Source-Han-Mono-K` | 포함 |

- `M-x init-font-select`: 설치된 프리셋만 후보로 보여 주고, 고르면 바로 적용(default, `fixed-pitch`, 한글 fontset)한 뒤 `init-font-family`를 `custom.el`에 저장해 다음 시작에도 유지합니다. 전용 키는 없습니다.
- 그래픽 프레임이 아니거나 설치된 프리셋이 없으면 이유를 알리고, 적용에 실패하면 저장하지 않습니다.
- 확인: 설치된 네 글꼴을 실제 GUI에서 적용해 영문·한글이 그 글꼴로 그려지는 것을 테스트로 확인했습니다(`EMACS_TEST_GUI=1`). 보기 좋은지, 굵기·자간 같은 모양은 직접 보고 고르세요(미검증). Source Han Mono K는 Windows가 지역화한 이름("본모노")으로 글꼴 정보를 알려 주며, 실제 화면에서의 모양은 확인하지 못했습니다(미검증).

## 8. 검색·탐색·자동완성

미니버퍼 완성은 vertico(세로 후보 목록) + orderless + marginalia, 검색·이동은 consult, 후보에 대한 동작은 embark, 버퍼 안 자동완성은 corfu + cape를 씁니다.

### 후보 고르기

- 미니버퍼에서 단어를 공백으로 나눠 입력하면 순서와 관계없이 모두 포함한 후보만 남습니다. 예: `C-x b`에서 `org jira`.
- 파일 이름은 경로 약어로 펼칠 수 있습니다. 예: `C-x C-f`에서 `~/.e/u` → `~/.emacs.d/user-lisp`.
- 미니버퍼에서 `M-A`: 후보 설명(marginalia) 표시 방식 전환.

### 주요 키

| 키 | 명령 | 설명 |
|---|---|---|
| `C-x b` | consult-buffer | 버퍼·최근 파일·북마크를 미리 보며 전환 |
| `C-x 4 b` | consult-buffer-other-window | 다른 창에서 열기 |
| `C-x p b` | consult-project-buffer | 현재 프로젝트의 버퍼만 |
| `M-y` | consult-yank-pop | 킬 링에서 골라 붙여넣기 |
| `M-s r` | consult-ripgrep | 프로젝트 전체를 ripgrep으로 검색 (두 글자부터) |
| `M-s l` | consult-line | 현재 버퍼에서 줄 검색 |
| `M-s d` | consult-fd | fd로 파일 이름 찾기 |
| `M-s g` | consult-git-grep | git grep 검색 |
| `M-g i` | consult-imenu | 함수·제목으로 이동 |
| `M-g o` | consult-outline | 개요(제목)로 이동 |
| `M-g e` / `M-g f` | consult-compile-error / consult-flymake | 컴파일 오류 / Flymake 진단으로 이동 |
| `C-.` | embark-act | 현재 후보나 커서 위치 대상에 대한 동작 메뉴 |
| `C-h B` | embark-bindings | 현재 쓸 수 있는 키 목록 검색 |
| `M-.` / `M-?` | xref | 정의로 이동 / 참조 찾기. 결과는 consult 목록으로 미리 보며 고름 |
| `C-x p g` | project-find-regexp | 프로젝트 전체 정규식 검색(ripgrep). PATH에 `xargs`가 없으면 Git for Windows의 `usr/bin/xargs.exe`를 찾아 씀 |

### 버퍼 안 자동완성 (corfu)

- 프로그래밍 모드에서만 두 글자 이상 입력하고 0.2초 뒤 후보 팝업이 자동으로 뜹니다. 한글 조합과 부딪히지 않도록 텍스트·Org 모드에서는 자동 팝업을 켜지 않았습니다.
- 어느 모드에서든 `TAB`은 들여쓰기가 이미 맞으면 자동완성을 시도합니다. Org 본문에서는 현재 버퍼의 단어를 제안합니다.
- 후보 위에 잠시 머물면 문서 팝업이 뜨고, 자주 고른 후보가 앞으로 옵니다.
- Eglot(언어 서버) 후보는 입력할 때마다 서버에서 새로 받습니다.
- consult 검색(`M-s r`, `M-s g`, `M-s d`)은 두 글자부터 시작하므로 "검색" 같은 두 음절 한글 단어도 찾습니다.

## 8-1. 최근 파일 시작 화면

인자 없이 Emacs를 시작하면 `*scratch*` 대신 최근에 연 파일 20개를 보여 주는 `*최근 파일*` 화면이 뜹니다. `user-lisp/init-recent.el`이 설정합니다.

| 키 | 동작 |
|---|---|
| `1`~`9`, `0` | 1~10번째 파일 열기(`0`은 10번째) |
| `RET` / 마우스 클릭 | 커서가 있는 줄(11번째 이후 포함)의 파일 열기 |
| `g` | 목록 새로 고침 |
| `q` | 화면 닫기 |
| `C-x C-r` | 최근 파일 전체 검색(`consult-recent-file`, 어디서나) |
| `C-c r` | 이 화면 다시 열기(`init-recent-show`, 어디서나) |

- 보여 주는 개수는 `init-recent-display-count`(기본 20)로 바꿉니다. 목록은 최근 50개까지 기억하고, 지워졌거나 원격인 파일은 보여 주지 않습니다. 한글·공백이 든 경로도 그대로 표시되고 열립니다.
- 기록하지 않는 파일: `elpa/`, `org-jira/`, `.git/` 안의 파일, 원격(TRAMP) 파일, 임시 폴더의 파일. `recentf-exclude`로 바꿉니다. 목록은 `recentf` 파일(Git이 무시)에 저장됩니다.
- 이 화면이 뜨지 않는 경우: 명령줄로 파일을 줘서 시작할 때(그 파일만 보임), 데몬 서버, `emacsclient`로 연 새 프레임. 이때는 평소처럼 파일이 앞에 보이고 창도 나뉘지 않습니다.
- 미검증: 데몬 서버·`emacsclient` 프레임에서 화면이 뜨지 않는 것은 Emacs 소스 확인만 했고 실행해 보지 않았습니다. 시작·인자 파일 확인은 GUI 테스트(`EMACS_TEST_GUI=1`)로만 돌립니다.

## 9. Git (Magit)

- `C-x g`: 현재 저장소의 Magit 상태 버퍼를 엽니다. 처음 누를 때 로드되므로 시작 시간에는 영향이 없습니다.
- 상태 버퍼의 주요 키(Magit 기본): `s` 스테이징, `u` 스테이징 취소, `c c` 커밋(`C-c C-c` 확정, `C-c C-k` 취소), `P p` 푸시, `F p` 풀, `l l` 로그, `b b` 브랜치 전환, `g` 새로고침, `q` 닫기, `?` 전체 메뉴.
- scoop의 `git.exe`는 중계 프로그램(shim)이라 호출마다 프로세스가 하나 더 뜹니다. 이 설정은 shim이 가리키는 실제 `git.exe`를 Magit에 지정합니다. 다른 git을 쓰려면 `custom.el`에 `(setopt magit-git-executable "C:/경로/git.exe")`.

## 10. C/C++/Rust/Python/TypeScript 코딩

### tree-sitter 모드

`.c/.h/.cpp`, `.rs`, `.py`, `.ts/.tsx`, `.sh` 파일은 문법이 설치되어 있으면 tree-sitter 모드(`c-ts-mode`, `rust-ts-mode`, `python-ts-mode` 등)로 열립니다. 문법은 2절의 `M-x init-prog-install-grammars`로 설치하며, Emacs 31.1의 ts 모드와 맞는 커밋으로 고정되어 있습니다. 설치 위치는 `tree-sitter/`(Git이 무시)입니다.

### 언어 서버 (Eglot)

파일을 열면 언어 서버가 자동으로 붙고, 오류·경고는 Flymake로 표시됩니다(`M-g f`로 목록).

| 언어 | 서버 | 비고 |
|---|---|---|
| Python | `ty server` | |
| Rust | `rust-analyzer` | 검사에 clippy 사용. `rustup component add rust-analyzer` 필요 |
| C/C++ | `clangd` | 빌드 설정(`compile_commands.json`, `compile_flags.txt`)이 없으면 PATH의 gcc 대상(예: `x86_64-w64-mingw32`)으로 검사해 표준 헤더를 찾음 |
| TypeScript/TSX | `tsc --lsp --stdio` (TypeScript 7) | 프로젝트(또는 하위 패키지)의 `node_modules`에 TypeScript 5·6이 있으면 `typescript-language-server --stdio` |

- 서버가 PATH에 없거나 실행되지 않으면 파일은 정상으로 열리고, 에코 영역에 안내만 나옵니다. `M-x init-env-check`로 빠진 도구를 확인하세요.
- Eglot은 처음 시작할 때 GNU ELPA의 1.26 이상으로 자동 업그레이드됩니다. 실패하면 경고를 한 번 남기고 이후 시작에서는 다시 시도하지 않습니다(다시 시도: `M-x init-prog-ensure-eglot-version`).
- 마지막 서버 버퍼를 닫으면 서버도 종료됩니다.
- TypeScript와 Python 서버는 프로젝트 밖의 폴더 감시를 받아들이지 않습니다. TypeScript 7은 AppData 전체 감시를 요청해 수 분 동안 멈추게 하고, ty는 프로젝트에 `.venv`가 없으면 전역 site-packages를 감시해 서버를 끌 때마다 수 초 멈추게 하기 때문입니다. 그래서 프로젝트 밖(전역 Python 등)에 패키지를 새로 설치했다면 `M-x eglot-reconnect`를 실행하세요. 프로젝트 안의 `.venv`는 계속 감시합니다. 대상 모드는 `init-prog-project-only-watch-modes`로 바꿀 수 있습니다.
- clangd에는 PATH에 있는 gcc 폴더의 `gcc.exe`, `g++.exe`만 헤더 경로를 물어보도록 허용합니다. 저장소의 `compile_commands.json`이 다른 위치의 컴파일러를 지정해도 실행하지 않습니다.
- 모노레포에서는 파일이 있는 폴더에서 가장 가까운 `node_modules/typescript`를 보고 TypeScript 서버를 고릅니다. 단, Eglot은 프로젝트마다 서버를 하나만 띄우므로 처음 연 파일 기준으로 정해집니다.

### 키

| 키 | 동작 |
|---|---|
| `C-c c a` | 코드 액션 (Eglot 1.25+의 `refactor`) |
| `C-c c r` | 이름 바꾸기 (`refactor-rename`) |
| `C-c c f` | 버퍼 포맷. Python은 `ruff format`(프로젝트의 `pyproject.toml` 설정을 따름), 그 외는 언어 서버 포맷 |

저장할 때 자동 포맷은 하지 않습니다.

### 정의·참조 찾기: Eglot 다음 citre (C/C++)

C/C++ 버퍼(`c-ts-mode`, `c++-ts-mode`, `c-mode`, `c++-mode`)에서 정의 찾기 `M-.`와 참조 찾기 `M-?`(xref 기본 키)는 먼저 Eglot(clangd)에 묻고, 결과가 없으면 자동으로 citre(universal-ctags의 tags 파일)에서 이어 찾습니다. clangd가 빌드 설정이 없어 다른 파일의 정의를 모르는 대형 C 코드에서 쓸모가 있습니다.

- Eglot이 결과를 찾으면 그 결과만 씁니다. Eglot이 꺼져 있거나 clangd가 없으면 citre로만 찾습니다.
- tags 파일이 없으면 citre 쪽은 조용히 빈 결과가 됩니다(오류 없음). tags 파일은 자동으로 만들지 않습니다.
- tags 파일 만들기: C 파일을 열고 `M-x citre-update-this-tags-file`. tags 파일이 없으면 만들지 묻고, 위치(프로젝트 폴더 또는 `~/.cache/tags/`)와 ctags 옵션을 차례로 묻습니다. 이미 있으면 같은 명령으로 다시 만듭니다. 셸에서 프로젝트 맨 위 폴더에서 `ctags -R`을 실행해 `tags` 파일을 만들어도 됩니다.
- citre는 프로젝트 폴더에서 위로 올라가며 `.tags` 또는 `tags` 파일을 찾습니다. 이 설정 저장소의 `.gitignore`는 두 이름을 무시합니다. 다른 저장소에서 쓰면 그 저장소의 `.gitignore`에도 `tags`, `.tags`를 넣으세요.
- `C-u M-.`로 이름을 직접 입력할 때 후보 목록은 Eglot이 켜져 있으면 Eglot에서, 아니면 tags 파일에서 가져옵니다. 직접 입력한 이름도 Eglot에서 못 찾으면 tags 파일에서 찾습니다.
- 한계: ctags tags 파일에는 참조 정보가 없어서 `M-?`의 citre 쪽 결과는 GNU Global(`gtags`)이 있을 때만 나옵니다(이 설정은 GNU Global을 설치하지 않음). 그래서 Eglot이 참조를 못 찾으면 `M-?`는 결과가 없습니다.
- 미검증: `M-x citre-update-this-tags-file`의 대화형 만들기 과정은 GUI에서 직접 확인하지 않았습니다(`ctags -R`로 만든 tags 파일로 `M-.`가 Eglot 다음 citre로 이어지는 것은 테스트로 확인).

### 디버거 (dape)

`M-x dape`를 실행하고 구성을 고릅니다.

- `init-prog-lldb`: C/C++/Rust. `lldb-dap` 사용. 실행 파일은 기본으로 `a.exe`이므로, 프롬프트에서 `:program "target/debug/<이름>.exe"`처럼 바꿉니다.
- `init-prog-debugpy`: Python. 프로젝트에 `.venv`가 있으면 그 Python을, 없으면 PATH의 `python`을 씁니다. debugpy가 없으면 `uv add --dev debugpy`로 설치하라는 안내가 나옵니다. 경로에 한글이 있는 프로젝트에서도 실행됩니다.

## 11. 셸 스크립트 (Bash/PowerShell/Batch)

### Bash (`.sh`)

- bash 문법이 설치되어 있으면 `bash-ts-mode`, 없으면 `sh-mode`로 열립니다.
- `bash-language-server`가 있으면 Eglot이 자동으로 연결되어 ShellCheck 진단(예: `SC2086`)을 보여 줍니다. `C-c c f`(또는 `M-x eglot-format-buffer`)로 shfmt 포맷을 적용합니다.

### PowerShell (`.ps1`, `.psm1`, `.psd1`)

- `powershell-mode`로 열립니다.
- 언어 서버(PowerShell Editor Services)는 2절의 `M-x powershell-install-langserver`로 한 번 설치합니다. 위치는 `.cache/powershell/`(Git이 무시)이고, `unzip`이 없으면 Windows 내장 `tar.exe`로 풉니다. 설치 뒤에는 `.ps1`을 열 때 PSScriptAnalyzer 진단이 나옵니다.
- 디버거는 지원하지 않습니다.

### 배치 파일 (`.bat`, `.cmd`)

| 키 | 동작 |
|---|---|
| `C-c C-l` | 저장한 뒤 Blinter로 검사. 결과는 `*blinter*` 버퍼에 나오고, 오류 줄에서 `RET`을 누르면 해당 줄로 이동 |
| `C-c C-c` (`C-c C-v`) | 저장한 뒤 `cmd.exe /d /c "<경로>"`로 실행. 결과는 `*bat-run*` 버퍼에 나오고, `pause`나 `set /p`가 기다리면 그 버퍼에서 입력 |
| `C-c C-a` | 인자를 입력받아 실행 |

- 경로에 공백, 괄호, 한글이 있어도 실행과 검사가 됩니다. 경로에 `&`가 있으면 동작하지 않습니다.
- cmd.exe는 배치 파일을 cp949로 읽으므로, 새 배치 파일과 ASCII로만 된 배치 파일은 cp949(CRLF)로 저장합니다. 이미 UTF-8 한글이 들어 있거나 `chcp 65001`을 쓰는 파일은 UTF-8을 유지합니다.

### 셸

- `M-x init-shell-pwsh`: `*pwsh*` 버퍼에서 PowerShell 7을 실행합니다. 입출력이 UTF-8이라 한글이 깨지지 않습니다. 기본으로 프로필을 읽지 않습니다(`-NoProfile`). 프로필을 쓰려면 `custom.el`에서 `(setq init-shell-pwsh-arguments '("-NoLogo"))`.
- `M-x init-shell-git-bash`: `*git-bash*` 버퍼에서 Git for Windows의 bash를 실행합니다. 이 셸에서 실행한 Windows 프로그램(cmd 등)의 cp949 출력은 깨질 수 있으므로, 필요하면 먼저 `chcp.com 65001`을 실행하세요.

## 12. Org와 Jira 대시보드

**Org 최신화(자동).** 시작할 때 GNU ELPA의 Org가 9.8.13 이상인지 확인하고, 없거나 낮을 때만 서명을 확인해 설치합니다. 현재 버전은 `M-x org-version`으로 확인합니다(경로가 `elpa/org-…`이면 정상).

**Jira 대시보드: `C-c j a`** (또는 `M-x org-agenda` → `j`)

`org-jira/` 폴더의 이슈 파일로 화면 하나를 만듭니다.

- 열린 이슈: 완료되지 않은 이슈를 Jira 상태(`In Progress` 등)별로 묶어 보여 줍니다.
- 오늘 일정: 오늘 예정(SCHEDULED)이나 마감(DEADLINE)이 있는 이슈.
- 최근 7일 시간 기록: 최근 7일 안에 시간을 기록(clock)한 이슈.

이슈 파일이 없으면 `C-c j g`로 먼저 동기화하라는 안내가 나옵니다. 대시보드에서 이슈 줄에 커서를 두고 `RET`을 누르면 해당 Org 항목으로 이동합니다. `org-jira/` 폴더는 일반 에이전다 파일 목록에도 추가됩니다.

**시간 기록과 Jira 작업 로그: `C-c j t`**

- Org 이슈 항목에서 `C-c C-x C-i`(clock in)로 시간 기록을 시작하고 `C-c C-x C-o`(clock out)로 끝냅니다.
- 시간 기록 이력은 Emacs를 다시 시작해도 남습니다(`org-clock-save.el`, Git이 무시). 진행 중이던 기록은 저장하지 않으므로, 끄기 전에 clock out 하세요.
- 이슈 항목(또는 대시보드의 이슈 줄)에서 `C-c j t`를 누르면 그 항목의 시간 기록을 Jira 작업 로그로 보냅니다.
- 실제 Jira 서버로 보내는 동작은 자동 테스트로 확인하지 못했습니다. 처음에는 테스트 이슈로 확인해 보세요.

## 13. LLM (사내 게이트웨이)

사내 OpenAI 호환 게이트웨이를 gptel로 씁니다. 시작할 때는 gptel을 로드하지 않고, `C-c l` 명령을 처음 쓸 때 로드합니다.

### 설정

1. `custom.el`에 게이트웨이 정보를 넣습니다(Git이 추적하지 않음).
   ```elisp
   (setq init-llm-gateway-host "llm-gw.example.com"        ; 포트가 있으면 "host:8080"
         init-llm-gateway-models '(model-a model-b)        ; 게이트웨이의 모델 이름. 첫 모델이 기본
         ;; 기본값과 다를 때만 설정
         init-llm-gateway-endpoint "/v1/chat/completions"
         init-llm-gateway-protocol "https")
   ```
2. API 키는 `.authinfo.gpg`(또는 `.authinfo`)에 넣습니다. `machine`은 `init-llm-gateway-host`와 똑같이(포트 포함), `login`은 `apikey`로 씁니다.
   ```text
   machine llm-gw.example.com login apikey password <API 키>
   ```
3. 다시 시작할 필요는 없습니다. 다음 `C-c l` 명령이 바뀐 설정으로 백엔드를 다시 만듭니다.

주소를 설정하지 않은 상태에서 `C-c l` 명령을 쓰면 "LLM 게이트웨이 주소가 없습니다. custom.el에 init-llm-gateway-host를 설정하세요."라는 안내가 나옵니다. 키는 auth-source에서만 읽고 로그에 남기지 않습니다.

### 키

| 키 | 명령 | 설명 |
|---|---|---|
| `C-c l l` | `init-llm-chat` | 대화 버퍼 열기 |
| `C-c l s` | `init-llm-send` | 커서까지의 내용(또는 선택 영역)을 보내고 응답을 그 자리에 삽입 |
| `C-c l r` | `init-llm-rewrite` | 선택 영역 다시 쓰기 |
| `C-c l m` | `init-llm-menu` | gptel 메뉴(모델, 시스템 프롬프트, 출력 위치 등) |

대화 버퍼에서는 `C-c RET`로도 보낼 수 있습니다(gptel 기본 키). 응답은 스트리밍으로 받습니다(Windows 기본 curl 사용). 사내 게이트웨이에 대한 실제 호출은 아직 검증하지 않았고, 로컬 가짜 서버로 요청 경로, `Authorization: Bearer` 헤더, 한글 송수신, 스트리밍을 확인했습니다.

## 13-1. 코딩 에이전트

[agent-shell](https://github.com/xenodium/agent-shell)로 ACP(Agent Client Protocol) 코딩 에이전트를 Emacs 버퍼에서 씁니다. `user-lisp/init-agent.el`이 설정합니다. 시작할 때는 agent-shell을 로드하지 않고 `C-c a`를 처음 쓸 때 로드합니다.

`C-c a`(`init-agent-start`)를 누르고 에이전트를 고르면 대화 버퍼가 열립니다.

| 항목 | 필요한 프로그램 | 인증 |
|---|---|---|
| Claude Code | `claude-agent-acp` | 기존 Claude Code 로그인(개인 계정) |
| Gemini CLI | `gemini` (`--experimental-acp`로 실행) | 기존 Google 로그인(개인 계정) |
| Qwen Code (회사 게이트웨이) | `qwen` (`--acp`로 실행) | 13절의 사내 게이트웨이 주소·모델·키 |

### 설치

```powershell
npm install -g @agentclientprotocol/claude-agent-acp @qwen-code/qwen-code @google/gemini-cli
```

프로그램이 PATH에 없으면 `C-c a`가 "qwen이(가) 없습니다. 설치: npm install -g @qwen-code/qwen-code"처럼 설치 명령을 알려 줍니다. npm 전역 설치물은 Windows에서 `.cmd` 파일이지만 Emacs가 그대로 실행하므로 따로 설정할 것은 없습니다.

### 처음 로그인 (Claude Code, Gemini CLI)

Emacs 안에서는 로그인 창을 띄우지 않고, 터미널에서 각 도구로 한 번 로그인해 둔 정보를 씁니다.

- Claude Code: 터미널에서 `claude`를 실행해 로그인합니다(`claude-agent-acp`가 같은 로그인 정보를 씀).
- Gemini CLI: 터미널에서 `gemini`를 실행해 "Login with Google"로 로그인합니다.

### 회사 게이트웨이 (Qwen Code)

13절의 gptel 설정을 그대로 함께 씁니다. 따로 설정할 것은 없습니다.

- 주소: `init-llm-gateway-protocol` + `init-llm-gateway-host` + 엔드포인트에서 `/chat/completions`를 뺀 경로. 예: `https://llm-gw.example.com/v1` (포트가 있으면 `https://llm-gw.example.com:8443/v1`)
- 모델: `init-llm-gateway-models`의 첫 모델
- 키: authinfo의 `machine <호스트> login apikey` 항목

주소는 `OPENAI_BASE_URL`, 모델은 `OPENAI_MODEL`, 키는 `OPENAI_API_KEY` 환경 변수로 `qwen` 프로세스에만 넘깁니다. 키는 파일·로그·`*Messages*`에 남기지 않습니다. Qwen Code는 처음 인증할 때 `~/.qwen/settings.json`에 인증 방식(`"selectedType": "openai"`)만 기록하고 키는 기록하지 않습니다(확인함). 주소·모델·키가 없으면 13절과 같은 안내가 나옵니다(모델이 없으면 "init-llm-gateway-models에 모델을 설정하세요").

### 목록 바꾸기

목록은 `init-agent-definitions`(이름과 시작 함수의 짝)입니다. 나중에 게이트웨이용 Claude Code 같은 항목을 하나 추가할 수 있습니다.

### 검증 범위

- 확인함: 키·환경 변수·인증 전달과 키 누출 없음(자동 테스트), Qwen Code를 가짜 게이트웨이 주소로 띄워 ACP 연결·인증·세션 생성까지(대화는 보내지 않음).
- 미검증: 실제 사내 게이트웨이로의 Qwen Code 호출, Claude Code·Gemini CLI 대화 버퍼에서의 한글 질문·응답(개인 계정으로 GUI에서 직접 확인 필요).
- 이미 열린 Qwen 셸을 저장된 세션으로 다시 열면(agent-shell 세션 복원) 이 설정을 거치지 않으므로 `C-c a`로 새로 시작하세요.

## 14. 환경 점검 (`M-x init-env-check`)

```text
환경 점검: native-comp=MISSING | modules=OK | treesit=OK | sqlite=OK | missing tools: none
```

| 항목 | 의미 | MISSING일 때 |
|---|---|---|
| native-comp | 패키지를 네이티브 코드로 컴파일 | 동작에는 문제 없고 느릴 뿐. scoop의 `31.1_1` 빌드는 native-comp가 없음 |
| modules | 동적 모듈(.dll) 로드 | 모듈 패키지 사용 불가 |
| treesit | tree-sitter | tree-sitter 모드 사용 불가 |
| sqlite | 내장 SQLite | org-roam 등 사용 불가 |
| missing tools | `init-env-required-tools` 중 PATH에 없는 도구 | 1절의 표대로 설치 |

점검할 도구 목록은 `M-x customize-variable RET init-env-required-tools`로 바꿀 수 있습니다.

## 15. 테스트

저장소 루트에서:

```powershell
emacs -Q --batch -l test/run-tests.el
```

`test/` 아래의 모든 `*-test.el`을 실행합니다(약 4분, GUI·네트워크 테스트까지 켜면 약 6분). 실패가 하나라도 있으면 종료 코드 1을 돌려줍니다. 테스트는 저장소의 `elpa/`, `tree-sitter/`, `.cache/`에 설치된 패키지·문법·서버를 쓰고, 없으면 해당 항목만 건너뜁니다. 한 파일만 실행하려면:

```powershell
emacs -Q --batch -l ert -l test/init-coding-test.el -f ert-run-tests-batch-and-exit
```

환경 변수로 켜는 테스트:

| 환경 변수 | 켜지는 테스트 |
|---|---|
| `EMACS_TEST_GUI=1` | 실제 GUI 창이 필요한 글꼴·한/영 키·Windows IME 테스트 (창이 잠깐 떴다가 닫힘) |
| `EMACS_TEST_NETWORK=1` | 빈 패키지 폴더에 Org를 실제로 내려받아 서명 확인 후 설치하는 테스트 (약 2분) |

```powershell
$env:EMACS_TEST_GUI = '1'; emacs -Q --batch -l test/run-tests.el
```

| 테스트 파일 | 확인하는 것 |
|---|---|
| `early-init-test.el` | 시작 성능 설정과 복원 시점, quickstart 사용 |
| `init-coding-test.el` | 실제 cp949/UTF-8 파일과 실제 프로그램 출력의 판별 |
| `init-env-test.el` | 환경 점검 결과와 출력 형식 |
| `init-modules-test.el` | 모듈이 없거나 오류가 나도 나머지가 로드되는지 |
| `init-package-test.el` | MSYS gpg로 Windows 경로의 keyring에서 서명 확인 |
| `init-quickstart-test.el` | 시작 중 설치 시 quickstart 갱신 지연과 복구 |
| `startup-test.el` | 시작 직후 transient·dired·agent-shell이 로드되지 않았는지, browse-url 미리 지정 값, `C-c j` 메뉴, `C-c a` |
| `init-completion-test.el` | 완성 스타일, 키, ripgrep·fd·xref의 한글 검색 |
| `init-recent-test.el` | 최근 파일 목록·화면 키·한글 경로, 시작 조건(GUI는 `EMACS_TEST_GUI=1`) |
| `init-git-test.el` | scoop shim 해석, Magit 연결 |
| `init-prog-test.el` | 언어 서버 선택, 실제 Python/C/Rust/TypeScript 진단, 포맷, dape |
| `init-shell-test.el` | 모드 연결, 배치 파일 cp949 저장·실행·Blinter, Bash/PowerShell 진단 |
| `init-org-test.el` | Org 버전 보장, 대시보드, 메뉴 항목, 시간 기록 |
| `init-llm-test.el` | 게이트웨이 백엔드 구성, authinfo 키, 기본 주소, 안내 오류 |
| `init-agent-test.el` | `C-c a`, 에이전트 목록, Qwen Code 환경 변수·키 전달(포트 포함, 키 누출 없음), 설치 안내 |
| `init-input-test.el` | 3벌식 390 입력, 전환 키, 한자 키, 검색 중 전환 |
| `init-font-test.el` | 글꼴 적용과 새 창·데몬 창 |
| `user-lisp-test.el` | 모든 모듈이 새 `emacs -Q`에서 경고 없이, 설치 시도 없이 컴파일되는지 |
| `gitignore-test.el` | 비밀값·개인 경로가 들어가는 실행 중 파일을 Git이 무시하는지 |
| `emacs-jira-test.el` | URL 정리, 토큰 헤더, 이슈 키 추출, 메뉴 등록 |

## 16. 문제 해결

| 증상 | 확인할 것 |
|---|---|
| 시작할 때 `*Warnings*`가 뜸 | `emacs -Q --batch -l test/run-tests.el`로 테스트 확인. 모듈 하나가 실패하면 `모듈 로드 실패: <이름>` 경고만 남고 나머지는 로드됨 |
| 첫 시작이 오래 걸림 | 패키지 약 40개를 내려받는 중(약 4~5분). 두 번째부터 1초 안쪽 |
| 패키지 설치 중 `Failed to verify signature` | `gpg`가 PATH에 있는지 확인. Git for Windows의 gpg는 자동으로 경로를 맞춤 |
| `.el`을 고쳤는데 반영이 안 됨 | 시작할 때 자동으로 다시 컴파일됨. 지금 바로 하려면 `C-u M-x prepare-user-lisp` |
| 패키지를 지웠거나 옮긴 뒤 이상함 | `M-x package-quickstart-refresh` 후 다시 시작 |
| 언어 서버가 안 붙음 | 에코 영역 안내 확인, `M-x init-env-check`, `M-x eglot-reconnect` |
| C 파일에서 `M-.`가 "No definitions found" | clangd도 tags 파일도 못 찾은 것. `M-x citre-update-this-tags-file`로 tags 파일을 만들거나 다시 만들기(10절) |
| C 파일에 `'stdio.h' file not found` | `gcc`가 PATH에 있는지 확인. 프로젝트 빌드 설정은 `compile_commands.json`이나 `.clangd`로 지정 |
| Python에서 새로 설치한 패키지를 못 찾음 | `M-x eglot-reconnect` (프로젝트 밖 폴더는 감시하지 않음, 10절) |
| `C-x p g`가 "'xargs'은(는) ... 아닙니다" 오류 | Git for Windows가 설치되어 있는지(`git --exec-path`) 확인. 원격(TRAMP) 폴더 검색에는 아직 대응하지 않음 |
| `M-s r`에 결과가 없음 | 검색어는 두 글자 이상. cp949 파일 안의 한글은 찾지 못함(5절) |
| 한/영 키가 안 먹음 | Windows IME가 키를 가져가는 경우. `C-\`나 `S-SPC` 사용(6절) |
| 한글이 두 번 조합됨 | Windows IME를 영문으로 |
| Jira에서 아이디/비밀번호를 물어봄 | 토큰을 찾지 못한 상태. `C-c j v`로 `token=` 확인 |
| 이슈 키가 엉뚱하게 잡힘 | `UTF-8`, `SHA-256`처럼 대문자-숫자 형태의 단어도 키로 인식됨. `C-u`로 직접 입력 |
| 이슈 키를 못 찾음 (org-jira 댓글 항목 안) | 이슈 제목 줄에서 실행하거나 `C-u`로 입력 |
| `C-c l`에서 키 오류 | `.authinfo`의 `machine`이 `init-llm-gateway-host`와 똑같은지(포트 포함), `login apikey`인지 확인 |
| `C-c a`에서 "...이(가) 없습니다" | 안내된 `npm install -g ...` 실행 후 `where.exe qwen` 등으로 PATH 확인. PATH를 바꿨으면 Emacs 다시 시작 |
| Claude Code·Gemini CLI가 인증에 실패 | 터미널에서 `claude`나 `gemini`로 한 번 로그인했는지 확인(13-1절) |
| 한글이 깨짐 | `C-x RET r`로 인코딩 지정. 섞인 출력인지 확인(5절) |

## 17. 단축키 요약

| 키 | 기능 | 절 |
|---|---|---|
| `C-c j` | Jira 메뉴 (대시보드 `a`, 작업 로그 `t` 포함) | 4, 12 |
| `C-c l l/s/r/m` | LLM 대화/보내기/다시 쓰기/메뉴 | 13 |
| `C-c a` | 코딩 에이전트 시작(Claude Code, Gemini CLI, Qwen Code) | 13-1 |
| `C-c c a/r/f` | 코드 액션/이름 바꾸기/포맷 | 10 |
| `M-.`, `M-?` | 정의/참조 찾기 (C/C++는 Eglot에서 못 찾으면 citre tags로 이어 찾음) | 10 |
| `C-x g` | Magit | 9 |
| `C-x b`, `M-y`, `M-s r/l/d/g`, `M-g i/o/e/f` | consult 검색·이동 | 8 |
| `C-.`, `C-h B` | embark 동작 메뉴, 키 목록 | 8 |
| `C-x C-r`, `C-c r` | 최근 파일 전체 검색, 최근 파일 화면 | 8-1 |
| `1`~`9`, `0`, `RET`, `g`, `q` | 최근 파일 화면 안에서 열기·새로 고침·닫기 | 8-1 |
| `C-\`, `S-SPC`, 한/영 | 한글/영문 전환 | 6 |
| `M-z`, `M-Z` | 붙여넣기, 글자까지 지우기 | 6-1 |
| `C-z`, `C-S-z` | 실행 취소, 다시 실행 | 6-1 |
| `C-c u` | 실행 취소 트리(vundo) | 6-1 |
| `C-Insert`, `S-Insert`, `S-Delete` | 복사, 붙여넣기, 잘라내기 (Emacs 기본) | 6-1 |
| 한자 (입력기가 켜져 있으면 `F9`도) | 한자 변환 | 6 |
| `C-c C-l`, `C-c C-c`, `C-c C-a` (배치 파일) | Blinter 검사, 실행, 인자와 함께 실행 | 11 |
