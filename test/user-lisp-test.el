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

(ert-deftest user-lisp-test-modules-compile-without-warnings ()
  ;; Emacs 31은 시작할 때 user-lisp/를 byte-compile하므로, 경고(lexical-binding 누락,
  ;; obsolete 함수, 미선언 변수 등)를 여기서 실패로 잡아 시작 시 *Warnings* 오염을 막음.
  (let* ((output-directory (make-temp-file "user-lisp-test-elc-" t))
         (byte-compile-dest-file-function
          (lambda (source-file)
            (expand-file-name (concat (file-name-base source-file) ".elc")
                              output-directory)))
         (byte-compile-error-on-warn t)
         (load-path (cons user-lisp-test--directory load-path)))
    (unwind-protect
        (dolist (source-file (user-lisp-test--source-files))
          (should (eq t (byte-compile-file source-file))))
      (delete-directory output-directory t))))

(provide 'user-lisp-test)
