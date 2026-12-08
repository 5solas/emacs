;;; init-org.el --- Org 최신화, Jira 대시보드, 시간 기록 유지 -*- lexical-binding: t; coding: utf-8; -*-

;; - Org를 GNU ELPA 9.8.13 이상으로 올림(내장 Org는 9.8.7).
;; - org-jira/ 파일로 "Jira 대시보드"(열린 이슈, 오늘 일정, 최근 7일 시간 기록)를 구성함.
;;   열린 이슈는 org-super-agenda로 Jira 상태별로 묶음.
;; - 최근 시간 기록(clock) 목록을 재시작 후에도 유지하고, C-c j 메뉴에 대시보드(a)와
;;   현재 이슈의 시간 기록 → Jira 작업 로그 전송(t)을 추가함(대시보드 이슈 줄에서도 동작).
;;
;; 이 모듈은 Org를 직접 로드하지 않음. Org 설정은 with-eval-after-load로 미뤄 시작 시간을
;; 늘리지 않고, 내장 Org가 ELPA Org보다 먼저 로드되어 두 버전이 섞이는 일을 막음.

(require 'package)
(require 'use-package)
(require 'emacs-jira-bridge)

(declare-function transient-get-suffix "transient" (prefix loc))
(declare-function transient-append-suffix "transient" (prefix loc suffix &optional face))

(defvar org-jira-working-dir)
(defvar org-clock-persist)
(defvar org-agenda-files)
(defvar org-agenda-custom-commands)

(declare-function org-version "org" (&optional here full message))
(declare-function org-clock-persistence-insinuate "org-clock" ())
(declare-function org-agenda "org-agenda" (&optional arg keys restriction))
(declare-function org-entry-get "org" (epom property &optional inherit literal-nil))
(declare-function org-jira-update-worklogs-from-org-clocks "org-jira" ())

(defconst init-org-minimum-org-version "9.8.13"
  "init-org가 보장하는 최소 ELPA Org 버전.")

;;; Org 버전 보장

(defun init-org--installed-org-version ()
  "ELPA로 설치된 가장 새 Org의 버전 목록을 반환한다. 내장 Org만 있으면 nil."
  (let ((org-description (cadr (assq 'org package-alist))))
    (and org-description (package-desc-version org-description))))

(defun init-org--org-satisfied-p ()
  "ELPA Org가 `init-org-minimum-org-version' 이상이면 t를 반환한다."
  (let ((installed-version (init-org--installed-org-version)))
    (and installed-version
         (version-list-<= (version-to-list init-org-minimum-org-version)
                          installed-version)
         t)))

(defun init-org--archive-org-description ()
  "아카이브 목록에서 최소 버전 이상인 가장 새 Org의 package-desc를 반환한다."
  (let ((minimum-version (version-to-list init-org-minimum-org-version))
        (best-description nil))
    (dolist (org-description (cdr (assq 'org package-archive-contents)))
      (let ((candidate-version (package-desc-version org-description)))
        (when (and (version-list-<= minimum-version candidate-version)
                   (or (null best-description)
                       (version-list-< (package-desc-version best-description)
                                       candidate-version)))
          (setq best-description org-description))))
    best-description))

(defun init-org--call-with-package-keyring (function)
  "패키지 서명 키링 경로를 상대 경로로 넘긴 상태에서 FUNCTION을 호출한다."
  ;; 이 PC의 gpg는 Git for Windows의 MSYS gpg뿐이며(scoop shim도 같은 파일을 가리킴),
  ;; MSYS gpg는 --homedir C:/... 를 상대 경로로 해석해 GNU ELPA 서명 확인이 실패함.
  ;; 키링의 상위 디렉터리를 default-directory로 두고 이름만 넘기면 네이티브 gpg와
  ;; MSYS gpg 모두 같은 키링을 찾으므로, 서명 확인을 끄지 않고도 설치할 수 있음.
  (if (not (stringp package-gnupghome-dir))
      (funcall function)
    (let* ((keyring-directory
            (directory-file-name (expand-file-name package-gnupghome-dir)))
           (default-directory (file-name-directory keyring-directory))
           (package-gnupghome-dir (file-name-nondirectory keyring-directory)))
      (funcall function))))

(defun init-org--install-org ()
  "GNU ELPA에서 최소 버전 이상의 Org를 설치하고 설치한 버전 문자열을 반환한다.
설치할 수 없으면 경고를 남기고 nil을 반환한다(내장 Org로 계속 동작함)."
  (condition-case install-error
      (init-org--call-with-package-keyring
       (lambda ()
         (unless (init-org--archive-org-description)
           (package-refresh-contents))
         (let ((org-description (init-org--archive-org-description)))
           (if (null org-description)
               (progn
                 (display-warning
                  'init-org
                  (format "GNU ELPA에서 Org %s 이상을 찾지 못해 내장 Org를 계속 씁니다. 네트워크와 package-archives를 확인하세요."
                          init-org-minimum-org-version)
                  :warning)
                 nil)
             ;; Emacs 31.1의 package-install은 package-install-upgrade-built-in이 t이면
             ;; 내장 패키지를 "이미 설치됨"으로 처리하고 끝나므로, 이 값을 nil로 두고
             ;; 아카이브의 package-desc를 직접 넘김.
             (let ((package-install-upgrade-built-in nil))
               (package-install org-description))
             (package-version-join (package-desc-version org-description))))))
    (error
     (display-warning
      'init-org
      (format "Org %s 이상을 설치하지 못해 내장 Org를 계속 씁니다: %s"
              init-org-minimum-org-version (error-message-string install-error))
      :warning)
     nil)))

(defun init-org-ensure-org-version ()
  "ELPA Org가 `init-org-minimum-org-version' 미만이거나 없을 때만 설치한다.
이미 충족하면 아무것도 하지 않고 nil을 반환한다. 설치하면 그 버전 문자열을 반환한다.
Org가 이미 로드된 세션에서는 두 버전이 섞이지 않도록 설치하지 않고 재시작을 안내한다."
  (cond
   ((init-org--org-satisfied-p) nil)
   ((featurep 'org)
    (display-warning
     'init-org
     (format "Org %s가 이미 로드되어 Org %s 이상을 설치하지 않았습니다. Emacs를 다시 시작하면 설치합니다."
             (org-version) init-org-minimum-org-version)
     :warning)
    nil)
   (t (init-org--install-org))))

(init-org-ensure-org-version)

;;; 패키지

(defmacro init-org--use-package-at-load-time (&rest arguments)
  "use-package 식(ARGUMENTS)을 byte-compile 시점이 아니라 로드 시점에 전개한다."
  ;; use-package는 byte-compile 중이면 :ensure를 컴파일할 때 실행하고, 컴파일 결과에는
  ;; 설치 확인 코드를 남기지 않음. Emacs 31은 init.el보다 먼저(MELPA 등록과
  ;; package-initialize 전에) user-lisp/를 컴파일하므로, 그대로 두면 처음 시작할 때
  ;; MELPA 패키지를 찾지 못해 경고가 나고 이후에도 설치되지 않음.
  `(eval '(use-package ,@arguments) t))

;; Org를 먼저 올린 뒤에 설치해야, 설치 중 byte-compile이 ELPA Org를 기준으로 이뤄짐.
(init-org--use-package-at-load-time org-ql
  :ensure t
  :defer t)

(init-org--use-package-at-load-time org-super-agenda
  :ensure t
  :after org-agenda
  :config
  (org-super-agenda-mode 1))

;;; 시간 기록 유지

;; 최근 시간 기록 목록(clock history)만 재시작 후에도 이어 씀. 진행 중인 시간 기록은
;; 저장하지 않으며, Emacs를 끌 때 Org가 시간 기록을 멈출지 물어봄.
(setq org-clock-persist 'history)
(with-eval-after-load 'org
  (org-clock-persistence-insinuate))

;;; Jira 대시보드

(defun init-org--jira-directory ()
  "org-jira 작업 디렉터리 경로를 반환한다."
  (if (and (boundp 'org-jira-working-dir)
           (stringp org-jira-working-dir)
           (not (string-empty-p org-jira-working-dir)))
      org-jira-working-dir
    (expand-file-name "org-jira" user-emacs-directory)))

(defun init-org-jira-agenda-files ()
  "org-jira 작업 디렉터리의 .org 파일 목록을 반환한다. 디렉터리가 없으면 nil."
  (let ((directory (init-org--jira-directory)))
    (and (file-directory-p directory)
         (directory-files directory t "\\`[^.].*\\.org\\'"))))

(defconst init-org-jira-dashboard-command
  '("j" "Jira 대시보드"
    ((org-ql-block '(todo)
                   ((org-ql-block-header "열린 이슈")
                    (org-super-agenda-groups '((:auto-property "status")))))
     (agenda "" ((org-agenda-span 'day)
                 (org-agenda-overriding-header "오늘 일정")))
     (org-ql-block '(clocked 7)
                   ((org-ql-block-header "최근 7일 시간 기록"))))
    ((org-agenda-files (init-org-jira-agenda-files))))
  "`org-agenda-custom-commands'에 등록하는 Jira 대시보드 명령.
대상 파일은 org-jira 작업 디렉터리의 .org 파일로 한정함.")

(defun init-org--commands-with-jira-dashboard (commands)
  "COMMANDS 앞에 Jira 대시보드를 넣은 새 목록을 반환한다. 같은 키의 기존 항목은 뺌."
  (cons init-org-jira-dashboard-command
        (assoc-delete-all (car init-org-jira-dashboard-command)
                          (copy-sequence commands))))

(defun init-org--register-jira-dashboard ()
  "Jira 대시보드를 등록하고 org-jira 디렉터리를 에이전다 파일에 포함한다."
  ;; 사용자가 같은 키에 자기 명령을 두었으면 덮어쓰지 않음. 대시보드는
  ;; `init-org-jira-dashboard'가 실행할 때만 끼워 넣으므로 C-c j a로는 그대로 열림.
  (let ((existing-command (assoc (car init-org-jira-dashboard-command)
                                 org-agenda-custom-commands)))
    (when (or (null existing-command)
              (equal existing-command init-org-jira-dashboard-command))
      (setq org-agenda-custom-commands
            (init-org--commands-with-jira-dashboard org-agenda-custom-commands))))
  ;; org-agenda-files가 목록 파일 경로(문자열)로 설정된 경우는 건드리지 않음.
  (let ((directory (init-org--jira-directory)))
    (when (and (listp org-agenda-files)
               (file-directory-p directory))
      (add-to-list 'org-agenda-files directory t))))

(with-eval-after-load 'org-agenda
  (init-org--register-jira-dashboard))

(defun init-org-jira-dashboard ()
  "org-jira 이슈로 Jira 대시보드(`org-agenda-custom-commands'의 \"j\")를 연다."
  (interactive)
  (unless (init-org-jira-agenda-files)
    (user-error "동기화된 Jira 이슈 파일이 없습니다. %s g(내 이슈 목록 동기화)로 먼저 가져오세요"
                emacs-jira-keymap-prefix))
  ;; org-agenda를 먼저 로드해야 등록(with-eval-after-load)이 아래 let 안에서 일어나지 않음.
  (require 'org-agenda)
  (let ((org-agenda-custom-commands
         (init-org--commands-with-jira-dashboard org-agenda-custom-commands)))
    (org-agenda nil (car init-org-jira-dashboard-command))))

;;; 시간 기록 → Jira 작업 로그

(defun init-org--jira-issue-heading-p ()
  "현재 위치가 속한 org-jira 이슈 제목(** 수준)이 ID와 filename 속성을 가지면 t를 반환한다."
  ;; org-jira의 ensure-on-issue와 같은 방식으로 이슈 제목을 찾되, 서버에 묻지 않고
  ;; org-jira가 기록한 속성만 확인함.
  (save-excursion
    (save-restriction
      (widen)
      (beginning-of-line)
      (and (or (looking-at "^\\*\\* ")
               (re-search-backward "^\\*\\* " nil t))
           (let ((issue-key (org-entry-get (point) "ID"))
                 (issue-file (org-entry-get (point) "filename")))
             (and (stringp issue-key)
                  (string-match-p "\\`[[:alnum:]_]+-[0-9]+\\'" issue-key)
                  (stringp issue-file)
                  (not (string-empty-p issue-file))
                  t))))))

(defun init-org--send-worklogs-here ()
  "현재 버퍼 위치의 org-jira 이슈에 대해 작업 로그 전송을 실행한다."
  (unless (and (derived-mode-p 'org-mode) (init-org--jira-issue-heading-p))
    (user-error "Jira 이슈가 아닙니다. org-jira 이슈 파일의 이슈나 Jira 대시보드(%s a)의 이슈 줄에서 실행하세요"
                emacs-jira-keymap-prefix))
  (require 'org-jira)
  (org-jira-update-worklogs-from-org-clocks))

(defun init-org-send-worklogs ()
  "현재 Jira 이슈의 시간 기록(CLOCK)을 Jira 작업 로그로 보낸다.
에이전다(Jira 대시보드 등)에서는 커서가 있는 줄의 이슈를, org-jira 이슈 파일에서는
커서가 있는 이슈를 대상으로 `org-jira-update-worklogs-from-org-clocks'를 실행한다."
  (interactive)
  (if (derived-mode-p 'org-agenda-mode)
      (let ((marker (or (get-text-property (line-beginning-position) 'org-hd-marker)
                        (get-text-property (line-beginning-position) 'org-marker))))
        (unless (and (markerp marker) (marker-buffer marker))
          (user-error "이슈 줄로 커서를 옮긴 뒤 다시 실행하세요"))
        (with-current-buffer (marker-buffer marker)
          (save-excursion
            (save-restriction
              (widen)
              (goto-char marker)
              (init-org--send-worklogs-here)))))
    (init-org--send-worklogs-here)))

;;; C-c j 메뉴

(defun init-org--add-jira-menu-suffixes ()
  "C-c j 메뉴에 대시보드(a)와 작업 로그 전송(t) 열을 한 번만 추가한다."
  (unless (ignore-errors (transient-get-suffix 'emacs-jira-menu "a"))
    (transient-append-suffix 'emacs-jira-menu '(0 -1)
      ["Org"
       ("a" "Jira 대시보드" init-org-jira-dashboard)
       ("t" "현재 이슈 시간 기록을 Jira 작업 로그로 보내기" init-org-send-worklogs)])))

;; 메뉴 정의 파일은 C-c j를 처음 누를 때 로드되므로 그때 항목을 추가함(시작 때 transient 로드 방지).
(with-eval-after-load 'emacs-jira-bridge-menu
  (init-org--add-jira-menu-suffixes))

(provide 'init-org)
