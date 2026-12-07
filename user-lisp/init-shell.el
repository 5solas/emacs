;;; init-shell.el --- Bash/PowerShell/Batch 스크립트 설정 -*- lexical-binding: t; coding: utf-8; -*-

;; - .sh: bash tree-sitter 문법이 있으면 bash-ts-mode, 없으면 sh-mode로 엶. 문법이 없을 때
;;   bash-ts-mode로 바꾸면 설치 확인 질문과 경고가 생기므로, 파일을 열 때마다 확인함.
;;   bash-language-server가 있으면 Eglot으로 연결해 ShellCheck 진단과 shfmt 포맷을 받음.
;; - .ps1/.psm1/.psd1: powershell.el. PowerShell Editor Services를
;;   M-x powershell-install-langserver로 한 번 설치하면 Eglot으로 연결함.
;; - .bat/.cmd: bat-mode. C-c C-l은 Blinter 린트, C-c C-c는 실행, C-c C-a는 인자를 넣어 실행.
;;   cmd.exe는 배치 파일을 콘솔 코드 페이지(cp949)로 읽으므로, 새 파일이나 ASCII로만 된
;;   파일은 cp949로 저장함. 이미 UTF-8 한글이 든 파일은 원래 인코딩을 유지함(설계의
;;   "배치 파일은 cp949로 저장"과 다르지만, 기존 한글을 깨뜨리지 않기 위함).
;;   chcp 65001 줄이 있는 파일은 cmd가 UTF-8로 읽으므로 UTF-8로 저장함.
;; - 셸: M-x init-shell-pwsh, M-x init-shell-git-bash. Emacs와 셸 사이의 입출력은 UTF-8로
;;   주고받음. 단, Git Bash 안에서 실행한 cmd·ipconfig 같은 Windows 콘솔 프로그램은 콘솔
;;   코드 페이지(cp949)로 출력하므로 한글이 깨진 바이트로 보임(mintty와 같은 한계).
;;   필요하면 Git Bash에서 chcp.com 65001을 먼저 실행하거나 *pwsh*에서 실행함.

