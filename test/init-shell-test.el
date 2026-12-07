;;; init-shell-test.el --- init-shell 테스트 -*- lexical-binding: t; coding: utf-8; -*-

;; 셸 스크립트(Bash/PowerShell/Batch) 설정이 실제 파일·실제 프로세스·실제 언어 서버로
;; 동작하는지 확인함. 인코딩이 걸린 테스트는 실제 시작과 같게 `init-coding-setup'을
;; 적용해야 하므로, 전역 상태를 오염시키지 않도록 별도 Emacs 프로세스에서 실행함.
;; 외부 도구(blinter, bash-language-server, shellcheck, pwsh, Git Bash)나 bash 문법,
;; PowerShell 언어 서버가 없으면 해당 테스트는 건너뜀.

(require 'ert)
(load (expand-file-name "test-helper.el"
                        (file-name-directory (or load-file-name buffer-file-name)))
      nil t)

(defconst init-shell-test--setup-form
  `(progn
     (setq load-prefer-newer t)
     (test-helper-initialize-packages)
     ;; 이 저장소에 설치한 tree-sitter 문법을 찾도록 함(-Q에서는 user-emacs-directory가 다름).
     (add-to-list 'treesit-extra-load-path
                  (expand-file-name "tree-sitter" test-helper-project-root))
     ;; 테스트 중에는 네트워크로 패키지를 설치하지 않음. 없는 패키지는 각 테스트가 건너뜀.
     ;; 특수 변수로 바인딩되도록 use-package를 먼저 로드함.
     (require 'use-package)
     (let ((use-package-ensure-function #'ignore))
       (require 'init-shell)))
  "현재 프로세스나 자식 Emacs에서 init-shell을 로드하는 폼.")

(defun init-shell-test--require-module ()
  "현재 프로세스에 init-shell을 로드한다."
  (eval init-shell-test--setup-form t))

(defun init-shell-test--eval-in-child (form &optional before-setup-form)
  "실제 시작과 같은 인코딩 정책과 init-shell을 적용한 새 Emacs에서 FORM의 값을 반환한다.
BEFORE-SETUP-FORM이 있으면 init-shell을 로드하기 전에 평가한다."
  (with-temp-buffer
    (let* (;; 명령줄 인자는 cp949로 변환되므로 한글을 \\uXXXX로 이스케이프해 ASCII로 넘김.
           (print-escape-multibyte t)
           (exit-code
            (call-process (expand-file-name invocation-name invocation-directory)
                          nil '(t nil) nil
                          "-Q" "--batch"
                          "-l" (expand-file-name "test/test-helper.el" test-helper-project-root)
                          "-l" "init-coding"
                          "--eval" "(init-coding-setup)"
                          "--eval" (format "%S" (or before-setup-form t))
                          "--eval" (format "%S" init-shell-test--setup-form)
                          "--eval" (format "(let ((print-escape-multibyte t)) (prin1 %S))"
                                           form))))
      (unless (eq exit-code 0)
        (error "Child Emacs failed (%s): %s" exit-code (buffer-string)))
      (car (read-from-string (buffer-string))))))

(defmacro init-shell-test--with-korean-directory (directory-variable &rest body)
  "공백과 한글이 든 임시 디렉터리를 DIRECTORY-VARIABLE에 바인딩하고 BODY를 실행한다."
  (declare (indent 1))
  `(let* ((init-shell-test--parent (make-temp-file "init-shell-test-" t))
          (,directory-variable (file-name-as-directory
                                (expand-file-name "공백 있는 경로 (테스트)"
                                                  init-shell-test--parent))))
     (make-directory ,directory-variable t)
     (unwind-protect
         (progn ,@body)
       (delete-directory init-shell-test--parent t))))

(defun init-shell-test--file-bytes (file)
  "FILE의 원본 바이트 문자열."
  (with-temp-buffer
    (set-buffer-multibyte nil)
    (insert-file-contents-literally file)
    (buffer-string)))

(defun init-shell-test--bash-grammar-available-p ()
  (init-shell-test--require-module)
  (and (fboundp 'treesit-language-available-p)
       (treesit-language-available-p 'bash)))

(defun init-shell-test--wait-for (predicate seconds)
  "PREDICATE가 non-nil을 반환하거나 SECONDS초가 지날 때까지 프로세스 출력을 기다린다."
  (let ((deadline (+ (float-time) seconds))
        (result nil))
    (while (and (not (setq result (funcall predicate)))
                (< (float-time) deadline))
      (accept-process-output nil 0.2))
    result))

;;; 모드 선택

(ert-deftest init-shell-test-auto-modes ()
  ;; 모듈이 정하는 것은 .sh의 bash-ts-mode뿐임. .ps1/.psm1/.psd1은 powershell 패키지의
  ;; autoload가, .bat/.cmd는 Emacs 내장 bat-mode가 연결하므로 그 경우는 확인용으로만 둠.
  (skip-unless (test-helper-package-available-p 'powershell))
  (init-shell-test--require-module)
  (let ((temporary-directory (make-temp-file "init-shell-test-" t))
        (expected-sh-mode (if (init-shell-test--bash-grammar-available-p)
                              'bash-ts-mode
                            'sh-mode)))
    (unwind-protect
        (dolist (case `(("script.sh" "#!/bin/bash\necho hi\n" ,expected-sh-mode)
                        ("script.ps1" "Write-Output 1\n" powershell-mode)
                        ("module.psm1" "function F {}\n" powershell-mode)
                        ("data.psd1" "@{}\n" powershell-mode)
                        ("run.bat" "@echo off\n" bat-mode)
                        ("run.cmd" "@echo off\n" bat-mode)))
          (let ((file (expand-file-name (nth 0 case) temporary-directory)))
            (write-region (nth 1 case) nil file nil 'silent)
            (let ((buffer (find-file-noselect file)))
              (unwind-protect
                  (should (equal (list (nth 0 case)
                                       (buffer-local-value 'major-mode buffer))
                                 (list (nth 0 case) (nth 2 case))))
                (kill-buffer buffer)))))
      (delete-directory temporary-directory t))))

(ert-deftest init-shell-test-sh-without-grammar-uses-sh-mode ()
  ;; bash 문법이 없을 때 bash-ts-mode로 바꾸면 문법 설치 확인 질문이나 경고가 생기므로,
  ;; 질문 없이 sh-mode로 열려야 함. 자식 Emacs는 저장소의 tree-sitter/를 보지 않게 함.
  ;; 기능의 증명이 아니라, bash-ts-mode를 무조건 켜는 과잉 구현(treesit-enabled-modes 등)을
  ;; 막는 가드 테스트임(모듈이 없어도 sh-mode로 열려 통과함).
  (let ((temporary-directory (make-temp-file "init-shell-test-" t)))
    (unwind-protect
        (let ((file (expand-file-name "script.sh" temporary-directory)))
          (write-region "#!/bin/bash\necho hi\n" nil file nil 'silent)
          (should (equal (init-shell-test--eval-in-child
                          `(progn
                             (setq treesit-extra-load-path nil)
                             (list (treesit-language-available-p 'bash)
                                   (with-current-buffer (find-file-noselect ,file)
                                     major-mode)
                                   (and (get-buffer "*Warnings*") t))))
                         '(nil sh-mode nil))))
      (delete-directory temporary-directory t))))

;;; 패키지 설치

(ert-deftest init-shell-test-compiled-module-ensures-powershell-at-load ()
  ;; Emacs 31은 init.el이 MELPA를 등록하기 전에 user-lisp/를 byte-compile하므로, powershell
  ;; 설치 확인은 컴파일 시점이 아니라 .elc를 로드할 때 일어나야 함. 네트워크에 접속하지 않도록
  ;; 설치 함수 대신 호출을 기록하는 함수를 씀.
  (let ((output-directory (make-temp-file "init-shell-test-elc-" t)))
    (unwind-protect
        (with-temp-buffer
          (let ((exit-code
                 (call-process
                  (expand-file-name invocation-name invocation-directory)
                  nil '(t nil) nil
                  "-Q" "--batch"
                  "-L" (expand-file-name "user-lisp" test-helper-project-root)
                  "--eval"
                  (format "%S"
                          `(progn
                             (require 'use-package)
                             (defvar init-shell-test--ensured nil)
                             (setq use-package-ensure-function
                                   (lambda (name &rest _)
                                     (push name init-shell-test--ensured)))
                             (let ((byte-compile-dest-file-function
                                    (lambda (_source)
                                      (expand-file-name "init-shell.elc" ,output-directory))))
                               (byte-compile-file
                                (expand-file-name "user-lisp/init-shell.el"
                                                  ,test-helper-project-root)))
                             (setq init-shell-test--ensured nil)
                             (load (expand-file-name "init-shell.elc" ,output-directory)
                                   nil t)
                             (prin1 (and (memq 'powershell init-shell-test--ensured) t)))))))
            (should (eq exit-code 0))
            (should (eq (car (read-from-string (buffer-string))) t))))
      (delete-directory output-directory t))))

(ert-deftest init-shell-test-compile-does-not-load-modes ()
  ;; Emacs 31은 시작할 때 user-lisp/를 byte-compile하므로, 컴파일만으로 sh-script·bat-mode·
  ;; treesit이 실행 중인 세션에 로드되면 그 시작이 느려짐.
  (let ((output-directory (make-temp-file "init-shell-test-elc-" t)))
    (unwind-protect
        (with-temp-buffer
          (let ((exit-code
                 (call-process
                  (expand-file-name invocation-name invocation-directory)
                  nil '(t nil) nil
                  "-Q" "--batch"
                  "-L" (expand-file-name "user-lisp" test-helper-project-root)
                  "--eval"
                  (format "%S"
                          `(progn
                             (require 'use-package)
                             (setq use-package-ensure-function #'ignore)
                             (let ((features-before
                                    (seq-filter #'featurep '(sh-script bat-mode treesit)))
                                   (byte-compile-dest-file-function
                                    (lambda (_source)
                                      (expand-file-name "init-shell.elc" ,output-directory))))
                               (byte-compile-file
                                (expand-file-name "user-lisp/init-shell.el"
                                                  ,test-helper-project-root))
                               (prin1 (seq-filter
                                       (lambda (feature)
                                         (and (featurep feature)
                                              (not (memq feature features-before))))
                                       '(sh-script bat-mode treesit)))))))))
            (should (eq exit-code 0))
            (should (equal (car (read-from-string (buffer-string))) nil))))
      (delete-directory output-directory t))))

;;; 배치 파일 인코딩

(ert-deftest init-shell-test-bat-saved-as-cp949 ()
  ;; cmd.exe는 배치 파일을 콘솔 코드 페이지(cp949)로 읽으므로, 한글이 든 새 배치 파일이
  ;; 기본 정책(UTF-8)으로 저장되면 실행 결과가 깨짐.
  (init-shell-test--with-korean-directory directory
    (let ((file (expand-file-name "새 배치 파일.bat" directory)))
      (should (init-shell-test--eval-in-child
               `(with-current-buffer (find-file-noselect ,file)
                  (insert "@echo off\necho 한글 출력\n")
                  (save-buffer)
                  t)))
      (should (equal (init-shell-test--file-bytes file)
                     (encode-coding-string "@echo off\necho 한글 출력\n" 'cp949-dos))))))

(ert-deftest init-shell-test-existing-utf-8-bat-keeps-utf-8 ()
  ;; chcp 65001로 UTF-8을 쓰는 기존 배치 파일은 원래 인코딩을 유지해야 함.
  ;; 기능 자체의 증명이 아니라, cp949 전환을 모든 파일에 무조건 적용하는 과잉 구현을
  ;; 막는 가드 테스트임(모듈이 없어도 init-coding 기본값으로 통과함).
  (init-shell-test--with-korean-directory directory
    (let ((file (expand-file-name "utf8.cmd" directory))
          (original "@echo off\r\nchcp 65001 >nul\r\necho 한글\r\n"))
      (let ((coding-system-for-write 'utf-8-unix))
        (write-region original nil file nil 'silent))
      (should (init-shell-test--eval-in-child
               `(with-current-buffer (find-file-noselect ,file)
                  (goto-char (point-max))
                  (insert "echo 추가\n")
                  (save-buffer)
                  t)))
      (should (equal (init-shell-test--file-bytes file)
                     (encode-coding-string (concat original "echo 추가\r\n")
                                           'utf-8-unix))))))

(ert-deftest init-shell-test-chcp-65001-bat-saved-as-utf-8 ()
  ;; chcp 65001이 있는 배치 파일은 cmd가 UTF-8로 읽으므로, ASCII로만 된 기존 파일이나
  ;; 새 파일에 한글을 넣어도 cp949가 아니라 UTF-8로 저장해야 함.
  (init-shell-test--with-korean-directory directory
    (let ((existing (expand-file-name "ascii 65001.cmd" directory))
          (new-file (expand-file-name "새 65001.bat" directory)))
      (let ((coding-system-for-write 'utf-8-unix))
        (write-region "@echo off\r\nCHCP 65001 >nul\r\n" nil existing nil 'silent))
      (should (init-shell-test--eval-in-child
               `(progn
                  (with-current-buffer (find-file-noselect ,existing)
                    (goto-char (point-max))
                    (insert "echo 한글\n")
                    (save-buffer))
                  (with-current-buffer (find-file-noselect ,new-file)
                    (insert "@echo off\nchcp 65001>nul\necho 한글\n")
                    (save-buffer))
                  t)))
      (should (equal (init-shell-test--file-bytes existing)
                     (encode-coding-string "@echo off\r\nCHCP 65001 >nul\r\necho 한글\r\n"
                                           'utf-8-unix)))
      (should (equal (init-shell-test--file-bytes new-file)
                     (encode-coding-string "@echo off\nchcp 65001>nul\necho 한글\n"
                                           'utf-8-dos))))))

;;; 명령 인용

(ert-deftest init-shell-test-blinter-command-quotes-path ()
  (skip-unless (eq system-type 'windows-nt))
  (init-shell-test--require-module)
  (should (equal (init-shell-blinter-command "D:/공백 있는 경로/한글 배치.bat")
                 "blinter \"D:\\공백 있는 경로\\한글 배치.bat\"")))

(ert-deftest init-shell-test-bat-run-command-quotes-path ()
  (skip-unless (eq system-type 'windows-nt))
  (init-shell-test--require-module)
  (should (equal (init-shell-bat-run-command "D:/공백 있는 경로/한글 배치.bat")
                 "cmd.exe /d /s /c \"\"D:\\공백 있는 경로\\한글 배치.bat\"\""))
  ;; 인자는 경로 인용 뒤에 그대로 붙임(인자 안의 인용은 사용자가 정함). cmd /s /c는
  ;; 바깥 따옴표 한 쌍만 지우므로 경로와 인자의 따옴표가 그대로 남음.
  (should (equal (init-shell-bat-run-command "D:/공백 있는 경로/한글 배치.bat"
                                             "one \"two three\"")
                 "cmd.exe /d /s /c \"\"D:\\공백 있는 경로\\한글 배치.bat\" one \"two three\"\"")))

;;; 실행과 린트 (실제 프로세스)

(defconst init-shell-test--wait-compilation-form
  '(lambda (buffer)
     (let ((process (get-buffer-process buffer)))
       (while (and process (process-live-p process))
         (accept-process-output process 0.1))
       (accept-process-output nil 0.2)))
  "자식 Emacs에서 compilation 버퍼의 프로세스가 끝날 때까지 기다리는 함수.")

(ert-deftest init-shell-test-bat-run-executes ()
  ;; 한글·공백 경로의 배치 파일이 실제로 실행되고, cp949 출력이 깨지지 않아야 함.
  (skip-unless (eq system-type 'windows-nt))
  (init-shell-test--with-korean-directory directory
    (let ((file (expand-file-name "실행 테스트.bat" directory)))
      (let ((coding-system-for-write 'cp949-dos))
        (write-region "@echo off\necho run-ok 한글 출력\n" nil file nil 'silent))
      (should (init-shell-test--eval-in-child
               `(with-current-buffer (find-file-noselect ,file)
                  (let ((output-buffer (init-shell-bat-run)))
                    (funcall ,init-shell-test--wait-compilation-form output-buffer)
                    (with-current-buffer output-buffer
                      (and (string-match-p "^run-ok 한글 출력" (buffer-string)) t)))))))))

(ert-deftest init-shell-test-bat-run-args-executes ()
  ;; C-c C-a도 공백·한글 경로를 인용해 실행하고, 인자를 배치 파일에 넘겨야 함.
  (skip-unless (eq system-type 'windows-nt))
  (init-shell-test--with-korean-directory directory
    (let ((file (expand-file-name "인자 테스트.bat" directory)))
      (let ((coding-system-for-write 'cp949-dos))
        (write-region "@echo off\necho arg1=%~1 arg2=%~2\n" nil file nil 'silent))
      (should (init-shell-test--eval-in-child
               `(with-current-buffer (find-file-noselect ,file)
                  (let ((output-buffer (init-shell-bat-run-args "first \"second arg\"")))
                    (funcall ,init-shell-test--wait-compilation-form output-buffer)
                    (with-current-buffer output-buffer
                      (and (string-match-p "^arg1=first arg2=second arg$" (buffer-string))
                           t)))))))))

(ert-deftest init-shell-test-blinter-runs ()
  (skip-unless (executable-find "blinter"))
  (init-shell-test--with-korean-directory directory
    (let ((file (expand-file-name "린트 대상.bat" directory)))
      (let ((coding-system-for-write 'cp949-dos))
        (write-region "@echo off\nset foo=bar\ngoto nowhere\nrem 한글\n" nil file nil 'silent))
      (should (equal
               (init-shell-test--eval-in-child
                `(with-current-buffer (find-file-noselect ,file)
                   (let ((output-buffer (init-shell-blinter)))
                     (funcall ,init-shell-test--wait-compilation-form output-buffer)
                     (with-current-buffer output-buffer
                       (list
                        ;; Blinter가 줄 번호와 규칙 번호를 출력함(E002: 없는 GOTO 레이블).
                        (and (string-match-p "^Line 3: .*(E002)" (buffer-string)) t)
                        ;; compilation 버퍼에서 해당 오류로 이동하면 원본 파일의 그 줄로 감.
                        (progn
                          (goto-char (point-min))
                          (re-search-forward "^Line 3: ")
                          (compile-goto-error)
                          (list (file-equal-p buffer-file-name ,file)
                                (line-number-at-pos))))))))
               '(t (t 3)))))))

;;; 언어 서버

(defun init-shell-test--call-with-bash-server (content test-function)
  "CONTENT로 된 .sh 파일을 열어 Eglot 연결을 확인한 뒤 그 버퍼에서 TEST-FUNCTION을 호출한다."
  (require 'eglot)
  (let ((temporary-directory (make-temp-file "init-shell-test-" t)))
    (unwind-protect
        (let ((file (expand-file-name "script.sh" temporary-directory)))
          (write-region content nil file nil 'silent)
          (let ((buffer (find-file-noselect file)))
            (unwind-protect
                (with-current-buffer buffer
                  (should (eq major-mode 'bash-ts-mode))
                  ;; eglot-ensure는 명령 루프가 끝날 때 연결하므로 batch에서는 직접 실행함.
                  (run-hooks 'post-command-hook)
                  (should (init-shell-test--wait-for #'eglot-current-server 30))
                  (funcall test-function))
              (let ((server (with-current-buffer buffer (eglot-current-server))))
                (when server
                  (ignore-errors (eglot-shutdown server))))
              (with-current-buffer buffer
                (set-buffer-modified-p nil))
              (kill-buffer buffer))))
      (delete-directory temporary-directory t))))

(ert-deftest init-shell-test-bash-diagnostics ()
  (skip-unless (and (executable-find "bash-language-server")
                    (executable-find "shellcheck")
                    (init-shell-test--bash-grammar-available-p)))
  (init-shell-test--call-with-bash-server
   "#!/bin/bash\necho $foo\n"
   (lambda ()
     (flymake-start)
     (should (init-shell-test--wait-for
              (lambda ()
                (seq-some (lambda (diagnostic)
                            (string-match-p
                             "SC2086"
                             (format "%s %S"
                                     (flymake-diagnostic-text diagnostic)
                                     (flymake-diagnostic-data diagnostic))))
                          (flymake-diagnostics)))
              30)))))

(ert-deftest init-shell-test-bash-format-with-shfmt ()
  ;; bash-language-server는 PATH의 shfmt로 포맷하므로, 결과가 shfmt 직접 실행과 같아야 함.
  (skip-unless (and (executable-find "bash-language-server")
                    (executable-find "shfmt")
                    (init-shell-test--bash-grammar-available-p)))
  (let* ((messy "#!/bin/bash\nif true;then\necho   hi\nfi\n")
         (expected (with-temp-buffer
                     (insert messy)
                     (should (eq 0 (call-process-region (point-min) (point-max)
                                                        "shfmt" t t nil)))
                     (buffer-string))))
    (init-shell-test--call-with-bash-server
     messy
     (lambda ()
       (eglot-format-buffer)
       (should (equal (buffer-string) expected))))))

(defun init-shell-test--powershell-langserver-directory ()
  "저장소에 `powershell-install-langserver'로 설치한 PowerShell 언어 서버 디렉터리."
  (expand-file-name ".cache/powershell/" test-helper-project-root))

(ert-deftest init-shell-test-powershell-diagnostics ()
  (skip-unless (and (executable-find "pwsh")
                    (test-helper-package-available-p 'powershell)
                    (file-exists-p
                     (expand-file-name "PowerShellEditorServices/Start-EditorServices.ps1"
                                       (init-shell-test--powershell-langserver-directory)))))
  (init-shell-test--require-module)
  (require 'eglot)
  (require 'powershell)
  (let ((powershell-default-langserver-path (init-shell-test--powershell-langserver-directory))
        (temporary-directory (make-temp-file "init-shell-test-" t)))
    (unwind-protect
        (let ((file (expand-file-name "script.ps1" temporary-directory)))
          ;; PSAvoidUsingCmdletAliases: gci는 Get-ChildItem의 별칭임.
          (write-region "gci\n" nil file nil 'silent)
          (let ((buffer (find-file-noselect file)))
            (unwind-protect
                (with-current-buffer buffer
                  (should (eq major-mode 'powershell-mode))
                  (run-hooks 'post-command-hook)
                  (should (init-shell-test--wait-for #'eglot-current-server 60))
                  (flymake-start)
                  ;; 서버 오류 같은 다른 진단이 아니라 PSScriptAnalyzer의 별칭 규칙이어야 함.
                  (should (init-shell-test--wait-for
                           (lambda ()
                             (seq-some (lambda (diagnostic)
                                         (string-match-p
                                          "PSAvoidUsingCmdletAliases\\|'gci'"
                                          (format "%s %S"
                                                  (flymake-diagnostic-text diagnostic)
                                                  (flymake-diagnostic-data diagnostic))))
                                       (flymake-diagnostics)))
                           60)))
              (let ((server (with-current-buffer buffer (eglot-current-server))))
                (when server
                  ;; PowerShell 언어 서버는 exit 알림 뒤 jsonrpc가 기다리는 0.3초 안에
                  ;; 끝나지 않아 "Sentinel ... still hasn't run" 경고가 남음. 대기 시간은
                  ;; jsonrpc-shutdown에 고정되어 있어 조정할 수 없고, 프로세스는 정리됨.
                  (ignore-errors (eglot-shutdown server))))
              (kill-buffer buffer))))
      (delete-directory temporary-directory t))))

(ert-deftest init-shell-test-powershell-langserver-unzip-without-unzip-program ()
  ;; powershell-install-langserver는 unzip 명령으로 압축을 푸는데, Windows의 PATH에는
  ;; unzip이 없음(Git Bash 안에서만 보임). 이때 Windows 내장 tar.exe로 풀어야 함.
  (skip-unless (and (eq system-type 'windows-nt)
                    (test-helper-package-available-p 'powershell)))
  (let ((windows-tar (expand-file-name "System32/tar.exe" (getenv "SystemRoot"))))
    (skip-unless (file-executable-p windows-tar))
    (init-shell-test--require-module)
    (require 'powershell)
    (init-shell-test--with-korean-directory directory
      (let ((source-directory (expand-file-name "source" directory))
            (zip-file (expand-file-name "langserver.zip" directory))
            (destination (expand-file-name "풀 위치" directory)))
        (make-directory (expand-file-name "PowerShellEditorServices" source-directory) t)
        (write-region "# start\n" nil
                      (expand-file-name "PowerShellEditorServices/Start-EditorServices.ps1"
                                        source-directory)
                      nil 'silent)
        (let ((coding-system-for-write locale-coding-system))
          (should (eq 0 (call-process windows-tar nil nil nil
                                      "-a" "-c" "-f" zip-file
                                      "-C" source-directory "PowerShellEditorServices"))))
        (let ((exec-path (list exec-directory)))
          (should-not (executable-find "unzip"))
          (powershell--unzip-file zip-file destination))
        (should (file-exists-p
                 (expand-file-name "PowerShellEditorServices/Start-EditorServices.ps1"
                                   destination)))))))

(ert-deftest init-shell-test-powershell-install-registers-server-without-eglot ()
  ;; Eglot이 아직 로드되지 않은 상태에서 설치 명령을 실행해도 서버 등록 단계에서
  ;; eglot-server-programs가 없다는 오류가 나지 않아야 함. 다운로드는 네트워크를 쓰므로
  ;; 이미 설치된 언어 서버를 대상으로 다운로드 단계만 건너뜀.
  (skip-unless (and (test-helper-package-available-p 'powershell)
                    (file-exists-p
                     (expand-file-name "PowerShellEditorServices/Start-EditorServices.ps1"
                                       (init-shell-test--powershell-langserver-directory)))))
  (should (eq t
              (init-shell-test--eval-in-child
               `(progn
                  (require 'powershell)
                  (setq powershell-default-langserver-path
                        ,(init-shell-test--powershell-langserver-directory))
                  (cl-letf (((symbol-function 'powershell--download-langserver) #'ignore))
                    (powershell-install-langserver))
                  (and (featurep 'eglot)
                       (assq 'powershell-mode eglot-server-programs)
                       t))))))

;;; 키

(ert-deftest init-shell-test-bat-keys ()
  (init-shell-test--require-module)
  (with-temp-buffer
    (bat-mode)
    (should (eq (key-binding (kbd "C-c C-l")) 'init-shell-blinter))
    (should (eq (key-binding (kbd "C-c C-c")) 'init-shell-bat-run))
    (should (eq (key-binding (kbd "C-c C-v")) 'init-shell-bat-run))
    (should (eq (key-binding (kbd "C-c C-a")) 'init-shell-bat-run-args))))

;;; 셸

(defun init-shell-test--shell-round-trip (buffer command expected-regexp)
  "셸 BUFFER에 프롬프트가 나오면 COMMAND를 입력하고 EXPECTED-REGEXP가 출력될 때까지 기다린다.
사용자처럼 버퍼에 입력한 뒤 `comint-send-input'으로 보냄. 출력되면 버퍼 내용을,
20초 안에 출력되지 않으면 nil을 반환하고 셸을 종료한다."
  (let ((process (get-buffer-process buffer)))
    (unwind-protect
        (progn
          (should (process-live-p process))
          (should (init-shell-test--wait-for
                   (lambda ()
                     (with-current-buffer buffer
                       (save-excursion
                         (goto-char (point-max))
                         (looking-back "[#$%>] *" (pos-bol)))))
                   20))
          (with-current-buffer buffer
            (goto-char (point-max))
            (insert command)
            (comint-send-input))
          (and (init-shell-test--wait-for
                (lambda ()
                  (with-current-buffer buffer
                    (save-excursion
                      (goto-char (point-min))
                      (re-search-forward expected-regexp nil t))))
                20)
               (with-current-buffer buffer
                 (buffer-substring-no-properties (point-min) (point-max)))))
      (when (process-live-p process)
        (delete-process process))
      (kill-buffer buffer))))

(ert-deftest init-shell-test-pwsh-shell ()
  ;; 입력과 출력 모두 한글이 깨지지 않아야 함. pwsh는 파이프로 받은 입력 줄을 되풀이해
  ;; 출력하므로, 입력한 명령이 버퍼에 두 번 보이지 않고 한 번만 남아야 함.
  (skip-unless (executable-find "pwsh"))
  (init-shell-test--require-module)
  (let* ((command "Write-Output ('pwsh-' + [char]0xD55C + [char]0xAE00); Write-Output 입력-확인")
         (output (init-shell-test--shell-round-trip
                  (init-shell-pwsh)
                  command
                  "^pwsh-한글\r?\n\\(?:.*\n\\)*입력-확인")))
    (should output)
    (should (equal (with-temp-buffer
                     (insert output)
                     (how-many (regexp-quote command) (point-min) (point-max)))
                   1))))

(ert-deftest init-shell-test-git-bash-program ()
  ;; WSL의 C:/Windows/System32/bash.exe가 아니라 Git for Windows의 bash여야 함.
  (skip-unless (and (eq system-type 'windows-nt) (executable-find "git")))
  (init-shell-test--require-module)
  (let ((program (init-shell-git-bash-program)))
    (should (file-executable-p program))
    (should-not (string-match-p "system32" (downcase program)))))

(ert-deftest init-shell-test-git-bash-shell ()
  ;; 출력은 프롬프트 "$ " 바로 뒤에 붙어 나옴. Git Bash 프롬프트가 보내는 창 제목
  ;; 이스케이프(ESC ] 0 ; ... BEL)는 처리되어 버퍼에 남지 않아야 함.
  (skip-unless (and (eq system-type 'windows-nt) (executable-find "git")))
  (init-shell-test--require-module)
  (let ((output (init-shell-test--shell-round-trip
                 (init-shell-git-bash)
                 "echo \"bash-$((40 + 2))\" && echo 한글-확인"
                 "bash-42\r?\n\\(?:.*\n\\)*한글-확인")))
    (should output)
    (should-not (string-match-p "\e\\]" output))))

(provide 'init-shell-test)
