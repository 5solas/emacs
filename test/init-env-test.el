;;; -*- lexical-binding: t; coding: utf-8; -*-

(require 'ert)

(let* ((test-directory (file-name-directory (or load-file-name buffer-file-name)))
       (user-lisp-directory-path
        (expand-file-name "user-lisp" (file-name-directory
                                       (directory-file-name test-directory)))))
  (when (file-directory-p user-lisp-directory-path)
    (add-to-list 'load-path user-lisp-directory-path)))

(require 'init-env)

(defun init-env-test--call-with-fake-executable (tool-name callback-function)
  "TOOL-NAME 실행 파일 하나만 있는 임시 디렉터리를 exec-path로 두고 CALLBACK-FUNCTION을 호출한다."
  (let ((temporary-bin-directory (make-temp-file "init-env-test-bin-" t)))
    (unwind-protect
        (let ((fake-executable
               (expand-file-name (if (eq system-type 'windows-nt)
                                     (concat tool-name ".exe")
                                   tool-name)
                                 temporary-bin-directory)))
          (with-temp-file fake-executable)
          (set-file-modes fake-executable #o755)
          (let ((exec-path (list temporary-bin-directory)))
            (funcall callback-function)))
      (delete-directory temporary-bin-directory t))))

(ert-deftest init-env-test-report-contains-all-checks ()
  (let ((environment-report (init-env-report)))
    (dolist (report-key '(:native-comp :modules :treesit :sqlite :missing-tools))
      (should (plist-member environment-report report-key)))))

(ert-deftest init-env-test-module-support-follows-module-file-suffix ()
  ;; (featurep 'modules)는 모듈 지원 빌드에서도 nil이므로 module-file-suffix로 판단해야 함.
  (let ((module-file-suffix ".dll"))
    (should (plist-get (init-env-report) :modules)))
  (let ((module-file-suffix nil))
    (should-not (plist-get (init-env-report) :modules))))

(ert-deftest init-env-test-reports-only-missing-tools ()
  (init-env-test--call-with-fake-executable
   "init-env-present-tool"
   (lambda ()
     (let ((init-env-required-tools
            '("init-env-present-tool" "init-env-absent-tool")))
       (should (equal (init-env-missing-tools) '("init-env-absent-tool")))
       (should (equal (plist-get (init-env-report) :missing-tools)
                      '("init-env-absent-tool")))))))

(ert-deftest init-env-test-format-report ()
  (let ((formatted-report
         (init-env-format-report
          '(:native-comp nil :modules t :treesit t :sqlite t
            :missing-tools ("ctags" "fd")))))
    (should (string-match-p "native-comp=MISSING" formatted-report))
    (should (string-match-p "modules=OK" formatted-report))
    (should (string-match-p "treesit=OK" formatted-report))
    (should (string-match-p "sqlite=OK" formatted-report))
    (should (string-match-p "missing tools: ctags, fd" formatted-report)))
  (should (string-match-p "missing tools: none"
                          (init-env-format-report
                           '(:native-comp t :modules t :treesit t :sqlite t
                             :missing-tools nil)))))

(provide 'init-env-test)