(require 'use-package)

(declare-function bash-ts-mode "sh-script")
(declare-function comint-check-proc "comint")
(declare-function comint-osc-process-output "comint")
(declare-function powershell-langserver-file-name "powershell")
(declare-function shell-mode "shell")
(defvar sh-shell)
(defvar comint-process-echoes)

;;; Bash

(defun init-shell-sh-mode ()
  "bash tree-sitter 문법이 있으면 `bash-ts-mode', 없으면 `sh-mode'를 켠다."
  (if (and (fboundp 'treesit-language-available-p)
           (treesit-language-available-p 'bash))
      (bash-ts-mode)
    (sh-mode)))

;; treesit-enabled-modes와 달리 문법 유무를 파일을 열 때 판단함. 시작 중에 문법을 로드하지
;; 않고, 세션 중에 문법을 설치해도 다음에 여는 파일부터 바로 적용됨.
(add-to-list 'major-mode-remap-alist '(sh-mode . init-shell-sh-mode))

(defun init-shell-sh-eglot-ensure ()
  "bash/sh 스크립트 파일이고 bash-language-server가 있으면 Eglot을 연결한다.
서버가 없으면 아무것도 하지 않아 파일 열기를 방해하지 않음."
  (when (and buffer-file-name
             (memq (bound-and-true-p sh-shell) '(sh bash))
             (executable-find "bash-language-server"))
    (eglot-ensure)))

;; :no-require는 byte-compile 중에 패키지를 미리 로드하지 않게 함. Emacs 31은 시작할 때
;; user-lisp/를 컴파일하므로, 이것이 없으면 그 시작에 sh-script와 treesit이 로드됨.
(use-package sh-script
  :ensure nil
  :no-require t
  :defer t
  :hook (sh-base-mode . init-shell-sh-eglot-ensure))

;;; PowerShell

(defun init-shell-powershell-langserver-installed-p ()
  "PowerShell Editor Services가 설치되어 있고 pwsh가 있으면 non-nil을 반환한다."
  (and (executable-find "pwsh")
       (fboundp 'powershell-langserver-file-name)
       (let ((langserver-directory (powershell-langserver-file-name)))
         (and langserver-directory
              (file-exists-p
               (expand-file-name "PowerShellEditorServices/Start-EditorServices.ps1"
                                 langserver-directory))))))

(defun init-shell-powershell-eglot-ensure ()
  "PowerShell 언어 서버가 설치되어 있으면 Eglot을 연결한다.
서버 등록(`eglot-server-programs')은 powershell.el이 Eglot을 로드할 때 함."
  (when (and buffer-file-name (init-shell-powershell-langserver-installed-p))
    (eglot-ensure)))

(defun init-shell--powershell-unzip-with-windows-tar (unzip-function zip-file destination)
  "unzip 명령이 없으면 Windows 내장 tar.exe로 ZIP-FILE을 DESTINATION에 푼다.
UNZIP-FUNCTION은 원래의 `powershell--unzip-file'. 그 함수는 unzip을 부르는데,
unzip은 Git Bash 안에서만 PATH에 있어 보통 실행한 Emacs에서는 설치가 실패함."
  (let ((windows-tar (and (eq system-type 'windows-nt)
                          (getenv "SystemRoot")
                          (expand-file-name "System32/tar.exe" (getenv "SystemRoot")))))
    (if (or (executable-find "unzip")
            (not (and windows-tar (file-executable-p windows-tar))))
        (funcall unzip-function zip-file destination)
      (make-directory destination t)
      ;; 한글이 든 경로도 tar가 찾을 수 있도록 인자를 시스템 코드 페이지로 넘김.
      (let* ((coding-system-for-write locale-coding-system)
             (exit-code (call-process windows-tar nil nil nil
                                      "-xf" (init-shell--native-path zip-file)
                                      "-C" (init-shell--native-path destination))))
        (unless (eq exit-code 0)
          (error "압축을 풀지 못했습니다: %s (종료 코드 %s)" zip-file exit-code))))))

(defun init-shell--require-eglot (&rest _)
  "Eglot을 로드한다.
powershell.el의 설치 명령은 마지막에 `eglot-server-programs'에 서버를 등록하는데,
Eglot이 로드되지 않았으면 그 변수가 없어 오류가 나므로 미리 로드함."
  (require 'eglot))

(with-eval-after-load 'powershell
  (advice-add 'powershell--unzip-file :around
              #'init-shell--powershell-unzip-with-windows-tar)
  (advice-add 'powershell-install-langserver :before #'init-shell--require-eglot))

;; use-package는 byte-compile 중에는 :ensure를 컴파일할 때 한 번만 실행하고 .elc에 남기지
;; 않음. Emacs 31은 init.el이 MELPA를 등록하기 전에 user-lisp/를 컴파일하므로, MELPA에만 있는
;; powershell은 그때 설치에 실패하고(*Warnings* 발생) 이후 시작에서도 설치되지 않음.
;; 그래서 이 선언은 로드할 때 펼쳐, 설치 확인이 MELPA 등록 뒤인 실행 시점에 일어나게 함.
;; .ps1/.psm1/.psd1 연결은 powershell 패키지의 autoload가 하므로 :mode를 따로 두지 않음.
(eval '(use-package powershell
         :ensure t
         :hook (powershell-mode . init-shell-powershell-eglot-ensure))
      t)

;;; Batch

(defun init-shell--native-path (file)
  "FILE의 절대 경로. Windows에서는 cmd.exe가 읽을 수 있게 구분자를 \\로 바꿈."
  (let ((path (expand-file-name file)))
    (if (eq system-type 'windows-nt)
        (subst-char-in-string ?/ ?\\ path)
      path)))

(defun init-shell--quote-path (file)
  "FILE을 셸 명령에 넣을 수 있게 인용한 문자열.
Windows 경로에는 큰따옴표가 들어갈 수 없으므로 cmd.exe 방식으로 감싸기만 함."
  (if (eq system-type 'windows-nt)
      (format "\"%s\"" (init-shell--native-path file))
    (shell-quote-argument (expand-file-name file))))

(defun init-shell-blinter-command (file)
  "FILE을 Blinter로 검사하는 셸 명령 문자열."
  (concat "blinter " (init-shell--quote-path file)))

(defun init-shell-bat-run-command (file &optional args)
  "배치 FILE을 실행하는 셸 명령 문자열. /d로 cmd의 AutoRun 설정을 건너뜀.
ARGS가 비어 있지 않으면 인용한 경로 뒤에 그대로 붙임(인자 안의 인용은 사용자가 정함).
cmd /c는 따옴표가 두 개를 넘으면 처음과 마지막 따옴표를 지워 경로 인용이 깨지므로,
/s와 함께 명령 전체를 따옴표로 한 번 더 감싸 그 둘만 지워지게 함."
  (concat "cmd.exe /d /s /c \"" (init-shell--quote-path file)
          (if (and args (not (string-empty-p args)))
              (concat " " args)
            "")
          "\""))

(defun init-shell--compilation-start (command mode buffer-name)
  "COMMAND를 cmd 셸로 실행하고 MODE로 BUFFER-NAME 버퍼에 출력한 뒤 그 버퍼를 반환한다."
  (let ((shell-file-name (if (eq system-type 'windows-nt)
                             (expand-file-name "cmdproxy.exe" exec-directory)
                           shell-file-name))
        (shell-command-switch (if (eq system-type 'windows-nt)
                                  "-c"
                                shell-command-switch))
        ;; 명령줄 인자는 프로세스 입력 인코딩으로 변환됨. 기본 정책(UTF-8)대로 변환하면
        ;; 한글 경로가 깨져 cmd가 파일을 찾지 못하므로 시스템 코드 페이지(cp949)를 씀.
        ;; 출력 디코딩은 바인딩하지 않으므로 init-coding의 자동 판별을 그대로 따름.
        (coding-system-for-write locale-coding-system))
    (compilation-start command mode (lambda (_mode) buffer-name))))

(defun init-shell--batch-file-name ()
  "현재 버퍼를 저장하고 파일 이름을 반환한다. 파일이 없는 버퍼면 `user-error'."
  (unless buffer-file-name
    (user-error "배치 파일을 먼저 저장하세요"))
  (save-buffer)
  buffer-file-name)

(defun init-shell--blinter-file ()
  "Blinter 출력에서 현재 위치 앞의 \"Batch File Analysis:\" 머리글이 가리키는 파일."
  (save-excursion
    (save-match-data
      (when (re-search-backward "^ *Batch File Analysis: \\(.+?\\) *$" nil t)
        (match-string-no-properties 1)))))

(defconst init-shell--blinter-error-regexp
  ;; 예: "Line 3: Missing label for GOTO statement (E002)". 줄에는 파일 이름이 없으므로
  ;; 머리글에서 찾음. 규칙 번호 접두사 E/SEC는 오류, W는 경고, 나머지(S, P)는 정보.
  '("^Line \\([0-9]+\\): .*(\\(?:E\\|SEC\\|\\(W\\)\\|\\([A-Z]+\\)\\)[0-9]+)$"
    init-shell--blinter-file 1 nil (2 . 3))
  "Blinter 출력 줄을 `compilation-error-regexp-alist' 형식으로 나타낸 것.")

(defvar compilation-error-regexp-alist)

(define-derived-mode init-shell-blinter-mode compilation-mode "Blinter"
  "Blinter 결과 버퍼의 모드. 오류 줄에서 RET로 배치 파일의 해당 줄로 이동함."
  (setq-local compilation-error-regexp-alist
              (list init-shell--blinter-error-regexp)))

(defun init-shell-blinter ()
  "현재 배치 파일을 저장하고 Blinter로 검사한다. 결과 버퍼를 반환한다."
  (interactive)
  (unless (executable-find "blinter")
    (user-error "blinter가 없습니다. `uv tool install Blinter'로 설치하세요"))
  (init-shell--compilation-start
   (init-shell-blinter-command (init-shell--batch-file-name))
   #'init-shell-blinter-mode
   "*blinter*"))

(defun init-shell-bat-run ()
  "현재 배치 파일을 저장하고 실행한다. 결과 버퍼를 반환한다.
pause나 set /p처럼 입력을 받는 배치 파일을 위해 결과 버퍼에서 입력할 수 있음."
  (interactive)
  (init-shell--compilation-start
   (init-shell-bat-run-command (init-shell--batch-file-name))
   t
   "*bat-run*"))

(defun init-shell-bat-run-args (args)
  "현재 배치 파일을 저장하고 ARGS를 인자로 넘겨 실행한다. 결과 버퍼를 반환한다.
기본 `bat-run-args'는 경로를 인용하지 않아 공백이 든 경로에서 실패하므로 대체함."
  (interactive (list (read-string "인자: " nil 'init-shell-bat-run-args-history)))
  (init-shell--compilation-start
   (init-shell-bat-run-command (init-shell--batch-file-name) args)
   t
   "*bat-run*"))

(defun init-shell--bat-search (regexp)
  "버퍼 전체에서 REGEXP를 대소문자 구분 없이 찾으면 non-nil을 반환한다."
  (save-excursion
    (save-restriction
      (widen)
      (goto-char (point-min))
      (let ((case-fold-search t))
        (re-search-forward regexp nil t)))))

(defun init-shell--bat-utf-8-p ()
  "배치 파일에 chcp 65001 줄이 있어 cmd가 UTF-8로 읽으면 non-nil을 반환한다."
  (init-shell--bat-search "^[ \t]*@?chcp\\(?:\\.com\\)?[ \t]+65001\\(?:[^0-9]\\|$\\)"))

(defun init-shell--bat-set-text-coding (coding-system)
  "버퍼의 저장 인코딩을 CODING-SYSTEM으로 바꾸고 줄바꿈 방식은 유지한다.
새 파일은 CRLF로 저장함. LF만 쓰면 cmd의 GOTO/CALL 레이블 탐색이 어긋날 수 있음."
  (set-buffer-file-coding-system
   (if (file-exists-p buffer-file-name)
       (coding-system-change-text-conversion buffer-file-coding-system coding-system)
     (coding-system-change-eol-conversion coding-system 'dos))
   nil t))

(defun init-shell--bat-use-utf-8-if-chcp ()
  "저장하기 전에 chcp 65001 줄이 있으면 UTF-8로 저장하도록 한다.
파일을 연 뒤에 chcp 65001을 넣은 경우를 위해 저장할 때마다 확인함."
  (when (and (init-shell--bat-utf-8-p)
             (not (eq (coding-system-base buffer-file-coding-system) 'utf-8)))
    (init-shell--bat-set-text-coding 'utf-8)))

(defun init-shell-bat-use-cp949 ()
  "새 배치 파일이나 ASCII로만 된 배치 파일을 cp949로 저장하도록 한다.
chcp 65001 줄이 있는 파일은 cmd가 UTF-8로 읽으므로 UTF-8로 저장하도록 한다."
  (when buffer-file-name
    (cond ((init-shell--bat-utf-8-p)
           (init-shell--bat-set-text-coding 'utf-8))
          ((not (init-shell--bat-search "[^[:ascii:]]"))
           (init-shell--bat-set-text-coding 'cp949)))
    (add-hook 'before-save-hook #'init-shell--bat-use-utf-8-if-chcp nil t)))

(use-package bat-mode
  :ensure nil
  :no-require t
  :defer t
  :defines bat-mode-map
  :hook (bat-mode . init-shell-bat-use-cp949)
  :bind (:map bat-mode-map
              ("C-c C-l" . init-shell-blinter)
              ;; 기본 `bat-run'·`bat-run-args'는 경로를 인용하지 않아 공백이 든 경로에서
              ;; 실패하므로 대체함.
              ("C-c C-c" . init-shell-bat-run)
              ("C-c C-v" . init-shell-bat-run)
              ("C-c C-a" . init-shell-bat-run-args)))

;;; 셸

(defcustom init-shell-pwsh-arguments '("-NoLogo" "-NoProfile")
  "`init-shell-pwsh'가 pwsh에 넘기는 인자.
프로필을 읽으려면 \"-NoProfile\"을 빼면 됨(프롬프트 꾸미기 도구는 깨진 문자를 낼 수 있음)."
  :type '(repeat string)
  :group 'shell)

(defconst init-shell--pwsh-utf-8-command
  "[Console]::InputEncoding=[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)"
  "pwsh의 표준 입출력을 UTF-8로 바꾸는 명령.
바꾸지 않으면 pwsh가 입력을 cp949로 읽어 한글 명령이 깨짐.")

(defun init-shell--start-shell (buffer-name program arguments &optional echoes)
  "PROGRAM을 ARGUMENTS로 실행하는 셸 버퍼 BUFFER-NAME으로 이동하고 버퍼를 반환한다.
이미 실행 중이면 그 버퍼로 이동만 한다. 입출력은 UTF-8로 주고받음.
ECHOES가 non-nil이면 셸이 되풀이해 출력하는 입력 줄을 지움(`comint-process-echoes')."
  (require 'shell)
  (let ((buffer (get-buffer-create buffer-name)))
    (pop-to-buffer-same-window buffer)
    (unless (comint-check-proc buffer)
      (apply #'make-comint-in-buffer
             (string-trim buffer-name "\\*" "\\*") buffer program nil arguments)
      (set-process-coding-system (get-buffer-process buffer) 'utf-8-dos 'utf-8-unix)
      (shell-mode)
      (setq-local comint-process-echoes echoes)
      ;; Git Bash 프롬프트가 보내는 창 제목 이스케이프(ESC ] 0 ; ...)가 버퍼에 그대로
      ;; 찍히지 않도록 OSC 시퀀스를 해석해 지움.
      (add-hook 'comint-output-filter-functions #'comint-osc-process-output nil t))
    buffer))

(defun init-shell-pwsh ()
  "PowerShell(pwsh)을 *pwsh* 버퍼에서 실행하고 버퍼를 반환한다."
  (interactive)
  (init-shell--start-shell
   "*pwsh*"
   (or (executable-find "pwsh")
       (user-error "pwsh가 없습니다. `scoop install pwsh'로 설치하세요"))
   (append init-shell-pwsh-arguments
           (list "-NoExit" "-Command" init-shell--pwsh-utf-8-command))
   ;; pwsh는 입력이 파이프이면 받은 명령 줄을 되풀이해 출력하므로 지움.
   t))

(defun init-shell-git-bash-program ()
  "Git for Windows의 bash.exe 경로. 찾지 못하면 nil을 반환한다.
PATH의 bash는 WSL의 System32/bash.exe일 수 있으므로 git의 설치 위치에서 찾음."
  (if (not (eq system-type 'windows-nt))
      (executable-find "bash")
    (let ((git-exec-directory
           (and (executable-find "git")
                (car (ignore-errors (process-lines "git" "--exec-path"))))))
      ;; --exec-path는 <Git 루트>/mingw64(또는 ucrt64)/libexec/git-core임.
      (when git-exec-directory
        (let ((git-root (expand-file-name "../../.." git-exec-directory)))
          (seq-find #'file-executable-p
                    (list (expand-file-name "bin/bash.exe" git-root)
                          (expand-file-name "usr/bin/bash.exe" git-root))))))))

(defun init-shell-git-bash ()
  "Git Bash를 *git-bash* 버퍼에서 실행하고 버퍼를 반환한다."
  (interactive)
  (init-shell--start-shell
   "*git-bash*"
   (or (init-shell-git-bash-program)
       (user-error "Git Bash를 찾지 못했습니다. `scoop install git'으로 설치하세요"))
   '("--login" "-i")))

(provide 'init-shell)
