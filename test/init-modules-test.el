;;; -*- lexical-binding: t; coding: utf-8; -*-

(require 'ert)

(let* ((test-directory (file-name-directory (or load-file-name buffer-file-name)))
       (user-lisp-directory-path
        (expand-file-name "user-lisp" (file-name-directory
                                       (directory-file-name test-directory)))))
  (add-to-list 'load-path user-lisp-directory-path))

(require 'init-modules)

(ert-deftest init-modules-test-loads-existing-and-reports-missing ()
  (let ((warning-buffer-name "*Warnings*"))
    (when (get-buffer warning-buffer-name)
      (kill-buffer warning-buffer-name))
    (let ((missing-modules
           (init-modules-load '(init-env init-modules-test-nonexistent-module))))
      (should (featurep 'init-env))
      (should (equal missing-modules '(init-modules-test-nonexistent-module)))
      (should (get-buffer warning-buffer-name))
      (should (string-match-p "모듈 없음: init-modules-test-nonexistent-module"
                              (with-current-buffer warning-buffer-name
                                (buffer-string)))))))

(ert-deftest init-modules-test-broken-module-does-not-stop-others ()
  ;; 한 모듈의 오류 때문에 나머지 모듈과 Jira 설정까지 로드되지 않는 일을 막음.
  (let ((temporary-module-directory (make-temp-file "init-modules-test-" t)))
    (unwind-protect
        (let ((load-path (cons temporary-module-directory load-path)))
          (with-temp-file (expand-file-name "init-modules-test-broken.el"
                                            temporary-module-directory)
            (insert ";;; -*- lexical-binding: t; -*-\n"
                    "(error \"intentional failure\")\n"
                    "(provide 'init-modules-test-broken)\n"))
          (when (get-buffer "*Warnings*")
            (kill-buffer "*Warnings*"))
          (let ((failed-modules
                 (init-modules-load '(init-modules-test-broken init-env))))
            (should (equal failed-modules '(init-modules-test-broken)))
            (should (featurep 'init-env))
            (should (string-match-p "모듈 로드 실패: init-modules-test-broken"
                                    (with-current-buffer "*Warnings*"
                                      (buffer-string))))))
      (delete-directory temporary-module-directory t))))

(ert-deftest init-modules-test-feature-module-list ()
  (should (equal init-feature-modules
                 '(init-font init-input init-editing init-completion init-recent init-git init-prog init-tags init-shell init-org init-llm init-agent))))

(provide 'init-modules-test)
