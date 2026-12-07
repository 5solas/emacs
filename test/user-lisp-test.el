;;; -*- lexical-binding: t; coding: utf-8; -*-

(require 'ert)
(require 'bytecomp)

(defconst user-lisp-test--directory
  (expand-file-name
   "user-lisp"
   (file-name-directory
    (directory-file-name
     (file-name-directory (or load-file-name buffer-file-name)))))
  "Emacs 31이 시작 시 자동으로 byte-compile하는 설정 모듈 디렉터리.")

(defun user-lisp-test--source-files ()
  (when (file-directory-p user-lisp-test--directory)
    (directory-files user-lisp-test--directory t "\\`[^.].*\\.el\\'")))

(ert-deftest user-lisp-test-directory-contains-modules ()
  (should (file-directory-p user-lisp-test--directory))
  (should (member "emacs-jira-bridge.el"
                  (mapcar #'file-name-nondirectory (user-lisp-test--source-files)))))

(defconst user-lisp-test--elpa-upgraded-builtins
  '(xref eglot flymake jsonrpc project org)
  "모듈이 ELPA의 새 버전으로 바꿔 쓰는 내장 패키지.
Emacs 31은 패키지를 활성화하기 전에 user-lisp/를 컴파일하므로, 컴파일 중 이들을 로드하면
그 세션에는 내장 버전이 남아 나중에 ELPA 버전과 충돌함(예: Eglot을 켤 때 xref 오류).")

(defun user-lisp-test--compile-in-fresh-emacs (source-file output-directory)
  "SOURCE-FILE을 새 emacs -Q에서 컴파일하고 (종료코드 . 출력)을 반환한다.
Emacs 31이 시작할 때처럼 패키지는 활성화하지 않음. 패키지 아카이브를 비우고
package-user-dir를 저장소 elpa/로 두어, 컴파일 중 설치 시도가 있으면 네트워크나
다른 설정 폴더를 건드리지 않고 실패로 드러나게 함."
  (let ((form
         `(progn
            (setq package-user-dir
                  ,(expand-file-name "../elpa" user-lisp-test--directory)
                  package-archives nil
                  byte-compile-error-on-warn t
                  byte-compile-dest-file-function
                  (lambda (file)
                    (expand-file-name (concat (file-name-base file) ".elc")
                                      ,output-directory)))
            (let* ((upgraded-builtins ',user-lisp-test--elpa-upgraded-builtins)
                   (loaded-before (seq-filter #'featurep upgraded-builtins))
                   (compiled (byte-compile-file ,source-file))
                   (loaded-by-compile
                    (seq-difference (seq-filter #'featurep upgraded-builtins)
                                    loaded-before)))
              ;; use-package의 설치 실패 등은 컴파일 경고가 아니라 *Warnings*로 보고됨.
              (when (get-buffer "*Warnings*")
                (princ (with-current-buffer "*Warnings*" (buffer-string))))
              (when loaded-by-compile
                (princ (format "컴파일 중 내장 버전이 로드됨: %S\n" loaded-by-compile)))
              (kill-emacs (if (and compiled
                                   (not (get-buffer "*Warnings*"))
                                   (null loaded-by-compile))
                              0 1))))))
    (with-temp-buffer
      (let ((exit-code
             (call-process (expand-file-name invocation-name invocation-directory)
                           nil t nil "-Q" "--batch"
                           "-L" user-lisp-test--directory
                           "--eval" (prin1-to-string form))))
        (cons exit-code (buffer-string))))))

(ert-deftest user-lisp-test-modules-compile-without-warnings ()
  ;; Emacs 31은 시작할 때 user-lisp/를 byte-compile하므로, 경고(lexical-binding 누락,
  ;; obsolete 함수, 미선언 변수 등)를 여기서 실패로 잡아 시작 시 *Warnings* 오염을 막음.
  ;; 다른 테스트가 이미 불러온 패키지에 가려지지 않도록 모듈마다 새 프로세스에서 컴파일함.
  (let ((output-directory (make-temp-file "user-lisp-test-elc-" t))
        (failures nil))
    (unwind-protect
        (dolist (source-file (user-lisp-test--source-files))
          (let ((result (user-lisp-test--compile-in-fresh-emacs
                         source-file output-directory)))
            (unless (eq 0 (car result))
              (push (format "%s:
%s" (file-name-nondirectory source-file) (cdr result))
                    failures))))
      (delete-directory output-directory t))
    (should (equal (nreverse failures) nil))))

(provide 'user-lisp-test)
