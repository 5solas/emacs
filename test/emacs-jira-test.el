;;; -*- lexical-binding: t; coding: utf-8; -*-

(require 'ert)
(require 'cl-lib)
(require 'org)
(require 'auth-source)

;; init.el 없이 단독 실행하거나 -L user-lisp 없이 로드할 때도 user-lisp/emacs-jira-bridge.el을 찾을 수 있도록 함.
(let* ((test-file-path (or load-file-name buffer-file-name))
       (test-directory (when test-file-path
                         (file-name-directory test-file-path)))
       (project-root-directory (when test-directory
                                 (file-name-directory
                                  (directory-file-name test-directory))))
       (lisp-directory (when project-root-directory
                         (expand-file-name "user-lisp" project-root-directory))))
  (when (and lisp-directory (file-directory-p lisp-directory))
    (add-to-list 'load-path lisp-directory)))

(require 'emacs-jira-bridge)

;; lexical-binding 환경에서 외부 패키지 변수를 let으로 동적 바인딩하여 테스트 격리를 보장함.
(defvar jira-base-url)
(defvar jira-api-version)
(defvar jira-token-is-personal-access-token)
(defvar jiralib-url)
(defvar jiralib-token)
(defvar org-jira-working-dir)

(defun emacs-jira-test--with-temporary-authinfo (authinfo-contents callback-function)
  (let ((temporary-auth-file
         (make-temp-file "emacs-jira-test-authinfo-" nil ".authinfo")))
    (unwind-protect
        (progn
          ;; Windows(cp949)와 Linux(utf-8) 간 임시 인증 파일 입출력 인코딩 차이를 제거함.
          (let ((coding-system-for-write 'utf-8)
                (coding-system-for-read 'utf-8))
            (with-temp-file temporary-auth-file
              (insert authinfo-contents)))
          ;; auth-source 캐시가 이전 테스트나 사용자 전역 인증 파일과 섞이지 않도록 차단함.
          (let ((auth-sources (list temporary-auth-file))
                (auth-source-do-cache nil)
                (coding-system-for-read 'utf-8))
            (auth-source-forget-all-cached)
            (funcall callback-function)))
      (auth-source-forget-all-cached)
      (when (file-exists-p temporary-auth-file)
        (delete-file temporary-auth-file)))))

(ert-deftest emacs-jira-test-normalize-and-machine-name ()
  (should (equal (emacs-jira-normalize-server-url "https://jira.company.com")
                 "https://jira.company.com"))
  (should (equal (emacs-jira-normalize-server-url "https://jira.company.com/")
                 "https://jira.company.com"))
  (should (equal (emacs-jira-normalize-server-url "https://jira.company.com///")
                 "https://jira.company.com"))
  (should (equal (emacs-jira-normalize-server-url "http://jira.internal.local/")
                 "http://jira.internal.local"))
  (should (equal (emacs-jira-normalize-server-url "https://company.com/jira/")
                 "https://company.com/jira"))
  (should (equal (emacs-jira-authinfo-machine-name "https://jira.company.com")
                 "jira.company.com"))
  (should (equal (emacs-jira-authinfo-machine-name "https://jira.company.com/")
                 "jira.company.com"))
  (should (equal (emacs-jira-authinfo-machine-name "https://jira.company.com///")
                 "jira.company.com"))
  (should (equal (emacs-jira-authinfo-machine-name "http://jira.internal.local/")
                 "jira.internal.local"))
  (should (equal (emacs-jira-authinfo-machine-name "https://company.com/jira/")
                 "company.com/jira")))

(ert-deftest emacs-jira-test-build-bearer-token-header ()
  (emacs-jira-test--with-temporary-authinfo
   "machine jira.company.com login token password test-pat-123\n"
   (lambda ()
     (let ((authorization-header
            (emacs-jira-build-bearer-token-header "https://jira.company.com/"))
           (captured-warnings nil)
           (missing-header nil))
       (should (equal authorization-header
                      '("Authorization" . "Bearer test-pat-123")))
       (cl-letf (((symbol-function 'display-warning)
                  (lambda (&rest warning-arguments)
                    (push warning-arguments captured-warnings))))
         (setq missing-header
               (emacs-jira-build-bearer-token-header "https://missing.company.com")))
       (should (null missing-header))))))

(ert-deftest emacs-jira-test-reload-credentials ()
  (emacs-jira-test--with-temporary-authinfo
   "machine jira.company.com login token password reload-pat-456\n"
   (lambda ()
     (let ((emacs-jira-server-url "https://jira.company.com/")
           (jira-base-url nil)
           (jira-api-version nil)
           (jira-token-is-personal-access-token nil)
           (jiralib-url nil)
           (jiralib-token nil))
       (let ((reload-succeeded (emacs-jira-reload-credentials)))
         (should (eq reload-succeeded t))
         (should (equal jira-base-url "https://jira.company.com"))
         (should (equal jira-api-version 2))
         (should (eq jira-token-is-personal-access-token t))
         (should (equal jiralib-url "https://jira.company.com"))
         (should (equal jiralib-token
                        '("Authorization" . "Bearer reload-pat-456")))))
     (let ((emacs-jira-server-url "https://missing.company.com")
           (jira-base-url nil)
           (jira-api-version nil)
           (jira-token-is-personal-access-token nil)
           (jiralib-url nil)
           (jiralib-token '("Authorization" . "Bearer stale-token"))
           (captured-warnings nil))
       (cl-letf (((symbol-function 'display-warning)
                  (lambda (&rest warning-arguments)
                    (push warning-arguments captured-warnings))))
         (let ((missing-reload-succeeded (emacs-jira-reload-credentials)))
           (should (null missing-reload-succeeded))
           (should (null jiralib-token))))))))

(ert-deftest emacs-jira-test-verify-configuration ()
  (let ((temporary-working-directory
         (make-temp-file "emacs-jira-test-working-directory-" t)))
    (unwind-protect
        (emacs-jira-test--with-temporary-authinfo
         "machine jira.company.com login token password verify-pat-789\n"
         (lambda ()
           (let ((org-jira-working-dir temporary-working-directory)
                 (captured-warnings nil))
             (cl-letf (((symbol-function 'display-warning)
                        (lambda (&rest warning-arguments)
                          (push warning-arguments captured-warnings))))
               (let* ((emacs-jira-server-url "https://jira.company.com/")
                      (valid-configuration-report (emacs-jira-verify-configuration)))
                 (should (plist-member valid-configuration-report :url-valid))
                 (should (plist-member valid-configuration-report :jira-installed))
                 (should (plist-member valid-configuration-report :org-jira-installed))
                 (should (plist-member valid-configuration-report :working-dir-writable))
                 (should (plist-member valid-configuration-report :token-found))
                 (should (plist-member valid-configuration-report :machine-name))
                 (should (plist-get valid-configuration-report :url-valid))
                 (should (plist-get valid-configuration-report :token-found))
                 (should (equal (plist-get valid-configuration-report :machine-name)
                                "jira.company.com")))
               (let* ((emacs-jira-server-url "https://missing.company.com")
                      (missing-token-report (emacs-jira-verify-configuration)))
                 (should (plist-get missing-token-report :url-valid))
                 (should-not (plist-get missing-token-report :token-found))
                 (should (equal (plist-get missing-token-report :machine-name)
                                "missing.company.com")))
               (let* ((emacs-jira-server-url "not-a-valid-url")
                      (invalid-configuration-report (emacs-jira-verify-configuration)))
                 (should (plist-member invalid-configuration-report :url-valid))
                 (should (plist-member invalid-configuration-report :token-found))
                 (should (plist-member invalid-configuration-report :machine-name))
                 (should-not (plist-get invalid-configuration-report :url-valid))
                 (should-not (plist-get invalid-configuration-report :token-found)))))))
      (when (file-directory-p temporary-working-directory)
        (delete-directory temporary-working-directory t)))))

(ert-deftest emacs-jira-test-extract-issue-key-org-mode ()
  (with-temp-buffer
    (insert "* Parent issue\n"
            ":PROPERTIES:\n"
            ":ID: DATA-101\n"
            ":END:\n"
            "** Child task without own key\n"
            "Child body text.\n"
            "* Second issue\n"
            ":PROPERTIES:\n"
            ":issue-key: CORE-77\n"
            ":END:\n"
            "Second body text.\n"
            "* Third heading for OPS-905 investigation\n"
            "Third body text.\n")
    (org-mode)
    (goto-char (point-min))
    (search-forward "** Child task")
    (should (equal (emacs-jira-extract-issue-key-at-point) "DATA-101"))
    (search-forward "* Second issue")
    (should (equal (emacs-jira-extract-issue-key-at-point) "CORE-77"))
    (search-forward "* Third heading")
    (should (equal (emacs-jira-extract-issue-key-at-point) "OPS-905"))))

(ert-deftest emacs-jira-test-extract-issue-key-text-and-nil ()
  (with-temp-buffer
    (insert "Investigate deployment failure tracked in INFRA-2048 today.\n"
            "No ticket reference on this second line.\n")
    (goto-char (point-min))
    (should (equal (emacs-jira-extract-issue-key-at-point) "INFRA-2048"))
    (forward-line 1)
    (should (null (emacs-jira-extract-issue-key-at-point)))))

(ert-deftest emacs-jira-test-read-issue-key-validation ()
  (with-temp-buffer
    (insert "Review ticket PROJ-42 before release.\n")
    (goto-char (point-min))
    (cl-letf (((symbol-function 'read-string)
               (lambda (&rest _ignored-arguments)
                 (ert-fail "read-string must not be invoked when an issue key exists at point"))))
      (should (equal (emacs-jira-read-issue-key) "PROJ-42"))
      (should (equal (emacs-jira-read-issue-key nil) "PROJ-42")))
    (cl-letf (((symbol-function 'read-string)
               (lambda (&rest _ignored-arguments) "invalid-key")))
      (should-error (emacs-jira-read-issue-key t) :type 'user-error)))
  (with-temp-buffer
    (insert "No issue key on this line.\n")
    (goto-char (point-min))
    (cl-letf (((symbol-function 'read-string)
               (lambda (&rest _ignored-arguments) "invalid-key")))
      (should-error (emacs-jira-read-issue-key) :type 'user-error))
    (cl-letf (((symbol-function 'read-string)
               (lambda (&rest _ignored-arguments) "APP-99")))
      (should (equal (emacs-jira-read-issue-key) "APP-99")))))

(ert-deftest emacs-jira-test-browse-and-copy-actions ()
  (let ((emacs-jira-server-url "https://jira.company.com///")
        (kill-ring nil)
        ;; 테스트 중 OS 클립보드(Windows/Linux)를 덮어쓰지 않도록 차단함.
        (interprogram-cut-function nil)
        (captured-url nil))
    (cl-letf (((symbol-function 'browse-url)
               (lambda (target-url &rest _ignored-arguments)
                 (setq captured-url target-url))))
      (emacs-jira-browse-issue-in-web "PROJ-42"))
    (should (equal captured-url "https://jira.company.com/browse/PROJ-42"))
    (emacs-jira-copy-issue-key "PROJ-42")
    (should (equal (car kill-ring) "PROJ-42"))
    (emacs-jira-copy-issue-url "PROJ-42")
    (should (equal (car kill-ring) "https://jira.company.com/browse/PROJ-42"))))

(ert-deftest emacs-jira-test-menu-and-keybinding ()
  (should (featurep 'emacs-jira-bridge))
  (should (fboundp 'emacs-jira-menu))
  (let* ((prefix-key-sequence (kbd emacs-jira-keymap-prefix))
         (previous-binding (lookup-key global-map prefix-key-sequence)))
    (unwind-protect
        (progn
          (emacs-jira-setup-global-keybindings)
          (should (eq (lookup-key global-map (kbd emacs-jira-keymap-prefix))
                      'emacs-jira-menu)))
      ;; lookup-key가 유효하지 않은 prefix에 대해 정수를 반환할 수 있으므로 nil로 정규화하여 복원함.
      (define-key global-map prefix-key-sequence
                  (unless (integerp previous-binding)
                    previous-binding)))))

(provide 'emacs-jira-test)
