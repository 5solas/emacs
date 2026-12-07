;;; init-completion-test.el --- init-completion 모듈 테스트 -*- lexical-binding: t; coding: utf-8; -*-

;; 설정값과 키는 이 프로세스에서 모듈을 로드해 확인함. 인코딩 정책(init-coding-setup)과
;; 패키지 설치 상태처럼 전역 상태를 바꾸는 확인은 별도 Emacs 프로세스에서 실행하고,
;; 결과는 부모 프로세스의 디코딩 영향을 받지 않도록 ASCII 값(t/nil)으로만 돌려받음.

(require 'ert)
(load (expand-file-name "test-helper.el"
                        (file-name-directory (or load-file-name buffer-file-name)))
      nil t)

(defconst init-completion-test--packages
  '(vertico orderless marginalia consult embark embark-consult corfu cape)
  "init-completion 모듈이 설치하는 패키지 목록.")

(defconst init-completion-test--test-helper-file
  (expand-file-name "test/test-helper.el" test-helper-project-root))

(defconst init-completion-test--module-file
  (expand-file-name "user-lisp/init-completion.el" test-helper-project-root))

(defun init-completion-test--packages-available-p ()
  "모듈이 쓰는 패키지가 저장소의 elpa/에 모두 설치되어 있으면 t를 반환한다."
  (let ((available t))
    (dolist (package init-completion-test--packages available)
      (unless (test-helper-package-available-p package)
        (setq available nil)))))

(defun init-completion-test--require-module ()
  "패키지가 없으면 테스트를 건너뛰고, 있으면 모듈을 로드한다."
  ;; Emacs 31의 skip-unless는 ert-deftest 안에서만 쓸 수 있으므로 ert-skip을 직접 호출함.
  (unless (init-completion-test--packages-available-p)
    (ert-skip "init-completion 패키지가 elpa/에 없음"))
  ;; 시작 시 만들어진 .elc가 수정된 .el보다 오래되었으면 .el을 로드함.
  (let ((load-prefer-newer t))
    (require 'init-completion)))

(defun init-completion-test--eval-in-child (setup-arguments form)
  "새 Emacs에서 SETUP-ARGUMENTS 명령줄 인자를 처리한 뒤 FORM을 평가한 값을 반환한다."
  (with-temp-buffer
    (let* (;; 명령줄 인자는 Windows ANSI 코드페이지로 변환되므로 한글을 이스케이프해 ASCII로 넘김.
           (print-escape-multibyte t)
           (exit-code
            (apply #'call-process
                   (expand-file-name invocation-name invocation-directory)
                   ;; stdout만 결과로 읽고 stderr의 메시지는 버림.
                   nil '(t nil) nil
                   (append (list "-Q" "--batch"
                                 "-l" init-completion-test--test-helper-file
                                 "--eval" "(setq load-prefer-newer t)")
                           setup-arguments
                           (list "--eval" (format "(prin1 %S)" form))))))
      (unless (eq exit-code 0)
        (error "Child Emacs failed (%s): %s" exit-code (buffer-string)))
      (car (read-from-string (buffer-string))))))

(defun init-completion-test--eval-with-module (form)
  "새 Emacs에서 인코딩 정책과 init-completion을 적용한 뒤 FORM을 평가한 값을 반환한다."
  (init-completion-test--eval-in-child
   '("--eval" "(test-helper-initialize-packages)"
     "-l" "init-coding" "--eval" "(init-coding-setup)"
     "-l" "init-completion")
   form))

(defun init-completion-test--call-with-mixed-encoding-directory (callback-function)
  "cp949 파일과 UTF-8 파일이 섞인 임시 폴더 경로를 CALLBACK-FUNCTION에 넘긴다.
파일 이름에 한글이 든 UTF-8 파일(\"한글 이름.txt\")도 함께 만듦."
  (let ((temporary-directory (file-name-as-directory
                              (make-temp-file "init-completion-test-" t))))
    (unwind-protect
        (progn
          (let ((coding-system-for-write 'cp949-unix))
            (write-region "needle 검색어 레거시\n" nil
                          (expand-file-name "legacy.txt" temporary-directory)
                          nil 'silent))
          (let ((coding-system-for-write 'utf-8-unix))
            (write-region "needle 검색어 유니코드\n" nil
                          (expand-file-name "unicode.txt" temporary-directory)
                          nil 'silent)
            (write-region "needle 한글 파일 이름\n" nil
                          (expand-file-name "한글 이름.txt" temporary-directory)
                          nil 'silent))
          (funcall callback-function temporary-directory))
      (delete-directory temporary-directory t))))

(defun init-completion-test--process-output-form (command-form)
  "consult처럼 `make-process'로 COMMAND-FORM 명령을 실행해 출력 문자열을 돌려주는 폼."
  `(let* ((output-buffer (generate-new-buffer " *init-completion-test-output*"))
          (process (make-process :name "init-completion-test"
                                 :buffer output-buffer
                                 :stderr (generate-new-buffer " *init-completion-test-stderr*")
                                 :connection-type 'pipe
                                 :noquery t
                                 :sentinel #'ignore
                                 :command ,command-form)))
     (while (process-live-p process)
       (accept-process-output process 0.1))
     (while (accept-process-output process 0.1))
     (with-current-buffer output-buffer (buffer-string))))

(defun init-completion-test--git-grep-form (directory pattern)
  "DIRECTORY에서 실제 `consult-git-grep' 안에서 PATTERN으로 git grep을 실행하는 폼.
consult는 미니버퍼 입력이 바뀔 때 git을 실행하므로, batch에서는 미니버퍼를 띄우는
`consult--grep'만 바꿔 같은 빌더로 명령을 만들고 그 자리에서 실행함."
  `(progn
     (require 'consult)
     (cl-letf (((symbol-function 'consult--grep)
                (lambda (_prompt make-builder directory _initial)
                  (let ((default-directory directory))
                    ,(init-completion-test--process-output-form
                      `(car (funcall (funcall make-builder nil) ,pattern)))))))
       (consult-git-grep ,directory))))

(defun init-completion-test--xref-form (directory pattern)
  "DIRECTORY의 파일들을 xref로 PATTERN 검색해 (요약 . 파일 이름) 목록을 돌려주는 폼.
Git Bash에서 실행하면 SHELL 환경 변수 때문에 셸이 bash가 될 수 있으므로, 실제
Emacs처럼 cmdproxy를 셸로 지정함."
  `(progn
     (require 'xref)
     (let ((shell-file-name (expand-file-name "cmdproxy.exe" exec-directory))
           (shell-command-switch "-c"))
       (mapcar (lambda (item)
                 (cons (xref-item-summary item)
                       (xref-location-group (xref-item-location item))))
               (xref-matches-in-files
                ,pattern (directory-files ,directory t "\\.txt\\'"))))))

;;; 설정값

(ert-deftest init-completion-test-styles ()
  (init-completion-test--require-module)
  (should (equal completion-styles '(orderless basic)))
  (should (equal (alist-get 'file completion-category-overrides)
                 '((styles partial-completion))))
  ;; Eglot 후보는 서버가 걸러 준 목록이므로 orderless로만 다시 거름.
  (should (equal (alist-get 'eglot completion-category-overrides)
                 '((styles orderless))))
  (should (equal (alist-get 'eglot-capf completion-category-overrides)
                 '((styles orderless)))))

(ert-deftest init-completion-test-minibuffer-modes-start-after-init ()
  (init-completion-test--require-module)
  (should (memq #'vertico-mode after-init-hook))
  (should (memq #'marginalia-mode after-init-hook))
  (should (memq #'consult-preview-at-point-mode embark-collect-mode-hook)))

(ert-deftest init-completion-test-corfu-only-in-prog-mode ()
  ;; 한글 IME 조합 중 자동 팝업이 끼어들지 않도록 corfu는 prog-mode에서만 켬.
  (init-completion-test--require-module)
  (require 'corfu)
  (should (equal global-corfu-modes '(prog-mode)))
  (should (memq #'global-corfu-mode after-init-hook))
  ;; prog-mode에서는 두 글자를 친 뒤 잠시 멈추면 팝업이 자동으로 뜸. 지연·글자 수
  ;; 설정은 corfu-mode가 켜질 때 로드되는 corfu-auto에 있음.
  (should (eq corfu-auto t))
  (require 'corfu-auto)
  (should (= corfu-auto-prefix 2))
  (should (= corfu-auto-delay 0.2))
  (should (bound-and-true-p corfu-popupinfo-mode))
  (should (bound-and-true-p corfu-history-mode)))

(ert-deftest init-completion-test-tab-completes ()
  (init-completion-test--require-module)
  (should (eq (default-value 'tab-always-indent) 'complete))
  (should-not text-mode-ispell-word-completion))

(ert-deftest init-completion-test-keys ()
  (init-completion-test--require-module)
  (dolist (binding '(("C-x b" . consult-buffer)
                     ("M-y" . consult-yank-pop)
                     ("M-s r" . consult-ripgrep)
                     ("M-s l" . consult-line)
                     ("M-g i" . consult-imenu)
                     ("C-." . embark-act)))
    (should (eq (keymap-lookup global-map (car binding)) (cdr binding)))))

(ert-deftest init-completion-test-consult-async-min-input ()
  ;; 한글은 두 음절 단어가 많으므로 consult-ripgrep 등 비동기 검색을 두 글자부터 시작함.
  ;; consult는 시작할 때 로드하지 않고, 로드된 뒤에 값이 적용되어야 함.
  (skip-unless (init-completion-test--packages-available-p))
  (should (equal (init-completion-test--eval-with-module
                  '(list (featurep 'consult)
                         (progn (require 'consult) consult-async-min-input)))
                 '(nil 2))))

(ert-deftest init-completion-test-xref-uses-consult ()
  (init-completion-test--require-module)
  (require 'xref)
  (should (eq xref-show-xrefs-function #'consult-xref))
  (should (eq xref-show-definitions-function #'consult-xref))
  (should (eq xref-search-program 'ripgrep)))

(ert-deftest init-completion-test-eglot-capf-busts-cache ()
  ;; Eglot 후보는 입력마다 서버에서 다시 받아야 하므로 cape-wrap-buster로 캐시를 끔.
  (init-completion-test--require-module)
  (require 'eglot)
  (should (advice-member-p #'cape-wrap-buster 'eglot-completion-at-point)))

;;; ripgrep 인코딩

(ert-deftest init-completion-test-rg-mixed-encoding ()
  ;; cp949 줄과 UTF-8 줄이 한 출력에 섞이면 자동 판별이 cp949를 골라 UTF-8 줄이 깨짐.
  (skip-unless (and (executable-find "rg") (init-completion-test--packages-available-p)))
  (init-completion-test--call-with-mixed-encoding-directory
   (lambda (directory)
     (should (init-completion-test--eval-with-module
              `(let ((default-directory ,directory))
                 (with-temp-buffer
                   (call-process "rg" nil t nil "--no-heading" "needle" ".")
                   (and (string-match-p "needle 검색어 유니코드" (buffer-string))
                        t))))))))

(ert-deftest init-completion-test-rg-korean-pattern ()
  ;; 명령줄 인자는 ANSI 코드페이지(cp949)로 전달되므로, 한글 검색어가 UTF-8로
  ;; 인코딩되면 rg가 깨진 패턴을 받아 아무것도 찾지 못함.
  (skip-unless (and (executable-find "rg") (init-completion-test--packages-available-p)))
  (init-completion-test--call-with-mixed-encoding-directory
   (lambda (directory)
     (should (init-completion-test--eval-with-module
              `(let ((default-directory ,directory))
                 (with-temp-buffer
                   (call-process "rg" nil t nil "--no-heading" "검색어" ".")
                   (and (string-match-p "검색어 유니코드" (buffer-string))
                        t))))))))

(ert-deftest init-completion-test-fd-korean-pattern ()
  ;; consult-fd(M-s d)도 rg처럼 인자는 ANSI 코드페이지로, 출력(UTF-8 경로)은 UTF-8로
  ;; 처리해야 한글 파일 이름을 찾고 보여 줄 수 있음.
  (skip-unless (and (executable-find "fd") (init-completion-test--packages-available-p)))
  (init-completion-test--call-with-mixed-encoding-directory
   (lambda (directory)
     (should (init-completion-test--eval-with-module
              `(let ((default-directory ,directory))
                 (and (string-match-p
                       "한글 이름\\.txt"
                       ,(init-completion-test--process-output-form
                         '(list "fd" "--color=never" "한글")))
                      t)))))))

(ert-deftest init-completion-test-git-grep-encoding ()
  ;; consult-git-grep(M-s g)의 git 출력(--null)은 자동 판별이 바이너리로 보고, 한글
  ;; 검색어는 UTF-8 인자로 넘어가 깨짐. git 전체가 아니라 이 명령 안에서만 고침.
  (skip-unless (and (executable-find "git") (init-completion-test--packages-available-p)))
  (init-completion-test--call-with-mixed-encoding-directory
   (lambda (directory)
     (let ((default-directory directory))
       (should (eq 0 (call-process "git" nil nil nil "init" "--quiet")))
       (should (eq 0 (call-process "git" nil nil nil "add" "."))))
     (should
      (equal
       (init-completion-test--eval-with-module
        `(list
          (let ((output ,(init-completion-test--git-grep-form directory "needle")))
            (and (string-match-p "needle 검색어 유니코드" output)
                 (string-match-p "한글 이름\\.txt" output)
                 t))
          (and (string-match-p
                "검색어 유니코드"
                ,(init-completion-test--git-grep-form directory "검색어"))
               t)))
       '(t t))))))

(defun init-completion-test--xref-results-form (directory)
  "DIRECTORY를 xref로 ASCII 검색어와 한글 검색어로 검색해 결과를 t/nil 목록으로 돌려주는 폼.
UTF-8 줄, 한글 파일 이름, 한글 검색어 결과를 차례로 확인함."
  `(list
    (and (assoc "needle 검색어 유니코드"
                ,(init-completion-test--xref-form directory "needle"))
         t)
    (and (seq-find (lambda (match)
                     (string-match-p "한글 이름\\.txt\\'" (cdr match)))
                   ,(init-completion-test--xref-form directory "needle"))
         t)
    (and (assoc "needle 검색어 유니코드"
                ,(init-completion-test--xref-form directory "검색어"))
         t)))

(ert-deftest init-completion-test-xref-ripgrep-encoding ()
  ;; xref(project-find-regexp 등)는 cmdproxy와 xargs를 거쳐 rg를 실행하므로 rg 항목이
  ;; 적용되지 않고, --null 출력은 바이너리로 판별되어 UTF-8 줄과 한글 파일 이름이 깨짐.
  ;; xargs가 PATH에 없으면 모듈이 Git의 xargs를 쓰게 하므로 xargs 유무로 건너뛰지 않음.
  (skip-unless (and (eq system-type 'windows-nt)
                    (executable-find "rg")
                    (init-completion-test--packages-available-p)))
  (init-completion-test--call-with-mixed-encoding-directory
   (lambda (directory)
     (should
      (equal
       (init-completion-test--eval-with-module
        (init-completion-test--xref-results-form directory))
       '(t t t))))))

(defconst init-completion-test--hide-xargs-form
  '(let ((xargs-directory-p
          (lambda (directory)
            (and (stringp directory)
                 (not (string-empty-p directory))
                 (or (file-executable-p (expand-file-name "xargs.exe" directory))
                     (file-executable-p (expand-file-name "xargs" directory)))))))
     (setq exec-path (seq-remove xargs-directory-p exec-path))
     (setenv "PATH" (mapconcat #'identity
                               (seq-remove xargs-directory-p
                                           (split-string (or (getenv "PATH") "")
                                                         path-separator))
                               path-separator)))
  "exec-path와 환경 변수 PATH에서 xargs가 있는 폴더를 모두 빼는 폼.
runemacs로 실행한 Emacs처럼 Git의 usr/bin이 PATH에 없는 상태를 만듦.")

(ert-deftest init-completion-test-xref-without-xargs-on-path ()
  ;; Emacs 31의 xref 검색 명령은 "xargs -0 ... rg ..."를 cmdproxy로 실행함. runemacs로
  ;; 실행하면 Git의 usr/bin이 PATH에 없어 xargs를 찾지 못하고 검색이 실패함
  ;; (C-x p g, dired-do-find-regexp). xref가 로드되기 전에 xargs를 PATH에서 빼고, 모듈이
  ;; Git의 xargs.exe 절대 경로를 쓰게 해 실제로 검색되는지 확인함.
  (skip-unless (and (eq system-type 'windows-nt)
                    (executable-find "rg") (executable-find "git")
                    (init-completion-test--packages-available-p)))
  (init-completion-test--call-with-mixed-encoding-directory
   (lambda (directory)
     (should
      (equal
       (init-completion-test--eval-in-child
        (list "--eval" (format "%S" init-completion-test--hide-xargs-form)
              "--eval" "(test-helper-initialize-packages)"
              "-l" "init-coding" "--eval" "(init-coding-setup)"
              "-l" "init-completion")
        `(list
          ;; xargs를 실제로 PATH에서 뺐는지 확인함.
          (and (null (executable-find "xargs"))
               (not (eq 0 (let ((shell-file-name
                                 (expand-file-name "cmdproxy.exe" exec-directory)))
                            (call-process-shell-command "xargs --version")))))
          ,(init-completion-test--xref-results-form directory)))
       '(t (t t t)))))))

;;; 패키지 설치 시점

(ert-deftest init-completion-test-ensure-runs-at-load-not-compile ()
  ;; Emacs 31은 시작할 때 package-initialize 전에 user-lisp/를 byte-compile함.
  ;; 컴파일 중에 :ensure가 실행되면 설치된 패키지도 없다고 판단해 네트워크에 접속하므로,
  ;; 설치 확인은 컴파일이 아니라 로드할 때 일어나야 함.
  (let ((temporary-directory (file-name-as-directory
                              (make-temp-file "init-completion-test-ensure-" t))))
    (unwind-protect
        (let ((package-directory (expand-file-name "elpa" temporary-directory))
              (compiled-file (expand-file-name "init-completion.elc" temporary-directory)))
          (should
           (equal
            (init-completion-test--eval-in-child
             nil
             `(progn
                (require 'package)
                (require 'bytecomp)
                ;; 존재하지 않는 로컬 아카이브를 써서 실제 네트워크 접속 없이 설치 시도를 관찰함.
                (setq package-archives
                      '(("init-completion-test" . ,(expand-file-name "no-archive/"
                                                                     temporary-directory)))
                      package-user-dir ,package-directory)
                (let ((byte-compile-dest-file-function (lambda (_source) ,compiled-file)))
                  (byte-compile-file ,init-completion-test--module-file))
                (list
                 ;; 컴파일 직후: 경고도, 패키지 디렉터리도 없어야 함.
                 (and (get-buffer "*Warnings*") t)
                 (file-exists-p ,package-directory)
                 ;; 로드할 때는 없는 패키지를 설치하려고 시도해야 함.
                 (progn
                   (load ,compiled-file nil t)
                   (and (get-buffer "*Warnings*")
                        (with-current-buffer "*Warnings*"
                          (string-match-p "vertico" (buffer-string)))
                        t)))))
            '(nil nil t))))
      (delete-directory temporary-directory t))))

(defun init-completion-test--installed-package-directory (package)
  "저장소 elpa/에 설치된 PACKAGE의 디렉터리 경로를 반환한다."
  (file-name-directory (locate-library (symbol-name package))))

(defun init-completion-test--archive-entry (package-directory)
  "PACKAGE-DIRECTORY의 -pkg.el을 읽어 archive-contents 항목을 만든다."
  (let* ((name (replace-regexp-in-string
                "-[0-9.]+/?\\'" ""
                (file-name-nondirectory (directory-file-name package-directory))))
         (definition (with-temp-buffer
                       (insert-file-contents
                        (expand-file-name (concat name "-pkg.el") package-directory))
                       (read (current-buffer))))
         (requirements (mapcar (lambda (requirement)
                                 (list (car requirement)
                                       (version-to-list (cadr requirement))))
                               (eval (nth 4 definition) t))))
    (cons (intern name)
          (vector (version-to-list (nth 2 definition)) requirements
                  (nth 3 definition) 'tar nil))))

(defun init-completion-test--make-local-archive (archive-directory staging-directory packages)
  "PACKAGES의 설치본으로 ARCHIVE-DIRECTORY에 로컬 패키지 아카이브를 만든다.
.elc와 autoloads 파일은 빼서, 설치할 때 실제 아카이브처럼 다시 컴파일되게 함."
  (make-directory archive-directory t)
  (make-directory staging-directory t)
  (let ((entries nil))
    (dolist (package packages)
      (let* ((source-directory (init-completion-test--installed-package-directory package))
             (directory-name (file-name-nondirectory (directory-file-name source-directory)))
             (target-directory (expand-file-name directory-name staging-directory)))
        (make-directory target-directory t)
        (dolist (file (directory-files source-directory t "\\`[^.]"))
          (unless (or (file-directory-p file)
                      (string-match-p "\\(?:\\.elc\\|-autoloads\\.el\\)\\'" file))
            (copy-file file (file-name-as-directory target-directory))))
        ;; GNU tar는 "D:"를 원격 호스트로 해석하므로 상대 경로만 넘김.
        (let ((default-directory (file-name-as-directory staging-directory)))
          (unless (eq 0 (call-process "tar" nil nil nil "-cf"
                                      (file-relative-name
                                       (expand-file-name (concat directory-name ".tar")
                                                         archive-directory))
                                      directory-name))
            (error "tar failed for %s" directory-name)))
        (push (init-completion-test--archive-entry source-directory) entries)))
    (with-temp-file (expand-file-name "archive-contents" archive-directory)
      (let ((print-length nil)
            (print-level nil))
        (prin1 (cons 1 (nreverse entries)) (current-buffer))))))

(ert-deftest init-completion-test-first-install-has-no-warnings ()
  ;; 처음 시작할 때 consult와 embark를 이어서 설치하면, embark를 컴파일하는 동안
  ;; 이미 로드된 consult 때문에 embark의 확인 코드가 "embark-consult를 설치하라"는
  ;; 경고를 *Warnings*에 남김. 바로 다음에 embark-consult를 설치하므로 거짓 경고임.
  (skip-unless (and (executable-find "tar") (init-completion-test--packages-available-p)))
  (let ((temporary-directory (file-name-as-directory
                              (make-temp-file "init-completion-test-install-" t))))
    (unwind-protect
        (let ((package-directory (expand-file-name "elpa" temporary-directory))
              (archive-directory (expand-file-name "archive/" temporary-directory)))
          (init-completion-test--make-local-archive
           archive-directory (expand-file-name "staging" temporary-directory)
           '(consult embark embark-consult))
          ;; 경고와 관계없는 패키지는 설치본을 복사해 설치 시간을 줄임.
          (make-directory package-directory t)
          (dolist (package '(vertico orderless marginalia corfu cape))
            (let ((source-directory (init-completion-test--installed-package-directory package)))
              (copy-directory source-directory
                              (expand-file-name (file-name-nondirectory
                                                 (directory-file-name source-directory))
                                                package-directory))))
          (should
           (equal
            (init-completion-test--eval-in-child
             nil
             `(progn
                (require 'package)
                (setq package-user-dir ,package-directory
                      package-archives '(("init-completion-test" . ,archive-directory)))
                (package-initialize)
                (load ,init-completion-test--module-file nil t)
                (list (and (package-installed-p 'consult)
                           (package-installed-p 'embark)
                           (package-installed-p 'embark-consult)
                           t)
                      (and (get-buffer "*Warnings*")
                           (with-current-buffer "*Warnings*"
                             (string-match-p "embark-consult" (buffer-string)))
                           t)
                      ;; 경고를 거르는 advice는 설치가 끝나면 남아 있지 않아야 함.
                      (and (advice-member-p 'init-completion--drop-embark-consult-warning
                                            'display-warning)
                           t))))
            '(t nil nil))))
      (delete-directory temporary-directory t))))

(provide 'init-completion-test)
