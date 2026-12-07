;;; -*- lexical-binding: t; coding: utf-8; -*-

(require 'ert)
(require 'cl-lib)

(defconst early-init-test--file
  (expand-file-name
   "early-init.el"
   (file-name-directory
    (directory-file-name
     (file-name-directory (or load-file-name buffer-file-name))))))

(defvar package-quickstart)

(defconst early-init-test--fake-handler
  (cons "\\.early-init-test-never-matches\\'" #'ignore)
  "시작 전 상태를 흉내 내기 위한 파일 핸들러 항목.")

(defun early-init-test--call-with-isolated-startup (callback-function)
  "전역 시작 상태를 동적으로 격리한 채 early-init.el을 로드하고 CALLBACK-FUNCTION을 호출한다."
  (let* ((w32-symbols (cl-remove-if-not #'boundp '(w32-pipe-buffer-size)))
         (w32-values (mapcar #'symbol-value w32-symbols)))
    (cl-progv w32-symbols w32-values
      (let ((gc-cons-threshold 800000)
            (file-name-handler-alist (list early-init-test--fake-handler))
            (package-enable-at-startup t)
            (package-quickstart nil)
            (read-process-output-max 65536)
            (load-prefer-newer nil)
            (inhibit-compacting-font-caches nil)
            (after-init-hook nil)
            (emacs-startup-hook nil))
        (load early-init-test--file nil t)
        (funcall callback-function)))))

(ert-deftest early-init-test-suspends-gc-and-file-handlers-during-startup ()
  (early-init-test--call-with-isolated-startup
   (lambda ()
     (should (= gc-cons-threshold most-positive-fixnum))
     (should (null file-name-handler-alist)))))

(ert-deftest early-init-test-disables-automatic-package-activation ()
  ;; init.el이 package-initialize를 직접 호출하므로 시작 시 중복 활성화를 막아야 함.
  (early-init-test--call-with-isolated-startup
   (lambda ()
     (should (null package-enable-at-startup)))))

(ert-deftest early-init-test-enables-package-quickstart ()
  ;; ELPA의 Org·Eglot처럼 내장 패키지를 대체하는 패키지는 활성화할 때마다 이미 로드된
  ;; 파일을 모두 검사하므로(Windows에서 Org 하나에 약 2초) quickstart로 이를 건너뜀.
  (early-init-test--call-with-isolated-startup
   (lambda ()
     (should (eq package-quickstart t)))))

(ert-deftest early-init-test-restores-file-handlers-before-command-line-files ()
  ;; after-init-hook은 명령줄 파일(예: emacs secrets.gpg)을 열기 전에 실행되므로
  ;; 여기서 복원해야 .gpg 같은 핸들러 의존 파일이 정상적으로 열림.
  (early-init-test--call-with-isolated-startup
   (lambda ()
     (let ((handler-added-during-init (cons "\\.added-during-init\\'" #'ignore)))
       (push handler-added-during-init file-name-handler-alist)
       (run-hooks 'after-init-hook)
       (should (member early-init-test--fake-handler file-name-handler-alist))
       (should (member handler-added-during-init file-name-handler-alist))
       (should (= (length file-name-handler-alist) 2))))))

(ert-deftest early-init-test-restores-gc-threshold-after-startup ()
  (early-init-test--call-with-isolated-startup
   (lambda ()
     (run-hooks 'emacs-startup-hook)
     (should (= gc-cons-threshold (* 32 1024 1024))))))

(ert-deftest early-init-test-sets-runtime-process-and-load-options ()
  (early-init-test--call-with-isolated-startup
   (lambda ()
     ;; LSP 서버의 대용량 JSON 응답을 한 번에 읽도록 기본값(64 KB)보다 크게 잡음.
     (should (= read-process-output-max (* 1024 1024)))
     ;; user-lisp/의 .elc가 수정된 .el보다 오래되었을 때 낡은 코드를 로드하지 않도록 함.
     (should (eq load-prefer-newer t))
     (should (eq inhibit-compacting-font-caches t)))))

(ert-deftest early-init-test-enlarges-w32-pipe-buffer ()
  (skip-unless (eq system-type 'windows-nt))
  (early-init-test--call-with-isolated-startup
   (lambda ()
     (should (= w32-pipe-buffer-size (* 128 1024))))))

(provide 'early-init-test)
