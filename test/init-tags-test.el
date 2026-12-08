;;; init-tags-test.el --- init-tags 모듈 테스트 -*- lexical-binding: t; coding: utf-8; -*-

;; 가짜 백엔드 두 개로 Eglot → citre 이어 찾기를 확인하고, ctags·citre가 있으면 실제
;; tags 파일로 정의를 찾는지도 확인함.

(require 'ert)
(require 'cl-lib)
(load (expand-file-name "test-helper.el"
                        (file-name-directory (or load-file-name buffer-file-name)))
      nil t)

(test-helper-initialize-packages)

(require 'xref)
(require 'use-package)

;; 낡은 .elc 대신 수정한 .el을 로드하고, 로드할 때 패키지를 설치하지 않음.
(let ((load-prefer-newer t)
      (use-package-ensure-function #'ignore))
  (require 'init-tags))

;;; 가짜 백엔드

(defvar init-tags-test--eglot-results nil
  "가짜 Eglot 백엔드가 돌려줄 plist. :definitions, :references.")
(defvar init-tags-test--citre-results nil
  "가짜 citre 백엔드가 돌려줄 plist. 값이 `error'이면 오류를 냄.")
(defvar init-tags-test--citre-identifiers nil
  "가짜 citre 백엔드가 받은 식별자 목록.")

(defun init-tags-test--citre-result (key identifier)
  "가짜 citre 결과 KEY를 반환하고 IDENTIFIER를 기록한다."
  (push identifier init-tags-test--citre-identifiers)
  (let ((result (plist-get init-tags-test--citre-results key)))
    (if (eq result 'error) (error "tags 파일 없음") result)))

(cl-defmethod xref-backend-identifier-at-point ((_backend (eql 'init-tags-test-eglot)))
  "eglot-id")
(cl-defmethod xref-backend-definitions ((_backend (eql 'init-tags-test-eglot)) _identifier)
  (plist-get init-tags-test--eglot-results :definitions))
(cl-defmethod xref-backend-references ((_backend (eql 'init-tags-test-eglot)) _identifier)
  (plist-get init-tags-test--eglot-results :references))

(cl-defmethod xref-backend-identifier-at-point ((_backend (eql 'init-tags-test-citre)))
  "citre-id")
(cl-defmethod xref-backend-definitions ((_backend (eql 'init-tags-test-citre)) identifier)
  (init-tags-test--citre-result :definitions identifier))
(cl-defmethod xref-backend-references ((_backend (eql 'init-tags-test-citre)) identifier)
  (init-tags-test--citre-result :references identifier))

(defmacro init-tags-test--with-backends (primary eglot-results citre-results &rest body)
  "PRIMARY(nil이면 Eglot 없음)와 가짜 결과로 바꿔 끼우고 BODY를 실행한다."
  (declare (indent 3))
  `(let ((init-tags-test--eglot-results ,eglot-results)
         (init-tags-test--citre-results ,citre-results)
         (init-tags-test--citre-identifiers nil))
     (cl-letf (((symbol-function 'init-tags--primary-backend)
                (lambda () ,primary))
               ((symbol-function 'init-tags--fallback-backend)
                (lambda () 'init-tags-test-citre)))
       (with-temp-buffer
         (insert "int foo;")
         (goto-char 6)
         ,@body))))

(defun init-tags-test--find (method)
  "점에서 init-tags 식별자를 구해 METHOD 결과를 반환한다."
  (funcall method 'init-tags (xref-backend-identifier-at-point 'init-tags)))

;;; 이어 찾기

(ert-deftest init-tags-test-primary-wins ()
  (init-tags-test--with-backends 'init-tags-test-eglot
      '(:definitions (eglot-def) :references (eglot-ref))
      '(:definitions (citre-def) :references (citre-ref))
    (should (equal '(eglot-def) (init-tags-test--find #'xref-backend-definitions)))
    (should (equal '(eglot-ref) (init-tags-test--find #'xref-backend-references)))
    (should-not init-tags-test--citre-identifiers)))

(ert-deftest init-tags-test-fallback-when-empty ()
  (init-tags-test--with-backends 'init-tags-test-eglot
      '(:definitions nil :references nil)
      '(:definitions (citre-def) :references (citre-ref))
    (should (equal '(citre-def) (init-tags-test--find #'xref-backend-definitions)))
    (should (equal '(citre-ref) (init-tags-test--find #'xref-backend-references)))
    ;; Eglot 식별자를 넘기지 않고 citre가 점에서 다시 구한 식별자를 씀.
    (should (equal '("citre-id" "citre-id")
                   (mapcar #'substring-no-properties init-tags-test--citre-identifiers)))))

(ert-deftest init-tags-test-fallback-without-eglot ()
  (init-tags-test--with-backends nil
      nil
      '(:definitions (citre-def) :references (citre-ref))
    (should (equal "citre-id"
                   (substring-no-properties
                    (xref-backend-identifier-at-point 'init-tags))))
    (should (equal '(citre-def) (init-tags-test--find #'xref-backend-definitions)))
    (should (equal '(citre-ref) (init-tags-test--find #'xref-backend-references)))))

(ert-deftest init-tags-test-fallback-typed-identifier ()
  ;; 직접 입력한 이름(점과 무관)은 그 이름 그대로 citre에 넘김.
  (init-tags-test--with-backends 'init-tags-test-eglot
      nil
      '(:definitions (citre-def))
    (should (equal '(citre-def) (xref-backend-definitions 'init-tags "bar")))
    (should (equal '("bar") init-tags-test--citre-identifiers))))

(ert-deftest init-tags-test-fallback-error-is-empty ()
  (init-tags-test--with-backends 'init-tags-test-eglot
      nil
      '(:definitions error :references error)
    (should-not (init-tags-test--find #'xref-backend-definitions))
    (should-not (init-tags-test--find #'xref-backend-references))))

;;; 백엔드 순서

(defun init-tags-test--c-mode ()
  "문법이 있으면 `c-ts-mode', 없으면 `c-mode'를 켠다."
  (if (and (fboundp 'treesit-language-available-p)
           (treesit-language-available-p 'c))
      (c-ts-mode)
    (c-mode)))

(ert-deftest init-tags-test-backend-first ()
  (with-temp-buffer
    (init-tags-test--c-mode)
    (should (eq 'init-tags (xref-find-backend)))))

(ert-deftest init-tags-test-backend-first-after-eglot ()
  ;; Eglot이 자기 백엔드를 맨 앞에 넣은 뒤에도 init-tags가 맨 앞이어야 함.
  (with-temp-buffer
    (c-mode)
    (add-hook 'xref-backend-functions #'ignore nil t)
    (run-hooks 'eglot-managed-mode-hook)
    (should (eq 'init-tags-xref-backend (car xref-backend-functions)))
    (should (eq 'init-tags (xref-find-backend)))))

(ert-deftest init-tags-test-other-modes-untouched ()
  (with-temp-buffer
    (emacs-lisp-mode)
    (should-not (init-tags-xref-backend))))

;;; 실제 ctags

(ert-deftest init-tags-test-real-ctags ()
  (skip-unless (and (executable-find "ctags") (executable-find "readtags")
                    (locate-library "citre")))
  (let* ((project-directory (file-name-as-directory (make-temp-file "init-tags-test-" t)))
         (caller-buffer nil))
    (unwind-protect
        (let ((coding-system-for-write 'utf-8-unix))
          (write-region "int foo(void)\n{\n  return 1;\n}\n" nil
                        (expand-file-name "a.c" project-directory) nil 'silent)
          (write-region "int foo(void);\n\nint bar(void)\n{\n  return foo();\n}\n" nil
                        (expand-file-name "b.c" project-directory) nil 'silent)
          (let ((default-directory project-directory))
            (should (eq 0 (call-process "ctags" nil nil nil "-R"))))
          (setq caller-buffer (find-file-noselect
                               (expand-file-name "b.c" project-directory)))
          (with-current-buffer caller-buffer
            (goto-char (point-min))
            (search-forward "return foo")
            (backward-char 1)
            (should-not (init-tags--primary-backend))
            (let* ((identifier (xref-backend-identifier-at-point 'init-tags))
                   (definitions (xref-backend-definitions 'init-tags identifier))
                   (files (mapcar (lambda (item)
                                    (file-name-nondirectory
                                     (xref-location-group (xref-item-location item))))
                                  definitions)))
              (should (member "a.c" files)))))
      (when (buffer-live-p caller-buffer)
        (kill-buffer caller-buffer))
      (delete-directory project-directory t))))

(declare-function eglot-current-server "eglot" ())
(declare-function eglot-shutdown "eglot" (server &optional timeout preserve-buffers))

(ert-deftest init-tags-test-real-eglot-falls-back-to-ctags ()
  ;; clangd는 다른 파일에 정의된(선언 없는) 전역 변수를 찾지 못하므로 citre로 이어져야 함.
  (skip-unless (and (executable-find "clangd") (executable-find "ctags")
                    (executable-find "readtags") (locate-library "citre")
                    (locate-library "eglot")))
  (require 'eglot)
  (let* ((project-directory (file-name-as-directory (make-temp-file "init-tags-test-" t)))
         (caller-buffer nil))
    (unwind-protect
        (let ((coding-system-for-write 'utf-8-unix))
          (write-region "int qux = 2;\n" nil
                        (expand-file-name "a.c" project-directory) nil 'silent)
          (write-region "int bar(void)\n{\n  return qux;\n}\n" nil
                        (expand-file-name "b.c" project-directory) nil 'silent)
          (let ((default-directory project-directory))
            (should (eq 0 (call-process "ctags" nil nil nil "-R"))))
          (setq caller-buffer (find-file-noselect
                               (expand-file-name "b.c" project-directory)))
          (with-current-buffer caller-buffer
            (eglot-ensure)
            ;; eglot-ensure는 명령이 끝날 때 연결하므로 batch에서 직접 실행함.
            (run-hooks 'post-command-hook)
            (let ((deadline (+ (float-time) 30)))
              (while (and (not (eglot-current-server)) (< (float-time) deadline))
                (accept-process-output nil 0.2)))
            (should (eq 'eglot (init-tags--primary-backend)))
            (goto-char (point-min))
            (search-forward "return qu")
            (should-not (xref-backend-definitions
                         'eglot (xref-backend-identifier-at-point 'eglot)))
            (let* ((definitions (xref-backend-definitions
                                 'init-tags (xref-backend-identifier-at-point 'init-tags)))
                   (files (mapcar (lambda (item)
                                    (file-name-nondirectory
                                     (xref-location-group (xref-item-location item))))
                                  definitions)))
              (should (member "a.c" files)))))
      (when (buffer-live-p caller-buffer)
        (with-current-buffer caller-buffer
          (let ((server (eglot-current-server)))
            (when server (ignore-errors (eglot-shutdown server)))))
        (kill-buffer caller-buffer))
      (delete-directory project-directory t))))

(provide 'init-tags-test)
;;; init-tags-test.el ends here
