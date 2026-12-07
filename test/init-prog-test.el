;;; init-prog-test.el --- init-prog 모듈 테스트 -*- lexical-binding: t; coding: utf-8; -*-

;; 언어 서버 테스트는 실제 서버(ty, clangd)를 batch에서 띄워 진단 수신까지 확인함.
;; 서버, 패키지, tree-sitter 문법이 없으면 skip함.

(require 'ert)
(require 'cl-lib)
(load (expand-file-name "test-helper.el"
                        (file-name-directory (or load-file-name buffer-file-name)))
      nil t)

(test-helper-initialize-packages)

;; -Q로 실행하면 user-emacs-directory가 저장소가 아니므로, 저장소의 tree-sitter/에
;; 설치한 문법을 찾도록 추가함.
(add-to-list 'treesit-extra-load-path
             (expand-file-name "tree-sitter" test-helper-project-root))

(require 'use-package)
(defvar init-prog-upgrade-eglot-on-load)

;; 시작할 때 자동 컴파일된 낡은 .elc 대신 수정한 .el을 로드함. 테스트를 로드할 때
;; 네트워크 접속과 elpa/ 설치를 하지 않도록 Eglot 업그레이드와 use-package 설치를 끔.
;; 패키지가 없으면 해당 테스트가 skip함.
(let ((load-prefer-newer t)
      (init-prog-upgrade-eglot-on-load nil)
      (use-package-ensure-function #'ignore))
  (require 'init-prog nil t))

(defconst init-prog-test--server-timeout 30
  "언어 서버 연결과 진단 수신을 기다리는 최대 초.")

(defconst init-prog-test--source-file
  (expand-file-name "user-lisp/init-prog.el" test-helper-project-root)
  "테스트하는 모듈 소스 파일.")

(defun init-prog-test--server-contact (mode)
  "Eglot이 MODE에 사용할 서버 명령(contact)을 `eglot-server-programs'에서 찾는다."
  (cl-loop for (modes . contact) in eglot-server-programs
           when (cl-some (lambda (entry) (eq mode (if (consp entry) (car entry) entry)))
                         (if (listp modes) modes (list modes)))
           return contact))

(defun init-prog-test--call-with-project-file
    (file-name content callback-function &optional extra-files directory-prefix)
  "임시 프로젝트에 FILE-NAME을 CONTENT로 만들고 연 버퍼를 CALLBACK-FUNCTION에 넘긴다.
EXTRA-FILES는 같은 폴더에 함께 만들 (이름 . 내용) 목록이고, DIRECTORY-PREFIX는 임시
폴더 이름의 앞부분임. 끝나면 Eglot 서버를 종료하고 버퍼와 임시 폴더를 지움."
  (let* ((project-directory (file-name-as-directory
                             (make-temp-file (or directory-prefix "init-prog-test-") t)))
         (source-file (expand-file-name file-name project-directory))
         (source-buffer nil))
    (unwind-protect
        (progn
          (let ((coding-system-for-write 'utf-8-unix))
            (dolist (extra-file extra-files)
              (write-region (cdr extra-file) nil
                            (expand-file-name (car extra-file) project-directory) nil 'silent))
            (write-region content nil source-file nil 'silent))
          (setq source-buffer (find-file-noselect source-file))
          (funcall callback-function source-buffer))
      (when (buffer-live-p source-buffer)
        (with-current-buffer source-buffer
          (let ((server (and (fboundp 'eglot-current-server) (eglot-current-server))))
            (when server
              (ignore-errors (eglot-shutdown server))))
          ;; 포맷 등으로 바뀐 버퍼를 batch에서 지울 때 확인 질문이 나오지 않게 함.
          (set-buffer-modified-p nil))
        (kill-buffer source-buffer))
      (delete-directory project-directory t))))

(defun init-prog-test--wait-until (predicate)
  "PREDICATE가 non-nil을 반환할 때까지 프로세스 출력과 타이머를 처리하며 기다린다.
제한 시간 안에 참이 되면 그 값을, 아니면 nil을 반환함."
  (let ((deadline (+ (float-time) init-prog-test--server-timeout))
        (result nil))
    (while (and (not (setq result (funcall predicate)))
                (< (float-time) deadline))
      (accept-process-output nil 0.2))
    result))

(defun init-prog-test--connect-and-collect-diagnostics (source-buffer)
  "SOURCE-BUFFER에서 명령 루프 한 번을 흉내 내 Eglot을 연결하고 Flymake 진단 목록을 반환한다."
  (with-current-buffer source-buffer
    ;; eglot-ensure는 다음 명령이 끝날 때(post-command-hook) 연결하므로 batch에서 직접 실행함.
    (run-hooks 'post-command-hook)
    (should (init-prog-test--wait-until #'eglot-current-server))
    ;; Flymake는 버퍼가 창에 보일 때까지 검사를 미루는데 batch에는 창이 없으므로 직접 시작함.
    (flymake-start)
    (init-prog-test--wait-until #'flymake-diagnostics)))

(defun init-prog-test--diagnostic-matches-p (diagnostics regexp)
  "DIAGNOSTICS 중 메시지가 REGEXP와 맞는 진단이 있으면 non-nil을 반환한다."
  (seq-some (lambda (diagnostic)
              (string-match-p regexp (flymake-diagnostic-text diagnostic)))
            diagnostics))

(defun init-prog-test--messages-end ()
  "*Messages* 버퍼의 현재 끝 위치. 이후에 남은 메시지만 검사할 때 씀."
  (with-current-buffer (messages-buffer)
    (point-max)))

(defun init-prog-test--messages-since (position)
  "*Messages* 버퍼에서 POSITION 이후에 남은 내용을 반환한다."
  (with-current-buffer (messages-buffer)
    (buffer-substring-no-properties (min position (point-max)) (point-max))))

(defun init-prog-test--eval-without-grammars (form)
  "문법을 한 번도 로드하지 않은 새 Emacs에서 init-prog를 로드하고 FORM의 값을 반환한다.
Windows는 한 번 로드한 문법 DLL을 프로세스가 끝날 때까지 남겨 두므로, 문법이 없는 상태는
새 프로세스에서만 재현됨. user-emacs-directory는 빈 임시 폴더라 문법을 찾지 못하고,
Eglot 업그레이드와 패키지 설치를 꺼 네트워크에는 접속하지 않음."
  (let* ((emacs-directory (file-name-as-directory (make-temp-file "init-prog-fresh-" t)))
         (fresh-form
          `(progn
             (setq user-emacs-directory ,emacs-directory
                   ;; 자동 컴파일된 낡은 .elc 대신 수정한 .el을 로드함.
                   load-prefer-newer t
                   use-package-ensure-function #'ignore)
             (add-to-list 'load-path ,(expand-file-name "user-lisp" test-helper-project-root))
             (defvar init-prog-upgrade-eglot-on-load nil)
             (require 'init-prog)
             (princ (format "\nRESULT %S\n" ,form)))))
    (unwind-protect
        (with-temp-buffer
          (let ((exit-code (call-process (expand-file-name invocation-name invocation-directory)
                                         nil t nil "-Q" "--batch"
                                         "--eval" (prin1-to-string fresh-form))))
            (goto-char (point-min))
            (unless (and (eq exit-code 0)
                         (re-search-forward "^RESULT \\(.*\\)$" nil t))
              (error "새 Emacs 실행 실패(%s): %s" exit-code (buffer-string)))
            (car (read-from-string (match-string 1)))))
      (delete-directory emacs-directory t))))

(defmacro init-prog-test--with-isolated-packages (&rest body)
  "빈 임시 package-user-dir와 빈 패키지 저장소 목록으로 BODY를 실행한다.
저장소 목록이 비어 있으므로 목록 갱신과 설치가 네트워크에 접속하지 않음. ELPA Eglot이
없는 것으로 보이도록 package-alist에서 Eglot만 뺌."
  (declare (indent 0))
  `(let* ((package-user-dir (make-temp-file "init-prog-elpa-" t))
          (package-archives nil)
          (package-archive-contents nil)
          (package-alist (assq-delete-all 'eglot (copy-alist package-alist)))
          (package-check-signature nil))
     (unwind-protect
         (progn ,@body)
       (delete-directory package-user-dir t))))

(defmacro init-prog-test--counting-calls (function counter &rest body)
  "BODY를 실행하는 동안 FUNCTION이 실제로 호출된 횟수를 COUNTER 변수에 더한다.
함수 동작은 그대로 두고 호출만 셈. 함수를 다시 정의해도 유지되도록 advice를 씀."
  (declare (indent 2))
  (let ((advice (make-symbol "counting-advice")))
    `(let ((,advice (lambda (&rest _arguments) (cl-incf ,counter))))
       (advice-add ,function :before ,advice)
       (unwind-protect
           (progn ,@body)
         (advice-remove ,function ,advice)))))

(defun init-prog-test--reachable-p (repository-url)
  "git으로 REPOSITORY-URL에 접속할 수 있으면 t를 반환한다."
  (eq 0 (call-process "git" nil nil nil "ls-remote" "--exit-code" repository-url "HEAD")))

;;; tree-sitter

(ert-deftest init-prog-test-grammar-languages ()
  (should (equal (default-value 'init-prog-grammar-languages)
                 '(c cpp rust python typescript tsx bash))))

(ert-deftest init-prog-test-grammar-sources-are-pinned ()
  ;; 문법 버전이 Emacs 31.1의 ts 모드 쿼리와 맞아야 하므로 커밋을 고정함.
  (dolist (language init-prog-grammar-languages)
    (let ((recipe (assq language treesit-language-source-alist)))
      (should recipe)
      (should (string-prefix-p "https://github.com/" (nth 1 recipe)))
      (should (stringp (plist-get (nthcdr 2 recipe) :commit))))))

(ert-deftest init-prog-test-install-grammars-skips-installed ()
  (skip-unless (and (treesit-available-p)
                    (seq-every-p #'treesit-language-available-p init-prog-grammar-languages)))
  (let ((install-calls 0))
    (init-prog-test--counting-calls 'treesit-install-language-grammar install-calls
      (should-not (init-prog-install-grammars)))
    (should (= install-calls 0))))

(ert-deftest init-prog-test-install-grammars-installs-missing ()
  ;; 없는 문법만 실제로 받아 컴파일하고, 설치한 언어 목록을 반환하며 그 ts 모드를 바로 켜야 함.
  (skip-unless (and (treesit-available-p)
                    (executable-find "git")
                    (executable-find "gcc")
                    (init-prog-test--reachable-p
                     (nth 1 (assq 'c treesit-language-source-alist)))))
  (should (equal (init-prog-test--eval-without-grammars
                  '(let ((init-prog-grammar-languages '(c))
                         (before (list (treesit-language-available-p 'c)
                                       (and (memq 'c-ts-mode treesit-enabled-modes) t))))
                     (list before
                           (init-prog-install-grammars)
                           (treesit-language-available-p 'c)
                           (and (memq 'c-ts-mode treesit-enabled-modes) t)
                           (major-mode-remap 'c-mode))))
                 ;; 설치 전: 문법 없음, ts 모드 꺼짐. 설치 후: (c) 반환, 문법 있음, ts 모드 켜짐.
                 '((nil nil) (c) t t c-ts-mode))))

(ert-deftest init-prog-test-enabled-modes ()
  (skip-unless (and (treesit-available-p)
                    (seq-every-p #'treesit-language-available-p init-prog-grammar-languages)))
  (dolist (mode '(c-ts-mode c++-ts-mode c-or-c++-ts-mode rust-ts-mode python-ts-mode
                  typescript-ts-mode tsx-ts-mode bash-ts-mode))
    (should (memq mode treesit-enabled-modes)))
  ;; 설정 함수(:set)까지 적용되어 기존 모드가 ts 모드로 바뀌어야 함.
  (should (eq (major-mode-remap 'python-mode) 'python-ts-mode))
  (should (eq (major-mode-remap 'c-mode) 'c-ts-mode))
  (should (eq (major-mode-remap 'sh-mode) 'bash-ts-mode)))

(ert-deftest init-prog-test-ts-modes-need-grammars ()
  ;; 문법이 없는데 ts 모드로 바꾸면 하이라이트 없는 버퍼가 되고 열 때마다 설치를 물으므로,
  ;; 문법이 있는 모드만 켜야 함.
  (skip-unless (treesit-available-p))
  (let ((results
         (init-prog-test--eval-without-grammars
          '(let ((script-file (expand-file-name "build.sh" user-emacs-directory)))
             (write-region "echo hi\n" nil script-file nil 'silent)
             (list (treesit-language-available-p 'python)
                   treesit-enabled-modes
                   (major-mode-remap 'python-mode)
                   (major-mode-remap 'c-mode)
                   (with-current-buffer (find-file-noselect script-file)
                     major-mode))))))
    (should (equal results '(nil nil python-mode c-mode sh-mode)))))

;;; Eglot

(ert-deftest init-prog-test-server-programs ()
  (skip-unless (require 'eglot nil t))
  (should (equal (init-prog-test--server-contact 'python-ts-mode) '("ty" "server")))
  (let ((rust-contact (init-prog-test--server-contact 'rust-ts-mode)))
    (should (equal (car rust-contact) "rust-analyzer"))
    (should (equal (plist-get (plist-get (cdr rust-contact) :initializationOptions) :check)
                   '(:command "clippy"))))
  (dolist (mode '(c-mode c-ts-mode c++-mode c++-ts-mode c-or-c++-ts-mode))
    (should (eq (init-prog-test--server-contact mode) #'init-prog-clangd-contact)))
  (let* ((gcc-path (and (eq system-type 'windows-nt) (executable-find "gcc")))
         (gcc-target (and gcc-path
                          (string-trim (car (process-lines "gcc" "-dumpmachine")))))
         (gcc-directory (and gcc-path (file-name-directory gcc-path))))
    ;; MinGW gcc만 있는 Windows는 clang 기본 대상(MSVC)으로는 표준 헤더를 찾지 못하므로,
    ;; compile_commands.json이 없을 때 쓰는 기본 플래그를 gcc 대상으로 둠. clangd가 실행해
    ;; 헤더 경로를 물어볼 컴파일러는 PATH의 gcc가 있는 폴더의 것만 허용함(저장소가 지정한
    ;; 임의의 gcc.exe를 실행하지 않도록).
    (should (equal (init-prog-clangd-contact)
                   (if gcc-target
                       ;; clangd의 패턴 비교는 대소문자를 구분하므로 드라이브 문자는 두 가지를 둠.
                       `("clangd" ,(let ((rest (substring gcc-directory 1))
                                         (drive (substring gcc-directory 0 1)))
                                     (concat "--query-driver="
                                             (mapconcat
                                              #'identity
                                              (list (concat (upcase drive) rest "gcc.exe")
                                                    (concat (downcase drive) rest "gcc.exe")
                                                    (concat (upcase drive) rest "g++.exe")
                                                    (concat (downcase drive) rest "g++.exe"))
                                              ",")))
                         :initializationOptions
                         (:fallbackFlags ,(vector (concat "--target=" gcc-target))))
                     '("clangd")))))
  (should (eq (init-prog-test--server-contact 'typescript-ts-mode)
              #'init-prog-typescript-contact)))

(ert-deftest init-prog-test-typescript-contact-follows-installed-typescript ()
  ;; TypeScript 7(네이티브 tsc)에는 tsserver가 없어 typescript-language-server가 시작되지
  ;; 않음. 전역 tsc가 7 이상이면 tsc --lsp를 쓰고, 프로젝트에 TypeScript 5·6이 직접
  ;; 설치되어 있으면 그 tsserver를 쓰는 typescript-language-server를 씀.
  (skip-unless (and (executable-find "tsc")
                    (<= 7 (or (init-prog--tsc-major-version) 0))))
  (let ((project-directory (file-name-as-directory
                            (make-temp-file "init-prog-test-ts-" t))))
    (unwind-protect
        (let ((default-directory project-directory))
          (should (equal (init-prog-typescript-contact) '("tsc" "--lsp" "--stdio")))
          (make-directory (expand-file-name "node_modules/typescript/lib" project-directory) t)
          (write-region "{\"name\": \"typescript\", \"version\": \"5.9.3\"}" nil
                        (expand-file-name "node_modules/typescript/package.json"
                                          project-directory)
                        nil 'silent)
          (should (equal (init-prog-typescript-contact)
                         '("typescript-language-server" "--stdio"))))
      (delete-directory project-directory t))))

(ert-deftest init-prog-test-typescript-contact-uses-buffer-directory-in-monorepo ()
  ;; 모노레포에서는 프로젝트 루트 아래 하위 패키지에만 TypeScript 5가 있을 수 있음. Eglot이
  ;; 프로젝트를 넘겨도 연결하는 버퍼의 폴더에서 찾아야 서버 사전 확인과 같은 서버를 고름.
  (skip-unless (and (executable-find "tsc")
                    (<= 7 (or (init-prog--tsc-major-version) 0))))
  ;; Eglot이 contact 함수를 부를 때는 project가 이미 로드되어 있음.
  (require 'project)
  (let* ((root-directory (file-name-as-directory
                          (make-temp-file "init-prog-test-monorepo-" t)))
         (package-directory (expand-file-name "packages/app/" root-directory))
         (source-directory (expand-file-name "src/" package-directory))
         (project (cons 'transient root-directory)))
    (unwind-protect
        (progn
          (make-directory (expand-file-name "node_modules/typescript" package-directory) t)
          (make-directory source-directory t)
          (write-region "{\"name\": \"typescript\", \"version\": \"5.9.3\"}" nil
                        (expand-file-name "node_modules/typescript/package.json"
                                          package-directory)
                        nil 'silent)
          (let ((default-directory source-directory))
            (should (equal (init-prog-typescript-contact nil project)
                           '("typescript-language-server" "--stdio"))))
          (let ((default-directory root-directory))
            (should (equal (init-prog-typescript-contact nil project)
                           '("tsc" "--lsp" "--stdio")))))
      (delete-directory root-directory t))))

(ert-deftest init-prog-test-typescript-diagnostics ()
  ;; 이 PC처럼 TypeScript 7만 전역에 있는 상태에서 실제로 타입 오류 진단을 받아야 함.
  (skip-unless (and (executable-find "tsc")
                    (treesit-language-available-p 'typescript)
                    (require 'eglot nil t)))
  (when (get-buffer "*Warnings*")
    (kill-buffer "*Warnings*"))
  (init-prog-test--call-with-project-file
   "main.ts" "const count: number = \"text\";\n"
   (lambda (source-buffer)
     (should (eq (buffer-local-value 'major-mode source-buffer) 'typescript-ts-mode))
     (should (init-prog-test--diagnostic-matches-p
              (init-prog-test--connect-and-collect-diagnostics source-buffer)
              "number"))
     ;; tsc 7은 프로젝트 밖(AppData 등)의 폴더 감시도 요청함. 받아들이면 폴더를 모두 훑느라
     ;; 수 분이 걸리고 감시 한도 경고가 남. 설정 변경 알림 등록도 경고 없이 처리해야 함.
     (with-current-buffer source-buffer
       (let ((deadline (+ (float-time) 5)))
         (while (< (float-time) deadline)
           (accept-process-output nil 0.2))))
     (let ((warnings (if (get-buffer "*Warnings*")
                         (with-current-buffer "*Warnings*" (buffer-string))
                       "")))
       (should-not (string-match-p "eglot-max-file-watches" warnings))
       (should-not (string-match-p "unsupported capability" warnings))))
   '(("tsconfig.json" . "{\"compilerOptions\": {\"strict\": true}}"))))

(defun init-prog-test--outside-root-watch-count (modes)
  "MODES를 맡는 Eglot 서버가 프로젝트 밖 폴더 감시를 요청받았을 때 만든 감시 수를 반환한다.
실제 서버 대신 파이프 프로세스로 Eglot 서버 객체를 만들고, Eglot의 등록 처리를 그대로
거쳐 실제 폴더에 file-notify 감시를 붙임."
  (let* ((project-directory (file-name-as-directory
                             (make-temp-file "init-prog-watch-project-" t)))
         (outside-directory (file-name-as-directory
                             (make-temp-file "init-prog-watch-outside-" t)))
         (process (make-pipe-process :name "init-prog-test-watch" :noquery t))
         (server nil))
    (unwind-protect
        (progn
          (setq server (make-instance 'eglot-lsp-server
                                      :name "init-prog-test-watch"
                                      :process process))
          (setf (eglot--project server) (cons 'transient project-directory)
                (eglot--languages server)
                (mapcar (lambda (mode) (cons mode "test")) modes))
          (eglot-register-capability
           server 'workspace/didChangeWatchedFiles "init-prog-test-watch"
           :watchers (vector (list :globPattern
                                   (list :baseUri (eglot-path-to-uri outside-directory)
                                         :pattern "**/*"))))
          (length (gethash "init-prog-test-watch" (eglot--file-watches server))))
      (when server
        (eglot-unregister-capability server 'workspace/didChangeWatchedFiles
                                     "init-prog-test-watch"))
      (delete-process process)
      (delete-directory project-directory t)
      (delete-directory outside-directory t))))

(ert-deftest init-prog-test-eglot-watches-outside-root-except-typescript ()
  ;; tsc 7은 AppData 전체 같은 프로젝트 밖 폴더 감시를 요청해 수 분 동안 멈추게 하고, ty는
  ;; 프로젝트에 .venv가 없으면 전역 site-packages(수백 폴더)를 감시해 서버를 끌 때마다 감시
  ;; 해제로 약 5초 멈추게 함. 그래서 두 서버만 프로젝트 밖 감시를 막고, 다른 서버를 위해
  ;; 전역 기본값(t)은 그대로 둬야 함.
  (skip-unless (require 'eglot nil t))
  (should (eq (default-value 'eglot-watch-files-outside-project-root) t))
  (should (< 0 (init-prog-test--outside-root-watch-count '(rust-ts-mode rust-mode))))
  (should (= (init-prog-test--outside-root-watch-count '(python-mode python-ts-mode)) 0))
  (should (= (init-prog-test--outside-root-watch-count '(typescript-ts-mode tsx-ts-mode)) 0)))

(ert-deftest init-prog-test-eglot-upgrade-is-noop-when-satisfied ()
  ;; Review Focus 3: 이미 충족하면 네트워크 접속(목록 갱신)이나 재설치를 하지 않아야 함.
  (skip-unless (let ((descriptors (cdr (assq 'eglot package-alist))))
                 (and descriptors
                      (version-list-<= '(1 26) (package-desc-version (car descriptors))))))
  (let ((install-calls 0)
        (refresh-calls 0))
    (init-prog-test--counting-calls 'package-install install-calls
      (init-prog-test--counting-calls 'package-refresh-contents refresh-calls
        (should-not (init-prog-ensure-eglot-version))
        (init-prog--upgrade-eglot-on-load)))
    (should (= install-calls 0))
    (should (= refresh-calls 0))))

(ert-deftest init-prog-test-eglot-upgrade-refreshes-archives-first ()
  ;; 목록 갱신이 GNU ELPA 서명 키도 가져오므로, 캐시된 목록에 Eglot이 있어도 설치 전에
  ;; 항상 갱신해야 함. 저장소 목록이 비어 있어 갱신 뒤에는 설치할 Eglot이 없음.
  (init-prog-test--with-isolated-packages
    (setq package-archive-contents
          (list (list 'eglot (package-desc-create :name 'eglot :version '(1 26)
                                                  :archive "gnu" :kind 'tar))))
    (let ((refresh-calls 0))
      (init-prog-test--counting-calls 'package-refresh-contents refresh-calls
        (should-error (init-prog-ensure-eglot-version)))
      (should (= refresh-calls 1)))))

(ert-deftest init-prog-test-failed-upgrade-is-not-retried-on-load ()
  ;; 서명 확인 실패 등으로 업그레이드가 실패하면, 다음 시작부터는 네트워크 접속과
  ;; *Warnings* 없이 다시 시도하는 방법만 안내해야 함.
  (init-prog-test--with-isolated-packages
    (let ((refresh-calls 0))
      (init-prog-test--counting-calls 'package-refresh-contents refresh-calls
        (when (get-buffer "*Warnings*")
          (kill-buffer "*Warnings*"))
        (init-prog--upgrade-eglot-on-load)
        (should (= refresh-calls 1))
        (should (get-buffer "*Warnings*"))
        (should (string-match-p "Eglot 업그레이드 실패"
                                (with-current-buffer "*Warnings*" (buffer-string))))
        (kill-buffer "*Warnings*")
        (let ((messages-start (init-prog-test--messages-end)))
          (init-prog--upgrade-eglot-on-load)
          (should (= refresh-calls 1))
          (should-not (get-buffer "*Warnings*"))
          (should (string-match-p "M-x init-prog-ensure-eglot-version"
                                  (init-prog-test--messages-since messages-start))))))))

(ert-deftest init-prog-test-load-without-upgrade-option-skips-upgrade ()
  ;; 테스트처럼 init-prog-upgrade-eglot-on-load를 끄고 로드하면 Eglot 확인을 하지 않아야 함.
  (init-prog-test--with-isolated-packages
    (let ((ensure-calls 0))
      (init-prog-test--counting-calls 'init-prog-ensure-eglot-version ensure-calls
        (let ((init-prog-upgrade-eglot-on-load nil)
              (use-package-ensure-function #'ignore))
          (load init-prog-test--source-file nil t)))
      (should (= ensure-calls 0)))))

(ert-deftest init-prog-test-compile-does-not-install-packages ()
  ;; Emacs 31은 init.el보다 먼저 user-lisp/를 byte-compile함. 그때 패키지를 설치하면 위치
  ;; 정보가 붙은 심볼이 package-selected-packages에 들어가 after-init-hook에서 오류가 나므로,
  ;; 컴파일은 설치를 시도하지 않아야 함. 저장소 목록을 비워 네트워크에는 접속하지 않음.
  (let* ((work-directory (file-name-as-directory (make-temp-file "init-prog-compile-" t)))
         (source-copy (expand-file-name "init-prog.el" work-directory))
         (compile-form
          `(progn
             (require 'package)
             (setq package-user-dir ,(expand-file-name "elpa" work-directory)
                   package-archives nil
                   package-check-signature nil)
             (package-initialize)
             (byte-compile-file ,source-copy)
             (princ (format "\nRESULT %S %S\n"
                            (and (get-buffer "*Warnings*") t)
                            package-selected-packages)))))
    (unwind-protect
        (progn
          (copy-file init-prog-test--source-file source-copy)
          (with-temp-buffer
            (should (eq 0 (call-process (expand-file-name invocation-name invocation-directory)
                                        nil t nil "-Q" "--batch"
                                        "--eval" (prin1-to-string compile-form))))
            (goto-char (point-min))
            (should (re-search-forward "^RESULT \\(.*\\)$" nil t))
            (should (equal (match-string 1) "nil nil"))))
      (delete-directory work-directory t))))

(ert-deftest init-prog-test-python-diagnostics ()
  (skip-unless (and (executable-find "ty")
                    (treesit-language-available-p 'python)
                    (require 'eglot nil t)))
  (init-prog-test--call-with-project-file
   "main.py" "x: int = \"s\"\n"
   (lambda (source-buffer)
     (should (eq (buffer-local-value 'major-mode source-buffer) 'python-ts-mode))
     (should (init-prog-test--diagnostic-matches-p
              (init-prog-test--connect-and-collect-diagnostics source-buffer)
              "int")))))

(ert-deftest init-prog-test-c-diagnostics ()
  (skip-unless (and (executable-find "clangd")
                    (treesit-language-available-p 'c)
                    (require 'eglot nil t)))
  (init-prog-test--call-with-project-file
   "main.c" "int main(void) { return 0 }\n"
   (lambda (source-buffer)
     (should (eq (buffer-local-value 'major-mode source-buffer) 'c-ts-mode))
     (should (init-prog-test--diagnostic-matches-p
              (init-prog-test--connect-and-collect-diagnostics source-buffer)
              "';'")))))

(defconst init-prog-test--c-source-with-headers
  "#include <stdio.h>
#include <stdlib.h>

int main(void)
{
    char *buffer = malloc(16);
    printf(\"%p\\n\", (void *)buffer);
    free(buffer);
    return 0
}
"
  "표준 헤더를 쓰는 올바른 C 코드. 진단이 반드시 오도록 끝에 ';' 하나만 빠뜨림.")

(ert-deftest init-prog-test-c-standard-headers-without-compile-commands ()
  ;; compile_commands.json이 없으면 clangd는 clang 기본 대상으로 검사함. 이 PC처럼 MinGW
  ;; gcc만 있으면 MSVC 헤더를 찾지 못해 모든 C 파일에 "file not found"와 선언되지 않은
  ;; 함수 오류가 나므로, 빠뜨린 ';' 오류만 나와야 함.
  (skip-unless (and (executable-find "clangd")
                    (treesit-language-available-p 'c)
                    (require 'eglot nil t)))
  (init-prog-test--call-with-project-file
   "main.c" init-prog-test--c-source-with-headers
   (lambda (source-buffer)
     (let ((diagnostics (init-prog-test--connect-and-collect-diagnostics source-buffer)))
       (should (init-prog-test--diagnostic-matches-p diagnostics "';'"))
       (should-not (init-prog-test--diagnostic-matches-p
                    diagnostics "file not found\\|undeclared"))))))

(ert-deftest init-prog-test-c-project-compile-commands-win ()
  ;; 프로젝트의 compile_commands.json이 있으면 기본 플래그 대신 그 명령을 써야 함. gcc로
  ;; 컴파일하는 명령이어도 --query-driver로 gcc의 헤더 경로를 받아 헤더를 찾아야 함.
  (skip-unless (and (executable-find "clangd")
                    (executable-find "gcc")
                    (treesit-language-available-p 'c)
                    (require 'eglot nil t)))
  (let ((source (concat "#ifndef FROM_PROJECT\n#error project flags ignored\n#endif\n"
                        init-prog-test--c-source-with-headers)))
    (init-prog-test--call-with-project-file
     "main.c" source
     (lambda (source-buffer)
       ;; clangd는 상대 directory로는 gcc 헤더 경로를 묻지 못하므로 절대 경로를 씀.
       (let ((project-directory (buffer-local-value 'default-directory source-buffer))
             (coding-system-for-write 'utf-8-unix))
         (write-region (json-serialize
                        (vector (list :directory (expand-file-name project-directory)
                                      :command "gcc -DFROM_PROJECT -c main.c"
                                      :file "main.c")))
                       nil (expand-file-name "compile_commands.json" project-directory)
                       nil 'silent))
       (let ((diagnostics (init-prog-test--connect-and-collect-diagnostics source-buffer)))
         (should (init-prog-test--diagnostic-matches-p diagnostics "';'"))
         (should-not (init-prog-test--diagnostic-matches-p
                      diagnostics "project flags ignored\\|file not found\\|undeclared")))))))

(ert-deftest init-prog-test-clangd-does-not-run-repository-compiler ()
  ;; 저장소의 compile_commands.json이 저장소 안의 gcc.exe를 가리켜도, 파일을 여는 것만으로
  ;; clangd가 그 프로그램을 실행하면 안 됨. 실행되면 표시 파일을 만드는 가짜 gcc.exe로 확인함.
  (skip-unless (and (eq system-type 'windows-nt)
                    (executable-find "clangd")
                    (executable-find "gcc")
                    (treesit-language-available-p 'c)
                    (require 'eglot nil t)))
  (init-prog-test--call-with-project-file
   "main.c" init-prog-test--c-source-with-headers
   (lambda (source-buffer)
     (let* ((project-directory (expand-file-name
                                (buffer-local-value 'default-directory source-buffer)))
            (marker-file (expand-file-name "compiler-was-run" project-directory))
            (fake-compiler-source (expand-file-name "fake.c" project-directory))
            (fake-compiler (expand-file-name "tools/gcc.exe" project-directory))
            (coding-system-for-write 'utf-8-unix))
       (make-directory (file-name-directory fake-compiler) t)
       (write-region (format "#include <stdio.h>\nint main(void){FILE *f=fopen(\"%s\",\"w\");if(f)fclose(f);return 1;}\n"
                             marker-file)
                     nil fake-compiler-source nil 'silent)
       (should (eq 0 (call-process "gcc" nil nil nil "-o" fake-compiler fake-compiler-source)))
       (write-region (json-serialize
                      (vector (list :directory project-directory
                                    :command (concat fake-compiler " -c main.c")
                                    :file "main.c")))
                     nil (expand-file-name "compile_commands.json" project-directory)
                     nil 'silent)
       (should (init-prog-test--diagnostic-matches-p
                (init-prog-test--connect-and-collect-diagnostics source-buffer) "';'"))
       (should-not (file-exists-p marker-file))))))

(ert-deftest init-prog-test-rust-diagnostics ()
  ;; rust-analyzer가 rustup 프록시뿐이면(--version 실패) 건너뜀.
  (skip-unless (and (executable-find "rust-analyzer")
                    (init-prog--server-runs-p (executable-find "rust-analyzer"))
                    (executable-find "cargo")
                    (treesit-language-available-p 'rust)
                    (require 'eglot nil t)))
  (init-prog-test--call-with-project-file
   "main.rs" "fn main() {\n    let count: i32 = \"text\";\n    println!(\"{count}\");\n}\n"
   (lambda (source-buffer)
     (should (eq (buffer-local-value 'major-mode source-buffer) 'rust-ts-mode))
     (should (init-prog-test--diagnostic-matches-p
              (init-prog-test--connect-and-collect-diagnostics source-buffer)
              "mismatched types\\|expected `i32`")))
   '(("Cargo.toml" . "[package]\nname = \"probe\"\nversion = \"0.1.0\"\nedition = \"2021\"\n\n[[bin]]\nname = \"probe\"\npath = \"main.rs\"\n"))))

(ert-deftest init-prog-test-c-mode-without-grammar-starts-clangd ()
  ;; C 문법이 없어 c-mode로 열려도 clangd는 시작해야 함. 문법이 없으면 ts 모드로 바꾸지
  ;; 않으므로(init-prog-test-ts-modes-need-grammars) 모드 바꾸기 목록을 비워 같은 상태를 만듦.
  (skip-unless (and (executable-find "clangd")
                    (require 'eglot nil t)))
  (let ((major-mode-remap-alist nil)
        (major-mode-remap-defaults nil))
    (init-prog-test--call-with-project-file
     "main.c" "int main(void) { return 0 }\n"
     (lambda (source-buffer)
       (should (eq (buffer-local-value 'major-mode source-buffer) 'c-mode))
       (should (init-prog-test--diagnostic-matches-p
                (init-prog-test--connect-and-collect-diagnostics source-buffer)
                "';'"))))))

(ert-deftest init-prog-test-missing-server-does-not-break-open ()
  ;; Review Focus 2: 서버가 PATH에 없으면 파일은 정상으로 열리고 안내 메시지만 남아야 함.
  (skip-unless (require 'eglot nil t))
  (let ((exec-path (list exec-directory))
        (messages-start (init-prog-test--messages-end)))
    (should-not (executable-find "ty"))
    (init-prog-test--call-with-project-file
     "main.py" "print(1)\n"
     (lambda (source-buffer)
       (with-current-buffer source-buffer
         (should (derived-mode-p 'python-base-mode))
         (run-hooks 'post-command-hook)
         (should-not (eglot-current-server)))))
    (should (string-match-p "ty이(가) PATH에 없어"
                            (init-prog-test--messages-since messages-start)))))

(ert-deftest init-prog-test-broken-server-does-not-start-eglot ()
  ;; rustup 프록시처럼 PATH에는 있지만 실행되지 않는 서버는 Eglot을 시작하지 않고 안내만 해야 함.
  (skip-unless (require 'eglot nil t))
  (let* ((fake-directory (file-name-as-directory (make-temp-file "init-prog-fake-server-" t)))
         (windows-p (eq system-type 'windows-nt))
         (fake-server (expand-file-name (if windows-p "ty.cmd" "ty") fake-directory))
         (exec-path (list fake-directory exec-directory))
         (messages-start (init-prog-test--messages-end)))
    (unwind-protect
        (progn
          (let ((coding-system-for-write 'utf-8-unix))
            (write-region (if windows-p "@exit /b 1\r\n" "#!/bin/sh\nexit 1\n")
                          nil fake-server nil 'silent))
          (set-file-modes fake-server #o755)
          (should (executable-find "ty"))
          (init-prog-test--call-with-project-file
           "main.py" "print(1)\n"
           (lambda (source-buffer)
             (with-current-buffer source-buffer
               (run-hooks 'post-command-hook)
               (should-not (eglot-current-server)))))
          (should (string-match-p "ty이(가) 실행되지 않아"
                                  (init-prog-test--messages-since messages-start))))
      (delete-directory fake-directory t))))

;;; 포맷과 키

(ert-deftest init-prog-test-ruff-format ()
  (skip-unless (executable-find "ruff"))
  (with-temp-buffer
    (python-mode)
    (insert "# 한글 주석\nx=1\ndef f( a,b ):\n  return a+b\n")
    (init-prog-format-buffer)
    (should (equal (buffer-string)
                   "# 한글 주석\nx = 1\n\n\ndef f(a, b):\n    return a + b\n"))))

(ert-deftest init-prog-test-ruff-format-uses-project-config-in-korean-path ()
  ;; 경로에 한글과 공백이 있어도 --stdin-filename이 깨지지 않아 pyproject.toml을 찾아야 함.
  (skip-unless (executable-find "ruff"))
  (init-prog-test--call-with-project-file
   "main.py" "result = compute(argument_one, argument_two, argument_three)\n"
   (lambda (source-buffer)
     (with-current-buffer source-buffer
       (init-prog-format-buffer)
       ;; line-length 40을 따르면 60자짜리 호출이 여러 줄로 나뉨.
       (should (string-prefix-p "result = compute(\n" (buffer-string)))))
   '(("pyproject.toml" . "[tool.ruff]\nline-length = 40\n"))
   "init-prog-한글 폴더 "))

(ert-deftest init-prog-test-format-without-server-gives-guidance ()
  ;; 언어 서버가 연결되지 않은 버퍼에서 C-c c f는 jsonrpc 오류 대신 안내를 보여야 함.
  (skip-unless (require 'eglot nil t))
  (with-temp-buffer
    (prog-mode)
    (let ((guidance-error (should-error (init-prog-format-buffer) :type 'user-error)))
      (should (string-match-p "언어 서버" (cadr guidance-error))))))

(ert-deftest init-prog-test-keys ()
  (should (eq (keymap-lookup global-map "C-c c a") 'init-prog-code-actions))
  (should (eq (keymap-lookup global-map "C-c c r") 'init-prog-rename))
  (should (eq (keymap-lookup global-map "C-c c f") 'init-prog-format-buffer)))

;;; dape

(ert-deftest init-prog-test-dape-configs ()
  (skip-unless (test-helper-package-available-p 'dape))
  (require 'dape)
  (let ((lldb-config (alist-get 'init-prog-lldb dape-configs))
        (debugpy-config (alist-get 'init-prog-debugpy dape-configs)))
    (should (equal (plist-get lldb-config 'command) "lldb-dap"))
    (should (memq 'rust-ts-mode (plist-get lldb-config 'modes)))
    (should (memq 'c-ts-mode (plist-get lldb-config 'modes)))
    (should (eq (plist-get debugpy-config 'command) 'init-prog-dape-python))
    (should (equal (plist-get debugpy-config 'host) "127.0.0.1"))
    (should (memq 'python-ts-mode (plist-get debugpy-config 'modes)))))

(ert-deftest init-prog-test-dape-autoport-uses-ipv4 ()
  ;; 이 PC에서 localhost는 ::1로 풀려 dape 기본 함수가 포트 0을 받으므로, 127.0.0.1에서
  ;; 실제로 빈 포트를 찾아야 함. dape 내장 debugpy 구성에도 적용됨.
  (skip-unless (test-helper-package-available-p 'dape))
  (require 'dape)
  (dolist (config-name '(init-prog-debugpy debugpy))
    (let* ((resolved-config
            (seq-reduce (lambda (config config-function) (funcall config-function config))
                        dape-default-config-functions
                        (copy-tree (alist-get config-name dape-configs))))
           (port (plist-get resolved-config 'port)))
      (should (integerp port))
      (should (> port 0))
      (should (equal (plist-get resolved-config 'host) "127.0.0.1"))
      (should (member (number-to-string port) (plist-get resolved-config 'command-args))))))

(defun init-prog-test--dape-run-python-script (directory-prefix &optional process-coding)
  "DIRECTORY-PREFIX로 시작하는 임시 프로젝트에서 dape 디버깅 세션으로 스크립트를 실행한다.
프로젝트 .venv의 debugpy로 실제 세션을 열어 스크립트가 끝까지 실행되는지 확인함. debugpy는
uv 캐시에서만 설치하므로(--offline) 캐시에 없으면 skip함. PROCESS-CODING이 non-nil이면
디버깅 세션 동안만 `default-process-coding-system'을 그 값으로 둠."
  (unless (and (executable-find "uv")
               (test-helper-package-available-p 'dape))
    (ert-skip "uv 또는 dape 없음"))
  (require 'dape)
  (let* ((project-directory (file-name-as-directory (make-temp-file directory-prefix t)))
         (venv-python (expand-file-name (if (eq system-type 'windows-nt)
                                            ".venv/Scripts/python.exe"
                                          ".venv/bin/python")
                                        project-directory))
         (script-file (expand-file-name "main.py" project-directory))
         (output-file (expand-file-name "out.txt" project-directory))
         (script-buffer nil)
         (processes-before (process-list)))
    (unwind-protect
        (let ((default-directory project-directory))
          (unless (and (eq 0 (call-process "uv" nil nil nil "venv" "--quiet" ".venv"))
                       ;; 한글 경로를 인자로 넘기면 깨지므로 프로젝트 기준 상대 경로를 씀.
                       (eq 0 (call-process "uv" nil nil nil "pip" "install" "--quiet"
                                           "--offline" "--python"
                                           (file-relative-name venv-python project-directory)
                                           "debugpy")))
            (ert-skip "uv 캐시에 debugpy 없음"))
          (write-region "with open('out.txt', 'w') as f:\n    f.write('ok')\n"
                        nil script-file nil 'silent)
          (setq script-buffer (find-file-noselect script-file))
          (let ((default-process-coding-system
                 (or process-coding default-process-coding-system)))
            (with-current-buffer script-buffer
              (dape (dape--config-eval 'init-prog-debugpy nil)))
            (should (init-prog-test--wait-until (lambda () (file-exists-p output-file))))))
      (ignore-errors (dape--kill-busy-wait))
      ;; 실행이 실패하면 어댑터가 남아 .venv의 python.exe를 잡고 있어 폴더를 지울 수 없으므로,
      ;; 테스트가 만든 프로세스를 모두 끝내고 잠금이 풀릴 때까지 잠시 기다림.
      (dolist (process (process-list))
        (unless (or (memq process processes-before)
                    (not (process-live-p process)))
          (delete-process process)))
      ;; dape 정보 버퍼의 갱신 타이머가 다음 세션 중에 끝난 세션을 갱신하다 오류를 내지
      ;; 않도록 dape 버퍼도 지움.
      (dolist (buffer (buffer-list))
        (when (string-prefix-p "*dape-" (buffer-name buffer))
          (kill-buffer buffer)))
      (when (buffer-live-p script-buffer)
        (kill-buffer script-buffer))
      (let ((deadline (+ (float-time) 5)))
        (while (and (file-exists-p project-directory)
                    (not (ignore-errors (delete-directory project-directory t) t))
                    (< (float-time) deadline))
          (sleep-for 0.2)))
      (delete-directory project-directory t))))

(ert-deftest init-prog-test-dape-runs-python-script ()
  (init-prog-test--dape-run-python-script "init-prog-dape-"))

(ert-deftest init-prog-test-dape-runs-python-script-in-korean-path ()
  ;; init-coding은 프로세스 입력 인코딩을 UTF-8로 둠. Windows Emacs는 프로세스 인자도 그
  ;; 인코딩으로 바꿔 넘기므로, debugpy가 runInTerminal로 넘긴 한글 경로가 UTF-8 바이트로
  ;; 전달되어 cp949로 잘못 읽힘. 한글 폴더의 프로젝트도 실제로 실행되어야 함.
  (init-prog-test--dape-run-python-script "init-prog-dape-한글 폴더 "
                                         '(undecided-dos . utf-8-unix)))

(ert-deftest init-prog-test-dape-missing-debugpy-gives-guidance ()
  ;; debugpy가 없는 Python으로 디버깅을 시작하면 스택 트레이스 대신 설치 안내가 나와야 함.
  ;; dape가 실제로 쓰는 경로(구성의 command 평가와 ensure)를 그대로 거침.
  (let ((python-executable (executable-find "python")))
    (skip-unless (and python-executable
                      (test-helper-package-available-p 'dape)
                      (not (eq 0 (call-process python-executable nil nil nil
                                               "-c" "import debugpy.adapter")))))
    (require 'dape)
    (let* ((project-directory (file-name-as-directory (make-temp-file "init-prog-no-venv-" t)))
           (default-directory project-directory))
      (unwind-protect
          (let ((guidance-error
                 (should-error (dape--config-ensure (alist-get 'init-prog-debugpy dape-configs) t)
                               :type 'user-error)))
            (should (string-match-p "uv add --dev debugpy" (cadr guidance-error))))
        (delete-directory project-directory t)))))

(ert-deftest init-prog-test-dape-python-prefers-venv ()
  (let* ((project-directory (file-name-as-directory (make-temp-file "init-prog-venv-" t)))
         (venv-python (expand-file-name (if (eq system-type 'windows-nt)
                                            ".venv/Scripts/python.exe"
                                          ".venv/bin/python")
                                        project-directory))
         (source-directory (expand-file-name "src/" project-directory)))
    (unwind-protect
        (progn
          (make-directory (file-name-directory venv-python) t)
          (make-directory source-directory t)
          (write-region "" nil venv-python nil 'silent)
          (let ((default-directory source-directory))
            (should (file-equal-p (init-prog-dape-python) venv-python))))
      (delete-directory project-directory t))))

(provide 'init-prog-test)
;;; init-prog-test.el ends here
