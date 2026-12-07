;;; -*- lexical-binding: t; coding: utf-8; -*-

(require 'ert)
(load (expand-file-name "test-helper.el"
                        (file-name-directory (or load-file-name buffer-file-name)))
      nil t)

(ert-deftest test-helper-test-project-root ()
  (should (file-exists-p (expand-file-name "init.el" test-helper-project-root))))

(ert-deftest test-helper-test-initialize-uses-repository-elpa ()
  (test-helper-initialize-packages)
  (should (file-equal-p package-user-dir
                        (expand-file-name "elpa" test-helper-project-root))))

(ert-deftest test-helper-test-package-availability ()
  ;; jira는 init.el이 설치하는 패키지이므로 elpa/가 있으면 찾을 수 있어야 함.
  (skip-unless (file-directory-p (expand-file-name "elpa" test-helper-project-root)))
  (should (test-helper-package-available-p 'jira))
  (should-not (test-helper-package-available-p 'test-helper-nonexistent-package)))

(provide 'test-helper-test)
