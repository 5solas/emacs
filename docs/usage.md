# 사용 방법

## 1. 설치와 실행

### 필요한 것

| 항목 | 설치 | 용도 |
|---|---|---|
| GNU Emacs 31 | `scoop install emacs` (extras 버킷) | 필수 |
| Git | `scoop install git` | 설정 저장소 관리 |
| GnuPG | `scoop install gpg` | `.authinfo.gpg` 암호화를 쓸 때만 |

앞으로 추가할 기능용 도구(gcc, clangd, rust-analyzer, uv, node, pwsh, ripgrep, fd, universal-ctags)는 `M-x init-env-check`로 빠진 것을 확인할 수 있습니다.

### 실행

이 저장소는 그 자체가 Emacs 설정 디렉터리(`user-emacs-directory`)입니다. 위치에 따라 두 가지 방법이 있습니다.

**방법 A: 원하는 위치에 두고 `--init-directory`로 실행 (권장)**

```powershell
runemacs --init-directory=D:/work/emacs/main
```

바탕화면이나 시작 메뉴 바로 가기의 "대상"에 위 명령을 넣어 두면 편합니다. 다른 Emacs 설정(예: `~/.config/emacs`의 Doom Emacs)과 함께 쓸 수 있습니다.

**방법 B: 기본 위치에 두기**

`~/.emacs.d`에 클론하면 옵션 없이 `runemacs`만으로 이 설정이 로드됩니다. Emacs는 `~/.emacs.d`가 있으면 `~/.config/emacs`보다 그쪽을 먼저 씁니다. Windows에서 `~`는 `HOME` 환경 변수가 있으면 그 폴더(예: `C:\Users\<사용자>`), 없으면 `%APPDATA%`입니다.

**서버 모드로 쓸 때**

Windows에서는 서버 파일이 설정 디렉터리 아래 `server/server`에 만들어집니다. 방법 A로 실행했다면 `emacsclientw`에 그 위치를 알려 줘야 합니다.

```powershell
emacs --init-directory=D:/work/emacs/main --bg-daemon
emacsclientw --server-file=D:/work/emacs/main/server/server -c
```

방법 B라면 `emacsclientw -c`만으로 연결됩니다.

### 처음 시작할 때 일어나는 일

1. `early-init.el`: 시작 성능 설정 적용
2. `user-lisp/`: Emacs 31이 모듈을 byte-compile하고 `.user-lisp-autoloads.el` 생성 (터미널에 "Wrote ...elc"가 보일 수 있음)
3. `init.el`: 인코딩 정책 적용 → MELPA에서 jira.el, org-jira 설치(처음 한 번만, 인터넷 필요) → Jira 메뉴 등록

## 2. Jira 연결 설정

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

인증 파일은 이 순서로 찾습니다: `<설정 디렉터리>/.authinfo.gpg` → `<설정 디렉터리>/.authinfo` → `~/.authinfo.gpg` → `~/.authinfo` → `~/.netrc`.

### 설정 점검

`C-c j v`를 실행하면 에코 영역에 상태가 나옵니다.

```text
Jira 설정 점검(Config Check): URL=OK (jira.example.com) | jira=OK | org-jira=OK | working-dir=OK | token=OK
```

`token=MISSING`이면 `machine` 값이 서버 주소와 정확히 같은지 확인하세요.

## 3. Jira 메뉴 (`C-c j`)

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

**이슈 키 자동 인식.** `d`, `o`, `w`, `y`, `u`는 커서가 있는 곳에서 이슈 키를 찾아 바로 씁니다. 찾는 순서는 다음과 같습니다.

1. Org 항목의 `ID` 속성 (상위 항목에서 이어받음)
2. Org 항목의 `issue-key` 속성
3. Org 제목 안의 키
4. jira.el 화면의 현재 이슈
5. 현재 줄의 텍스트 (커서 위의 키를 우선)
6. 버퍼 이름

키를 찾지 못하면 직접 입력을 받습니다. 찾은 키 대신 다른 키를 입력하려면 `C-u`를 먼저 누릅니다(예: `C-u C-c j w`). 소문자로 입력해도 대문자로 바뀝니다.

## 4. 한글 인코딩

별도 조작 없이 다음처럼 동작합니다.

