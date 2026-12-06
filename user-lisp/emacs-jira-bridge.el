;;; -*- lexical-binding: t; coding: utf-8; -*-

(require 'auth-source)
(require 'browse-url)
(require 'dired)
(require 'package)
(require 'subr-x)
(require 'transient)

(defvar jira-base-url)
(defvar jira-api-version)
(defvar jira-token-is-personal-access-token)
(defvar jira-current-url)
(defvar jira-detail--current-key)
(defvar jiralib-url)
(defvar jiralib-token)
(defvar jiralib-target-api-version)
(defvar org-jira-working-dir)

(declare-function org-entry-get "org" (position-or-marker property-name &optional inherit literal-nil))
(declare-function org-get-heading "org" (&optional no-tags no-todo no-priority no-comment))
(declare-function vtable-current-object "vtable" ())
(declare-function tabulated-list-get-id "tabulated-list" (&optional position))
(declare-function jira-issues "jira-issues" ())
(declare-function jira-detail-show-issue "jira-detail" (issue-key))
(declare-function org-jira-get-issues "org-jira" (issue-list))
(declare-function org-jira-get-issue "org-jira" (issue-key))
(declare-function org-jira-refresh-issue "org-jira" ())
(declare-function org-jira-refresh-issues-in-buffer "org-jira" ())

(defgroup emacs-jira nil
  "Jira Data Center 환경에서 jira.el과 org-jira를 통합 제어하는 설정 그룹."
  :group 'applications)

(defcustom emacs-jira-server-url
  (let ((environment-value (getenv "EMACS_JIRA_SERVER_URL")))
    (if (and environment-value (not (string-empty-p environment-value)))
        environment-value
      "https://jira.company.com"))
  "Jira Data Center 인스턴스의 기본 서버 URL."
  :type 'string
  :group 'emacs-jira)

(defcustom emacs-jira-keymap-prefix "C-c j"
  "Jira 통합 Transient 메뉴를 여는 전역 키 바인딩 접두사."
  :type 'string
  :group 'emacs-jira)

(defvar emacs-jira-issue-key-regexp
  "\\b\\([A-Z][A-Z0-9_]+-[0-9]+\\)\\b"
  "Jira 이슈 키를 탐지하기 위한 정규표현식.")

(defun emacs-jira-normalize-server-url (server-url)
  "SERVER-URL의 앞뒤 공백과 끝의 모든 슬래시(/)를 제거하여 반환한다."
  (if (stringp server-url)
      (replace-regexp-in-string "/+\\'" "" (string-trim server-url))
    ""))

(defun emacs-jira-authinfo-machine-name (server-url)
  "정규화된 SERVER-URL에서 스킴(http:// 또는 https://)을 제거해 auth-source 호스트 이름을 반환한다."
  (let ((normalized-server-url (emacs-jira-normalize-server-url server-url))
        (case-fold-search t))
    (replace-regexp-in-string "\\`https?://" "" normalized-server-url)))

(defun emacs-jira-build-bearer-token-header (server-url)
  "SERVER-URL에 해당하는 Personal Access Token으로 Bearer Authorization 헤더 쌍을 생성한다."
  (let* ((machine-name (emacs-jira-authinfo-machine-name server-url))
         (personal-access-token
          (and (not (string-empty-p machine-name))
               (auth-source-pick-first-password :host machine-name))))
    (if (and (stringp personal-access-token)
             (not (string-empty-p personal-access-token)))
        (cons "Authorization" (concat "Bearer " personal-access-token))
      (display-warning
       'emacs-jira
       (format "auth-source에서 '%s'의 Personal Access Token을 찾지 못했습니다. .authinfo.gpg 또는 .authinfo 설정을 확인하세요."
               machine-name)
       :warning)
      nil)))

(defun emacs-jira--working-directory ()
  "org-jira 작업 디렉터리 경로를 반환한다."
  (if (and (boundp 'org-jira-working-dir)
           (stringp org-jira-working-dir)
           (not (string-empty-p org-jira-working-dir)))
      org-jira-working-dir
    (expand-file-name "org-jira" user-emacs-directory)))

(defun emacs-jira--ensure-working-directory ()
  "org-jira 작업 디렉터리가 존재하도록 보장하고 경로를 반환한다."
  (let ((working-directory (emacs-jira--working-directory)))
    (unless (file-directory-p working-directory)
      (make-directory working-directory t))
    working-directory))

(defun emacs-jira--directory-writable-p (directory-path)
  "DIRECTORY-PATH가 쓰기 가능하거나 상위 디렉터리에 생성 가능한지 확인한다."
  (when (and (stringp directory-path)
             (not (string-empty-p directory-path)))
    (let ((current-path (expand-file-name directory-path)))
      (if (file-exists-p current-path)
          (and (file-directory-p current-path)
               (file-writable-p current-path))
        (let ((parent-directory
               (file-name-directory (directory-file-name current-path))))
          (while (and parent-directory
                      (not (file-exists-p parent-directory)))
            (let ((next-parent
                   (file-name-directory
                    (directory-file-name parent-directory))))
              (setq parent-directory
                    (if (equal next-parent parent-directory)
                        nil
                      next-parent))))
          (and parent-directory
               (file-directory-p parent-directory)
               (file-writable-p parent-directory)))))))

(defun emacs-jira-reload-credentials ()
  "Jira Data Center 서버 URL과 Personal Access Token 인증 설정을 다시 적용한다."
  (interactive)
  (let* ((normalized-server-url
          (emacs-jira-normalize-server-url emacs-jira-server-url))
         (authorization-header
          (emacs-jira-build-bearer-token-header emacs-jira-server-url)))
    ;; Jira Data Center는 REST API v2와 Bearer 방식의 Personal Access Token을 사용함.
    (setq jira-base-url normalized-server-url
          jira-api-version 2
          jira-token-is-personal-access-token t
          jiralib-url normalized-server-url
          jiralib-target-api-version 2
          jiralib-token authorization-header)
    (when (bound-and-true-p jira-current-url)
      (setq jira-current-url normalized-server-url))
    (let ((token-found (not (null authorization-header))))
      (when (called-interactively-p 'interactive)
        (if token-found
            (message "Jira 인증 정보를 다시 불러왔습니다: %s" normalized-server-url)
          (message "Jira Personal Access Token을 찾지 못했습니다: %s" normalized-server-url)))
      token-found)))

(defun emacs-jira-verify-configuration ()
  "Jira Data Center 연동 설정 상태를 점검하고 결과 plist를 반환한다."
  (interactive)
  (let* ((normalized-server-url
          (emacs-jira-normalize-server-url emacs-jira-server-url))
         (machine-name
          (emacs-jira-authinfo-machine-name normalized-server-url))
         (server-url-valid
          (let ((case-fold-search t))
            (not (null (string-match-p "\\`https?://[^/]+" normalized-server-url)))))
         (jira-installed
          (not (null (or (package-installed-p 'jira) (featurep 'jira)))))
         (org-jira-installed
          (not (null (or (package-installed-p 'org-jira) (featurep 'org-jira)))))
         (working-directory-writable
          (not (null (emacs-jira--directory-writable-p
                      (emacs-jira--working-directory)))))
         (personal-access-token
          (and (not (string-empty-p machine-name))
               (auth-source-pick-first-password :host machine-name)))
         (token-found
          (and (stringp personal-access-token)
               (not (string-empty-p personal-access-token))))
         (verification-result
          (list :url-valid server-url-valid
                :jira-installed jira-installed
                :org-jira-installed org-jira-installed
                :working-dir-writable working-directory-writable
                :token-found token-found
                :machine-name machine-name)))
    (when (called-interactively-p 'interactive)
      (message
       "Jira 설정 점검(Config Check): URL=%s (%s) | jira=%s | org-jira=%s | working-dir=%s | token=%s"
       (if server-url-valid "OK" "INVALID")
       machine-name
       (if jira-installed "OK" "MISSING")
       (if org-jira-installed "OK" "MISSING")
       (if working-directory-writable "OK" "NOT-WRITABLE")
       (if token-found "OK" "MISSING")))
    verification-result))

(defun emacs-jira--match-issue-key-in-string (candidate-text)
  "CANDIDATE-TEXT에서 첫 번째 대문자 Jira 이슈 키를 추출한다."
  ;; 소문자 일반 토큰(예: utf-8, sha-256)이 오탐되지 않도록 대소문자를 구분함.
  (when (stringp candidate-text)
    (let ((case-fold-search nil))
      (when (string-match emacs-jira-issue-key-regexp candidate-text)
        (upcase (match-string 1 candidate-text))))))

(defun emacs-jira--match-exact-issue-key (candidate-text)
  "CANDIDATE-TEXT 전체가 유효한 Jira 이슈 키인지 검사하고 대문자로 반환한다."
  (when (stringp candidate-text)
    (let ((normalized-issue-key (upcase (string-trim candidate-text)))
          (full-match-regexp (concat "\\`" emacs-jira-issue-key-regexp "\\'"))
          (case-fold-search nil))
      (when (string-match full-match-regexp normalized-issue-key)
        (match-string 1 normalized-issue-key)))))

(defun emacs-jira--extract-issue-key-from-object (candidate-object)
  "문자열, alist, plist, 리스트, 벡터 객체에서 Jira 이슈 키를 추출한다."
  (cond
   ((stringp candidate-object)
    (emacs-jira--match-issue-key-in-string candidate-object))
   ((proper-list-p candidate-object)
    (or (let ((alist-value
               (or (alist-get 'key candidate-object)
                   (alist-get :key candidate-object)
                   (cdr (assoc "key" candidate-object)))))
          (and (stringp alist-value)
               (emacs-jira--match-exact-issue-key alist-value)))
        (let ((plist-value (plist-get candidate-object :key)))
          (and (stringp plist-value)
               (emacs-jira--match-exact-issue-key plist-value)))
        (let ((remaining-elements candidate-object)
              (matched-issue-key nil))
          (while (and remaining-elements (not matched-issue-key))
            (setq matched-issue-key
                  (emacs-jira--extract-issue-key-from-object
                   (car remaining-elements)))
            (setq remaining-elements (cdr remaining-elements)))
          matched-issue-key)))
   ((consp candidate-object)
    (or (emacs-jira--extract-issue-key-from-object (car candidate-object))
        (emacs-jira--extract-issue-key-from-object (cdr candidate-object))))
   ((vectorp candidate-object)
    (let ((element-index 0)
          (vector-length (length candidate-object))
          (matched-issue-key nil))
      (while (and (< element-index vector-length) (not matched-issue-key))
        (setq matched-issue-key
              (emacs-jira--extract-issue-key-from-object
               (aref candidate-object element-index)))
        (setq element-index (1+ element-index)))
      matched-issue-key))
   (t nil)))

(defun emacs-jira--extract-issue-key-from-org ()
  "Org 버퍼에서 ID 속성, issue-key 속성, 헤딩 순으로 Jira 이슈 키를 추출한다."
  (when (derived-mode-p 'org-mode)
    (or (emacs-jira--match-exact-issue-key (org-entry-get (point) "ID" t))
        (emacs-jira--match-exact-issue-key (org-entry-get (point) "issue-key" t))
        (let ((heading-text (ignore-errors (org-get-heading t t t t))))
          (emacs-jira--match-issue-key-in-string heading-text)))))

(defun emacs-jira--extract-issue-key-from-jira-buffer ()
  "jira.el 버퍼의 로컬 변수, vtable 객체, 또는 tabulated-list ID에서 Jira 이슈 키를 추출한다."
  (or (and (boundp 'jira-detail--current-key)
           (emacs-jira--match-exact-issue-key jira-detail--current-key))
      (and (fboundp 'vtable-current-object)
           (let ((current-object (ignore-errors (vtable-current-object))))
             (emacs-jira--extract-issue-key-from-object current-object)))
      (and (derived-mode-p 'jira-issues-mode 'tabulated-list-mode)
           (fboundp 'tabulated-list-get-id)
           (emacs-jira--match-exact-issue-key (tabulated-list-get-id)))))

(defun emacs-jira--extract-issue-key-from-current-line ()
  "현재 줄에서 커서를 포함하는 이슈 키를 우선 찾고, 없으면 현재 줄의 첫 이슈 키를 반환한다."
  (let ((cursor-position (point))
        (line-start (line-beginning-position))
        (line-end (line-end-position))
        (first-match nil)
        (match-at-point nil)
        (case-fold-search nil))
    (save-excursion
      (goto-char line-start)
      (while (re-search-forward emacs-jira-issue-key-regexp line-end t)
        (let ((match-start (match-beginning 1))
              (match-end (match-end 1))
              (matched-issue-key (upcase (match-string-no-properties 1))))
          (unless first-match
            (setq first-match matched-issue-key))
          (when (and (<= match-start cursor-position)
                     (<= cursor-position match-end))
            (setq match-at-point matched-issue-key)))))
    (or match-at-point first-match)))

(defun emacs-jira-extract-issue-key-at-point ()
  "현재 버퍼와 커서 위치에서 대문자 Jira 이슈 키를 추출하거나 없으면 nil을 반환한다."
  (or (emacs-jira--extract-issue-key-from-org)
      (emacs-jira--extract-issue-key-from-jira-buffer)
      (emacs-jira--extract-issue-key-from-current-line)
      (emacs-jira--match-issue-key-in-string (buffer-name))))

(defun emacs-jira-read-issue-key (&optional force-prompt)
  "현재 문맥에서 Jira 이슈 키를 읽거나 필요 시 사용자에게 입력받는다.
FORCE-PROMPT가 non-nil이면 문맥에 키가 있어도 프롬프트를 표시한다."
  (let ((extracted-issue-key (emacs-jira-extract-issue-key-at-point)))
    (if (and (not force-prompt) extracted-issue-key)
        extracted-issue-key
      (let* ((prompt-text
              (if extracted-issue-key
                  (format "Jira 이슈 키 (기본값 %s): " extracted-issue-key)
                "Jira 이슈 키 (예: PROJ-123): "))
             (raw-input
              (read-string prompt-text extracted-issue-key nil extracted-issue-key))
             (validated-issue-key (emacs-jira--match-exact-issue-key raw-input)))
        (or validated-issue-key
            (user-error "유효하지 않은 Jira 이슈 키입니다: %s" raw-input))))))

(defun emacs-jira--build-issue-url (issue-key)
  "ISSUE-KEY에 해당하는 Jira 웹 브라우저 URL을 생성한다."
  (format "%s/browse/%s"
          (emacs-jira-normalize-server-url emacs-jira-server-url)
          issue-key))

(defun emacs-jira-browse-issue-in-web (issue-key)
  "ISSUE-KEY를 기본 웹 브라우저에서 열고 대상 URL을 반환한다."
  (interactive (list (emacs-jira-read-issue-key current-prefix-arg)))
  (let ((target-url (emacs-jira--build-issue-url issue-key)))
    (browse-url target-url)
    target-url))

(defun emacs-jira-copy-issue-key (issue-key)
  "ISSUE-KEY를 킬 링에 복사하고 해당 이슈 키를 반환한다."
  (interactive (list (emacs-jira-read-issue-key current-prefix-arg)))
  (kill-new issue-key)
  (when (called-interactively-p 'interactive)
    (message "Jira 이슈 키를 복사했습니다: %s" issue-key))
  issue-key)

(defun emacs-jira-copy-issue-url (issue-key)
  "ISSUE-KEY의 웹 URL을 킬 링에 복사하고 해당 URL을 반환한다."
  (interactive (list (emacs-jira-read-issue-key current-prefix-arg)))
  (let ((target-url (emacs-jira--build-issue-url issue-key)))
    (kill-new target-url)
    (when (called-interactively-p 'interactive)
      (message "Jira 이슈 URL을 복사했습니다: %s" target-url))
    target-url))

(defun emacs-jira-open-in-jira-el (issue-key)
  "ISSUE-KEY의 상세 화면을 jira.el로 연다."
  (interactive (list (emacs-jira-read-issue-key current-prefix-arg)))
  (require 'jira)
  (emacs-jira-reload-credentials)
  (jira-detail-show-issue issue-key))

(defun emacs-jira-sync-to-org-jira (issue-key)
  "ISSUE-KEY를 org-jira 작업 디렉터리의 Org 파일로 동기화한다."
  (interactive (list (emacs-jira-read-issue-key current-prefix-arg)))
  (require 'org-jira)
  (emacs-jira--ensure-working-directory)
  (emacs-jira-reload-credentials)
  (org-jira-get-issue issue-key))

(defun emacs-jira-open-org-directory ()
  "org-jira 작업 디렉터리를 Dired로 연다."
  (interactive)
  (let ((working-directory (emacs-jira--ensure-working-directory)))
    (dired working-directory)))

(transient-define-prefix emacs-jira-menu ()
  "Jira Data Center 통합 제어 메뉴."
  [["jira.el"
    ("i" "이슈 목록 열기 (jira-issues)" jira-issues)
    ("d" "단일 이슈 상세 보기 (jira.el)" emacs-jira-open-in-jira-el)]
   ["org-jira"
    ("g" "내 이슈 목록 동기화 (org-jira)" org-jira-get-issues)
    ("o" "단일 이슈 Org 동기화" emacs-jira-sync-to-org-jira)
    ("r" "현재 Org 이슈 새로고침" org-jira-refresh-issue)
    ("R" "현재 버퍼 전체 이슈 새로고침" org-jira-refresh-issues-in-buffer)
    ("D" "org-jira 디렉터리 열기" emacs-jira-open-org-directory)]
   ["Utilities / Config"
    ("w" "웹 브라우저에서 열기" emacs-jira-browse-issue-in-web)
    ("y" "이슈 키 복사" emacs-jira-copy-issue-key)
    ("u" "이슈 URL 복사" emacs-jira-copy-issue-url)
    ("c" "인증 정보 다시 불러오기" emacs-jira-reload-credentials)
    ("v" "연동 설정 점검" emacs-jira-verify-configuration)]])

(defun emacs-jira-setup-global-keybindings ()
  "전역 키맵에 Jira 통합 메뉴 접두사를 등록한다."
  (interactive)
  (keymap-global-set emacs-jira-keymap-prefix #'emacs-jira-menu))

(provide 'emacs-jira-bridge)
