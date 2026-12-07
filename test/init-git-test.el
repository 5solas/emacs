;;; init-git-test.el --- init-git 모듈 테스트 -*- lexical-binding: t; coding: utf-8; -*-

;; scoop shim 해석은 임시 폴더의 실제 shim 파일로, Magit 연동은 저장소 elpa/의 실제
;; magit과 임시 git 저장소로 확인함. magit이 설치되어 있지 않으면 해당 테스트는 건너뜀.

(require 'ert)
(require 'use-package-ensure)
(load (expand-file-name "test-helper.el"
                        (file-name-directory (or load-file-name buffer-file-name)))
      nil t)

(defconst init-git-test--module-source
  (expand-file-name "user-lisp/init-git.el" test-helper-project-root)
  "init-git 모듈 소스 파일 경로.")

(defconst init-git-test--load-module-form
  `(let ((use-package-ensure-function #'ignore))
     (load ,init-git-test--module-source nil t t))
  "네트워크 설치 없이 init-git 소스를 로드하는 식.
.elc에는 컴파일할 때 펼친 설치 호출(use-package-ensure-elpa)이 그대로 들어 있어
`use-package-ensure-function'을 바꿔도 소용없으므로, 항상 .el을 직접 읽어 펼치게 함.")

(defun init-git-test--require-module ()
  "저장소 elpa/로 패키지를 초기화한 뒤 init-git 소스를 로드한다."
  (test-helper-initialize-packages)
  (eval init-git-test--load-module-form t))

(defun init-git-test--write-shim (shim-directory target-path)
  "SHIM-DIRECTORY에 scoop 형식(CRLF)의 git.shim을 만들어 TARGET-PATH를 가리키게 한다."
  (let ((coding-system-for-write 'utf-8-dos))
    (write-region (format "path = \"%s\"\n"
                          (subst-char-in-string ?/ ?\\ target-path))
                  nil (expand-file-name "git.shim" shim-directory) nil 'silent)))

(defun init-git-test--scoop-shim-directory ()
  "이 PC의 scoop shims 폴더. git.shim이 없으면 nil.
탐색기·PowerShell에서 실행한 Emacs는 HOME이 없어 ~가 AppData/Roaming이 되므로 ~/scoop에
기대지 않고, exec-path에 있는 shims 폴더와 SCOOP, USERPROFILE 아래를 차례로 찾음."
  (seq-find (lambda (directory)
              (file-exists-p (expand-file-name "git.shim" directory)))
            (delq nil
                  (append exec-path
                          (list (and (getenv "SCOOP")
                                     (expand-file-name "shims" (getenv "SCOOP")))
                                (and (getenv "USERPROFILE")
                                     (expand-file-name "scoop/shims"
                                                       (getenv "USERPROFILE"))))))))

(defun init-git-test--make-file (file)
  "FILE을 빈 파일로 만든다. 상위 폴더도 만듦."
  (make-directory (file-name-directory file) t)
  (write-region "" nil file nil 'silent)
  file)

(ert-deftest init-git-test-resolves-scoop-shim ()
  (init-git-test--require-module)
  (let ((temporary-directory (make-temp-file "init-git-test-" t)))
    (unwind-protect
        (let ((shim-directory (expand-file-name "shims" temporary-directory))
              (real-executable (init-git-test--make-file
                                (expand-file-name "apps/git/current/git.exe"
                                                  temporary-directory))))
          (make-directory shim-directory t)
          (init-git-test--write-shim shim-directory real-executable)
          (let ((resolved-executable (init-git-real-executable shim-directory)))
            (should (stringp resolved-executable))
            (should (file-equal-p resolved-executable real-executable))))
      (delete-directory temporary-directory t))))

(ert-deftest init-git-test-skips-git-for-windows-launcher ()
  ;; scoop의 git.shim은 Git for Windows의 cmd/git.exe를 가리키는데, 이 파일도 실제 git을
  ;; 자식 프로세스로 띄우는 중계 프로그램임. 같은 설치의 <MSYSTEM>/bin/git.exe로 바꾸는지,
  ;; 그 파일이 없으면 shim 대상을 그대로 쓰는지 임시 폴더의 실제 파일 배치로 확인함.
  (init-git-test--require-module)
  (dolist (launcher '("cmd/git.exe" "bin/git.exe"))
    (dolist (msystem '("ucrt64" "mingw64" "clangarm64"))
      (let ((temporary-directory (make-temp-file "init-git-test-" t)))
        (unwind-protect
            (let* ((shim-directory (expand-file-name "shims" temporary-directory))
                   (root-directory (expand-file-name "apps/git/current/" temporary-directory))
                   (launcher-executable (init-git-test--make-file
                                         (expand-file-name launcher root-directory)))
                   (real-executable (expand-file-name (concat msystem "/bin/git.exe")
                                                      root-directory)))
              (make-directory shim-directory t)
              (init-git-test--write-shim shim-directory launcher-executable)
              (should (file-equal-p (init-git-real-executable shim-directory)
                                    launcher-executable))
              (init-git-test--make-file real-executable)
              (should (file-equal-p (init-git-real-executable shim-directory)
                                    real-executable)))
          (delete-directory temporary-directory t))))))

(ert-deftest init-git-test-falls-back-to-executable-find ()
  (init-git-test--require-module)
  (let ((temporary-directory (make-temp-file "init-git-test-" t)))
    (unwind-protect
        (progn
          ;; shim이 없는 폴더
          (should (equal (init-git-real-executable temporary-directory)
                         (executable-find "git")))
          ;; shim이 가리키는 파일이 없는 경우(삭제된 앱 버전 등)
          (init-git-test--write-shim temporary-directory
                                     (expand-file-name "missing/git.exe" temporary-directory))
          (should (equal (init-git-real-executable temporary-directory)
                         (executable-find "git"))))
      (delete-directory temporary-directory t))))

(defun init-git-test--eval-in-child-emacs (form)
  "새 Emacs에서 FORM을 평가한 값을 반환한다.
패키지가 필요하면 FORM이 직접 `test-helper-initialize-packages'를 호출함."
  (with-temp-buffer
    (let ((exit-code
           (call-process
            (expand-file-name invocation-name invocation-directory)
            ;; stdout만 결과로 읽고 stderr의 메시지는 버림.
            nil '(t nil) nil
            "-Q" "--batch"
            "-l" (expand-file-name "test/test-helper.el" test-helper-project-root)
            "--eval"
            (format "%S"
                    `(progn
                       (setq load-prefer-newer t)
                       (require 'use-package-ensure)
                       (prin1 ,form))))))
      (unless (eq exit-code 0)
        (error "Child Emacs failed (%s): %s" exit-code (buffer-string)))
      (car (read-from-string (buffer-string))))))

(ert-deftest init-git-test-key ()
  ;; magit은 C-x g가 비어 있을 때만 스스로 바인딩하므로, 다른 명령이 먼저 차지한
  ;; 상태에서도 이 설정이 magit-status로 바인딩하는지 새 Emacs에서 확인함.
  (skip-unless (test-helper-package-available-p 'magit))
  (should (eq (init-git-test--eval-in-child-emacs
               `(progn
                  (test-helper-initialize-packages)
                  (keymap-global-set "C-x g" #'ignore)
                  ,init-git-test--load-module-form
                  (keymap-lookup global-map "C-x g")))
              'magit-status)))

(ert-deftest init-git-test-magit-reads-repo ()
  (skip-unless (test-helper-package-available-p 'magit))
  (skip-unless (executable-find "git"))
  (init-git-test--require-module)
  (require 'magit)
  ;; magit이 자체 기본값이 아니라 이 설정이 해석한 실행 파일로 git을 부르는지 확인함.
  (should (equal magit-git-executable (init-git-real-executable)))
  (let ((repository-directory (file-name-as-directory (make-temp-file "init-git-test-repo-" t))))
    (unwind-protect
        (let ((default-directory repository-directory))
          (should (eq 0 (call-process magit-git-executable nil nil nil "init" "--quiet")))
          (let ((toplevel-directory (magit-toplevel)))
            (should (stringp toplevel-directory))
            (should (file-equal-p toplevel-directory repository-directory))))
      (delete-directory repository-directory t))))

(ert-deftest init-git-test-ensure-runs-at-load-not-compile ()
  ;; Emacs 31은 init.el보다 먼저(패키지 활성화·MELPA 등록 전) user-lisp/를 byte-compile함.
  ;; 그때 magit 설치를 시도하면 실패해 *Warnings*가 생기고, .elc에 설치 코드가 빠져
  ;; 새 PC에서 magit이 영영 설치되지 않음. 빈 elpa와 빈 archive 목록(네트워크 없음)으로
  ;; 컴파일 시에는 설치를 시도하지 않고, 로드할 때 시도하는지 확인함.
  ;; 로드할 때의 설치 시도가 사용자 홈(~/.config/emacs/elpa/gnupg 등)에 파일을 만들지
  ;; 않는지도 보려고, 새 Emacs의 HOME을 임시 폴더로 바꿔 실행 후 비어 있는지 확인함.
  (let* ((temporary-directory (make-temp-file "init-git-test-compile-" t))
         (home-directory (expand-file-name "home" temporary-directory))
         (process-environment (cons (concat "HOME=" home-directory)
                                    process-environment)))
    (make-directory (expand-file-name ".config/emacs" home-directory) t)
    (unwind-protect
        (should
         (equal
          (init-git-test--eval-in-child-emacs
           `(progn
              ;; package-gnupghome-dir은 package.el을 로드할 때 기본 package-user-dir로
              ;; 이미 정해지므로 함께 바꿔야 서명 키 폴더가 사용자 홈에 생기지 않음.
              (setq package-user-dir ,(expand-file-name "elpa" temporary-directory)
                    package-gnupghome-dir ,(expand-file-name "elpa/gnupg" temporary-directory)
                    package-archives nil)
              (package-initialize)
              (let* (;; 시작 시 컴파일과 같은 조건(magit 미설치)에서도 경고가 없어야 함.
                     (byte-compile-error-on-warn t)
                     (byte-compile-dest-file-function
                      (lambda (_source-file)
                        ,(expand-file-name "init-git.elc" temporary-directory)))
                     (compiled (byte-compile-file
                                ,(expand-file-name "user-lisp/init-git.el"
                                                   test-helper-project-root)))
                     (warnings-after-compile (and (get-buffer "*Warnings*") t)))
                ;; 로드할 때 생긴 경고만 보도록 컴파일 단계의 경고는 지움.
                (when (get-buffer "*Warnings*")
                  (kill-buffer "*Warnings*"))
                (when (eq compiled t)
                  (load ,(expand-file-name "init-git.elc" temporary-directory) nil t))
                (list compiled
                      warnings-after-compile
                      (and (get-buffer "*Warnings*")
                           (with-current-buffer "*Warnings*"
                             (and (string-match-p "Failed to install magit"
                                                  (buffer-string))
                                  t)))))))
          '(t nil t)))
      (unwind-protect
          (progn
            (should (equal (directory-files home-directory nil
                                            directory-files-no-dot-files-regexp)
                           '(".config")))
            (should-not (directory-files (expand-file-name ".config/emacs" home-directory)
                                         nil directory-files-no-dot-files-regexp)))
        (delete-directory temporary-directory t)))))

(ert-deftest init-git-test-executable-is-real ()
  ;; 탐색기에서 실행한 Emacs처럼 scoop shims가 exec-path 앞에 있는 상태를 새 Emacs에서
  ;; 재현하고, magit이 로드될 때 정해지는 magit-git-executable을 확인함.
  (skip-unless (eq system-type 'windows-nt))
  (skip-unless (test-helper-package-available-p 'magit))
  (let ((shim-directory (init-git-test--scoop-shim-directory)))
    (skip-unless shim-directory)
    (init-git-test--require-module)
    (let ((expected-executable (init-git-real-executable shim-directory))
          (magit-executable
           (init-git-test--eval-in-child-emacs
            `(progn
               (test-helper-initialize-packages)
               (push ,shim-directory exec-path)
               ,init-git-test--load-module-form
               (require 'magit)
               magit-git-executable))))
      (should (stringp magit-executable))
      (should (file-executable-p magit-executable))
      (should-not (file-in-directory-p magit-executable shim-directory))
      ;; cmd/git.exe, bin/git.exe 같은 Git for Windows 중계 프로그램이 아니라
      ;; <MSYSTEM>/bin 또는 <MSYSTEM>/libexec/git-core의 실제 git.exe여야 함.
      (should (string-match-p
               "/\\(?:ucrt64\\|mingw64\\|clangarm64\\)/\\(?:bin\\|libexec/git-core\\)/git\\.exe\\'"
               (downcase magit-executable)))
      (should (file-equal-p magit-executable expected-executable)))))

(ert-deftest init-git-test-loading-module-does-not-install ()
  ;; 테스트가 모듈을 로드할 때 .elc가 더 새로워도 네트워크 설치(use-package-ensure-elpa)를
  ;; 부르지 않는지 확인함.
  (let* ((ensured-packages nil)
         (record-ensure (lambda (package &rest _)
                          (push package ensured-packages))))
    (advice-add 'use-package-ensure-elpa :before record-ensure)
    (unwind-protect
        (init-git-test--require-module)
      (advice-remove 'use-package-ensure-elpa record-ensure))
    (should-not ensured-packages)))

(provide 'init-git-test)