| 상황 | 동작 |
|---|---|
| 새 파일 저장 | UTF-8 (Windows에서는 줄바꿈 CRLF) |
| 기존 파일 열기 | UTF-8로 읽을 수 있으면 UTF-8, 아니면 cp949로 판별 |
| cp949 파일 저장 | 원래의 cp949 유지 (UTF-8로 몰래 바뀌지 않음) |
| 외부 프로그램 출력 (cmd, pwsh, python, git 등) | 파일과 같은 규칙으로 판별 |
| Eglot(언어 서버), vc-git | 자체 지정한 인코딩 사용 (영향 없음) |

판별이 틀렸을 때는 `C-x RET r`(`revert-buffer-with-coding-system`)로 인코딩을 지정해 다시 읽습니다. 저장할 인코딩을 바꾸려면 `C-x RET f`(`set-buffer-file-coding-system`)를 씁니다.

**알려진 한계:** 한 번 실행한 프로그램의 출력 안에 cp949와 UTF-8이 섞이면(예: cp949 배치 파일이 한글을 출력한 뒤 python을 실행) 전체를 한 인코딩으로 읽기 때문에 깨질 수 있습니다.

## 5. 환경 점검 (`M-x init-env-check`)

```text
환경 점검: native-comp=MISSING | modules=OK | treesit=OK | sqlite=OK | missing tools: ctags
```

| 항목 | 의미 | MISSING일 때 |
|---|---|---|
| native-comp | 패키지를 네이티브 코드로 컴파일 | 동작에는 문제 없고 느릴 뿐. scoop의 `31.1_1` 빌드는 native-comp가 없음 |
| modules | 동적 모듈(.dll) 로드 | ghostel(터미널) 같은 모듈 패키지 사용 불가 |
| treesit | tree-sitter | tree-sitter 기반 모드 사용 불가 |
| sqlite | 내장 SQLite | org-roam, org-node 등 사용 불가 |
| missing tools | `init-env-required-tools` 중 `exec-path`에 없는 도구 | `scoop install <도구>` |

점검할 도구 목록은 `M-x customize-variable RET init-env-required-tools`로 바꿀 수 있습니다.

## 6. 테스트

저장소 루트에서:

```powershell
emacs -Q --batch -l test/run-tests.el
```

`test/` 아래의 모든 `*-test.el`을 실행합니다. 실패가 하나라도 있으면 종료 코드 1을 돌려줍니다. 한 파일만 실행하려면:

```powershell
emacs -Q --batch -l ert -l test/init-coding-test.el -f ert-run-tests-batch-and-exit
```

| 테스트 파일 | 확인하는 것 |
|---|---|
| `early-init-test.el` | 시작 성능 설정과 복원 시점 |
| `init-coding-test.el` | 실제 cp949/UTF-8 파일과 실제 프로그램 출력의 판별 (Windows 전용 항목 포함) |
| `init-env-test.el` | 환경 점검 결과와 출력 형식 |
| `user-lisp-test.el` | `user-lisp/`의 모든 모듈이 경고 없이 컴파일되는지 |
| `emacs-jira-test.el` | URL 정리, 토큰 헤더, 이슈 키 추출, 메뉴 등록 |

## 7. 문제 해결

| 증상 | 확인할 것 |
|---|---|
| 시작할 때 `*Warnings*`가 뜸 | `emacs -Q --batch -l test/run-tests.el`로 컴파일 경고 테스트 확인 |
| `.el`을 고쳤는데 반영이 안 됨 | 시작할 때 자동으로 다시 컴파일되며, 지금 바로 하려면 `C-u M-x prepare-user-lisp` |
| Jira에서 아이디/비밀번호를 물어봄 | 토큰을 찾지 못한 상태. `C-c j v`로 `token=` 확인 |
| 이슈 키가 엉뚱하게 잡힘 | `UTF-8`, `SHA-256`처럼 대문자-숫자 형태의 단어도 키로 인식됨. `C-u`로 직접 입력 |
| 이슈 키를 못 찾음 (org-jira 댓글 항목 안) | 댓글 항목에는 숫자 ID가 따로 있어서 상위 이슈 키를 이어받지 못함. 이슈 제목 줄에서 실행하거나 `C-u`로 입력 |
| 한글이 깨짐 | `C-x RET r`로 인코딩 지정. 섞인 출력인지 확인 (4절의 한계) |
