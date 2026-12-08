;;; init-org-test.el --- init-org 모듈 테스트 -*- lexical-binding: t; coding: utf-8; -*-

;; emacs-jira-test.el이 패키지 초기화 전에 내장 Org를 로드하므로, 이 세션에서 Org를
;; 다루면 내장 Org와 ELPA Org가 섞임. 그래서 모듈이나 Org를 로드하는 테스트는 실제
;; 시작과 같은 순서(패키지 초기화 → 모듈 로드)로 새 emacs -Q --batch에서 실행함.
;; 자식 Emacs에 넘기는 식은 명령줄 인코딩(cp949) 문제를 피하려고 ASCII만 씀.

(require 'ert)
(require 'package)
(load (expand-file-name "test-helper.el"
                        (file-name-directory (or load-file-name buffer-file-name)))
      nil t)

(defconst init-org-test--minimum-org-version "9.8.13"
  "모듈이 보장해야 하는 최소 ELPA Org 버전.")

(defconst init-org-test--helper-file
  (expand-file-name "test/test-helper.el" test-helper-project-root)
  "자식 Emacs가 로드할 test-helper.el 경로.")

(defun init-org-test--elpa-org-ready-p ()
  "저장소 elpa/에 최소 버전 이상의 ELPA Org가 설치되어 있으면 t를 반환한다."
  (test-helper-initialize-packages)
  (let ((org-description (cadr (assq 'org package-alist))))
    (and org-description
         (version-list-<= (version-to-list init-org-test--minimum-org-version)
                          (package-desc-version org-description))
         t)))

(defun init-org-test--packages-ready-p ()
  "모듈이 쓰는 패키지(ELPA Org, org-ql, org-super-agenda)가 모두 있으면 t를 반환한다."
  (and (init-org-test--elpa-org-ready-p)
       (test-helper-package-available-p 'org-ql)
       (test-helper-package-available-p 'org-super-agenda)))

(defun init-org-test--call-in-fresh-emacs (form)
  "새 emacs -Q --batch에서 test-helper.el을 로드한 뒤 FORM을 평가하고 그 값을 반환한다.
자식 Emacs가 실패하거나 결과를 남기지 못하면 출력과 함께 테스트를 실패시킨다."
  (let ((result-file (make-temp-file "init-org-test-result-"))
        (emacs-directory (make-temp-file "init-org-test-emacs-d-" t)))
    (unwind-protect
        (with-temp-buffer
          (let* ((program-form
                  ;; 종료 시 저장되는 파일(org-clock-save.el 등)이 실제 ~/.emacs.d에
                  ;; 생기지 않도록 자식 Emacs의 설정 디렉터리를 임시 디렉터리로 둠.
                  `(let ((init-org-test--result
                          (progn
                            (setq user-emacs-directory ,(file-name-as-directory
                                                         emacs-directory))
                            ,form))
                         (coding-system-for-write 'utf-8-unix))
                     (with-temp-file ,result-file
                       (prin1 init-org-test--result (current-buffer)))))
                 (exit-code
                  (call-process (expand-file-name invocation-name invocation-directory)
                                nil t nil
                                ;; -Q는 early-init.el을 읽지 않으므로, 오래된 .elc가 고친
                                ;; .el 대신 로드되지 않도록 직접 켬.
                                "-Q" "--batch" "--eval" "(setq load-prefer-newer t)"
                                "-l" init-org-test--helper-file
                                "--eval" (prin1-to-string program-form)))
                 (child-output (buffer-string)))
            (unless (and (eql exit-code 0)
                         (> (file-attribute-size (file-attributes result-file)) 0))
              (ert-fail (list "자식 Emacs 실패" exit-code child-output)))
            (with-temp-buffer
              (let ((coding-system-for-read 'utf-8))
                (insert-file-contents result-file))
              (car (read-from-string (buffer-string))))))
      (delete-file result-file)
      (delete-directory emacs-directory t))))

(defun init-org-test--timestamp (days-ago time-of-day)
  "DAYS-AGO일 전 날짜에 TIME-OF-DAY를 붙인 Org 타임스탬프 본문을 반환한다."
  (let ((system-time-locale "C"))
    (concat (format-time-string "%Y-%m-%d %a"
                                (time-subtract nil (* days-ago 24 60 60)))
            (if time-of-day (concat " " time-of-day) ""))))

(defun init-org-test--write-jira-file (directory)
  "DIRECTORY에 org-jira 형식의 이슈 파일을 만든다.
열린 이슈는 오늘 일정과 어제 시간 기록을, 끝난 이슈는 30일 전 시간 기록만 가짐."
  (let ((coding-system-for-write 'utf-8-unix))
    (with-temp-file (expand-file-name "PROJ.org" directory)
      (insert
       "* PROJ-Issues\n"
       "** TODO 대시보드 확인용 열린 이슈\n"
       "SCHEDULED: <" (init-org-test--timestamp 0 nil) ">\n"
       ":PROPERTIES:\n:status: In Progress\n:filename: PROJ\n:ID: PROJ-1\n:END:\n"
       ":LOGBOOK:\n"
       "CLOCK: [" (init-org-test--timestamp 1 "10:00") "]--["
       (init-org-test--timestamp 1 "11:00") "] =>  1:00\n"
       ":END:\n"
       "** DONE 오래전에 끝난 이슈\n"
       ":PROPERTIES:\n:status: Done\n:filename: PROJ\n:ID: PROJ-2\n:END:\n"
       ":LOGBOOK:\n"
       "CLOCK: [" (init-org-test--timestamp 30 "10:00") "]--["
       (init-org-test--timestamp 30 "11:00") "] =>  1:00\n"
       ":END:\n"))))

(defun init-org-test--count-matches (needle haystack)
  "HAYSTACK 안에서 NEEDLE이 나오는 횟수를 반환한다."
  (let ((count 0)
        (start 0))
    (while (string-match (regexp-quote needle) haystack start)
      (setq count (1+ count)
            start (match-end 0)))
    count))

(defconst init-org-test--fake-jira-server-script
  "import json, os, sys
from http.server import BaseHTTPRequestHandler, HTTPServer

port_file, log_file = sys.argv[1], sys.argv[2]


class Handler(BaseHTTPRequestHandler):
    def reply(self, body):
        data = json.dumps(body).encode('utf-8')
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def record(self, body):
        with open(log_file, 'a', encoding='utf-8') as log:
            log.write(json.dumps({'method': self.command, 'path': self.path,
                                  'body': body}) + '\\n')

    def do_GET(self):
        self.record(None)
        if self.path.startswith('/rest/api/2/project'):
            self.reply([{'id': '1', 'key': 'PROJ', 'name': 'PROJ'}])
        elif '/worklog' in self.path:
            self.reply({'startAt': 0, 'maxResults': 0, 'total': 0, 'worklogs': []})
        else:
            self.reply({})

    def do_POST(self):
        length = int(self.headers.get('Content-Length') or 0)
        body = self.rfile.read(length).decode('utf-8')
        self.record(body)
        self.reply({'id': '100'})

    do_PUT = do_POST

    def log_message(self, *arguments):
        pass


server = HTTPServer(('127.0.0.1', 0), Handler)
with open(port_file + '.tmp', 'w') as port:
    port.write(str(server.server_address[1]))
os.replace(port_file + '.tmp', port_file)
server.serve_forever()
"
  "작업 로그 전송을 확인하는 가짜 Jira REST 서버(Python). 받은 요청을 한 줄씩 JSON으로 기록함.")

(defun init-org-test--call-with-fake-jira-server (function)
  "가짜 Jira 서버를 띄우고 그 주소로 FUNCTION을 호출한 뒤 서버가 받은 요청 목록을 반환한다.
각 요청은 (:method :path :body) plist임."
  (let* ((server-directory (make-temp-file "init-org-test-jira-server-" t))
         (script-file (expand-file-name "fake_jira.py" server-directory))
         (port-file (expand-file-name "port" server-directory))
         (log-file (expand-file-name "requests.jsonl" server-directory))
         (server-buffer (generate-new-buffer " *init-org-test-fake-jira*"))
         (server-process nil))
    (unwind-protect
        (progn
          (let ((coding-system-for-write 'utf-8-unix))
            (write-region init-org-test--fake-jira-server-script nil script-file nil 'silent))
          (setq server-process
                (make-process :name "init-org-test-fake-jira"
                              :buffer server-buffer
                              :command (list (executable-find "python") "-I"
                                             script-file port-file log-file)
                              :connection-type 'pipe
                              :noquery t))
          (let ((deadline (time-add nil 20)))
            (while (and (not (file-exists-p port-file))
                        (process-live-p server-process)
                        (time-less-p nil deadline))
              (accept-process-output server-process 0.1)))
          (unless (file-exists-p port-file)
            (ert-fail (list "가짜 Jira 서버가 시작되지 않음"
                            (with-current-buffer server-buffer (buffer-string)))))
          (funcall function
                   (format "http://127.0.0.1:%s/"
                           (with-temp-buffer
                             (insert-file-contents port-file)
                             (string-trim (buffer-string)))))
          (and (file-exists-p log-file)
               (with-temp-buffer
                 (let ((coding-system-for-read 'utf-8))
                   (insert-file-contents log-file))
                 (mapcar (lambda (line)
                           (json-parse-string line :object-type 'plist :null-object nil))
                         (split-string (buffer-string) "\n" t)))))
      (when (process-live-p server-process)
        (delete-process server-process))
      (kill-buffer server-buffer)
      (delete-directory server-directory t))))

(defun init-org-test--write-local-org-archive (directory)
  "DIRECTORY를 최소 버전 Org(단일 파일) 하나만 든 로컬 패키지 아카이브로 만든다."
  (let ((coding-system-for-write 'utf-8-unix))
    (with-temp-file (expand-file-name "archive-contents" directory)
      (prin1 `(1 (org . [,(version-to-list init-org-test--minimum-org-version)
                         nil "Outline-based notes management and organizer" single nil]))
             (current-buffer)))
    (with-temp-file (expand-file-name
                     (format "org-%s.el" init-org-test--minimum-org-version) directory)
      (insert ";;; org.el --- local archive Org for init-org tests -*- lexical-binding: t; -*-\n"
              ";; Version: " init-org-test--minimum-org-version "\n"
              ";;; Code:\n(provide 'org)\n;;; org.el ends here\n"))))

(ert-deftest init-org-test-startup-compile-is-side-effect-free ()
  ;; Emacs 31은 init.el보다 먼저(MELPA 등록·package-initialize 전) user-lisp/를 같은
  ;; 세션에서 byte-compile함. 이때 패키지를 설치하려 하거나 내장 Org를 로드하면 안 됨.
  (let ((empty-package-directory (make-temp-file "init-org-test-elpa-" t))
        (compiled-file (make-temp-file "init-org-test-" nil ".elc")))
    (unwind-protect
        (let ((result
               (init-org-test--call-in-fresh-emacs
                `(progn
                   ;; let이 byte-compile-dest-file-function을 동적으로 묶도록 먼저 로드함.
                   (require 'bytecomp)
                   (let ((package-user-dir ,empty-package-directory)
                         (package-gnupghome-dir ,(expand-file-name "gnupg" empty-package-directory))
                         (byte-compile-dest-file-function (lambda (_source) ,compiled-file))
                         (package-calls nil))
                     (dolist (package-function '(package-install package-refresh-contents
                                                 package-download-transaction))
                       (advice-add package-function :override
                                   (let ((name package-function))
                                     (lambda (&rest _arguments)
                                       (push name package-calls)
                                       (error "package operation during compile: %s" name)))))
                     (list :compiled (byte-compile-file
                                      (expand-file-name "user-lisp/init-org.el"
                                                        test-helper-project-root))
                           :package-calls package-calls
                           :org-loaded (featurep 'org)
                           :org-ql-loaded (featurep 'org-ql)))))))
          (should (eq t (plist-get result :compiled)))
          (should-not (plist-get result :package-calls))
          (should-not (plist-get result :org-loaded))
          (should-not (plist-get result :org-ql-loaded)))
      (delete-directory empty-package-directory t)
      (when (file-exists-p compiled-file)
        (delete-file compiled-file)))))

(ert-deftest init-org-test-org-version ()
  ;; 모듈을 로드해도 Org 자체는 로드되지 않아야 하고(시작 시간), 나중에 Org를 쓰면
  ;; 내장 9.8.7이 아니라 ELPA Org가 로드되어야 함.
  (skip-unless (init-org-test--packages-ready-p))
  (let ((result
         (init-org-test--call-in-fresh-emacs
          '(progn
             (test-helper-initialize-packages)
             (require 'init-org)
             (let ((org-loaded-by-module (featurep 'org)))
               (require 'org)
               (list :org-loaded-by-module org-loaded-by-module
                     :version (org-version)
                     :library (locate-library "org")))))))
    (should-not (plist-get result :org-loaded-by-module))
    (should (version<= init-org-test--minimum-org-version (plist-get result :version)))
    (should (file-in-directory-p (plist-get result :library)
                                 (expand-file-name "elpa" test-helper-project-root)))))

(ert-deftest init-org-test-upgrade-is-noop-when-satisfied ()
  ;; Review Focus 3: 이미 설치된 상태로 재시작하면 네트워크 접속이나 재설치가 없어야 함.
  ;; 호출 감지만 하고 동작은 실제 함수에 맡김.
  (skip-unless (init-org-test--packages-ready-p))
  (let ((result
         (init-org-test--call-in-fresh-emacs
          '(progn
             (test-helper-initialize-packages)
             (require 'init-org)
             (let ((package-calls nil))
               (dolist (package-function '(package-install package-refresh-contents
                                   package-download-transaction))
                 (advice-add package-function :before
                             (let ((name package-function))
                               (lambda (&rest _arguments)
                                 (push name package-calls)))))
               (list :return (init-org-ensure-org-version)
                     :package-calls package-calls
                     :warnings (and (get-buffer "*Warnings*") t)))))))
    (should-not (plist-get result :return))
    (should-not (plist-get result :package-calls))
    (should-not (plist-get result :warnings))))

(ert-deftest init-org-test-loaded-org-warns-instead-of-installing ()
  ;; ELPA Org가 없는데 내장 Org가 이미 로드된 세션이면 설치하지 않고 재시작을 안내함.
  ;; (같은 세션에서 설치하면 내장 Org와 ELPA Org가 섞임)
  (skip-unless (init-org-test--packages-ready-p))
  (let ((result
         (init-org-test--call-in-fresh-emacs
          '(progn
             (test-helper-initialize-packages)
             (require 'init-org)
             (require 'org)
             (let ((package-calls nil)
                   (package-alist (assq-delete-all 'org (copy-sequence package-alist))))
               (dolist (package-function '(package-install package-refresh-contents
                                   package-download-transaction))
                 (advice-add package-function :before
                             (let ((name package-function))
                               (lambda (&rest _arguments)
                                 (push name package-calls)))))
               (list :return (init-org-ensure-org-version)
                     :package-calls package-calls
                     :warnings (and (get-buffer "*Warnings*")
                                    (with-current-buffer "*Warnings*"
                                      (buffer-string)))))))))
    (should-not (plist-get result :return))
    (should-not (plist-get result :package-calls))
    (should (string-match-p "다시 시작" (or (plist-get result :warnings) "")))))

(ert-deftest init-org-test-dashboard-renders ()
  (skip-unless (init-org-test--packages-ready-p))
  (let ((working-directory (make-temp-file "init-org-test-jira-" t)))
    (unwind-protect
        (progn
          (init-org-test--write-jira-file working-directory)
          (let* ((result
                  (init-org-test--call-in-fresh-emacs
                   `(progn
                      (test-helper-initialize-packages)
                      (require 'init-coding)
                      (init-coding-setup)
                      (setq org-jira-working-dir ,working-directory)
                      (require 'init-org)
                      (init-org-jira-dashboard)
                      (list :agenda-text
                            (with-current-buffer org-agenda-buffer-name
                              (buffer-substring-no-properties (point-min) (point-max)))
                            :agenda-files org-agenda-files))))
                 (agenda-text (plist-get result :agenda-text)))
            ;; 일반 에이전다(C-c a 등)에도 org-jira 디렉터리가 포함됨.
            (should (member working-directory (plist-get result :agenda-files)))
            (should (string-match-p "열린 이슈" agenda-text))
            (should (string-match-p "오늘 일정" agenda-text))
            (should (string-match-p "최근 7일 시간 기록" agenda-text))
            ;; org-super-agenda가 열린 이슈를 Jira 상태별로 묶음.
            (should (string-match-p "status: In Progress" agenda-text))
            ;; 열린 이슈는 세 블록(열린 이슈, 오늘 일정, 최근 시간 기록)에 모두 나옴.
            (should (<= 3 (init-org-test--count-matches "대시보드 확인용 열린 이슈"
                                                        agenda-text)))
            ;; 끝났고 최근 7일 안에 시간 기록도 없는 이슈는 나오지 않음.
            (should (= 0 (init-org-test--count-matches "오래전에 끝난 이슈"
                                                       agenda-text)))))
      (delete-directory working-directory t))))

(ert-deftest init-org-test-dashboard-without-issue-files-explains ()
  ;; 동기화된 이슈 파일이 없으면 빈 화면 대신 동기화 방법을 안내함.
  (skip-unless (init-org-test--packages-ready-p))
  (let ((working-directory (make-temp-file "init-org-test-empty-jira-" t)))
    (unwind-protect
        (let ((result
               (init-org-test--call-in-fresh-emacs
                `(progn
                   (test-helper-initialize-packages)
                   (setq org-jira-working-dir ,working-directory)
                   (require 'init-org)
                   (condition-case dashboard-error
                       (progn (init-org-jira-dashboard) :no-error)
                     (user-error (error-message-string dashboard-error)))))))
          (should (stringp result))
          (should (string-match-p "C-c j g" result)))
      (delete-directory working-directory t))))

(ert-deftest init-org-test-menu-suffixes ()
  (skip-unless (init-org-test--packages-ready-p))
  (let ((result
         (init-org-test--call-in-fresh-emacs
          '(progn
             (test-helper-initialize-packages)
             (require 'init-org)
             (require 'emacs-jira-bridge-menu)
             ;; 모듈을 다시 로드해도 메뉴 항목이 중복되지 않아야 함.
             (load "init-org" nil t)
             (let ((menu-text (format "%S" (get 'emacs-jira-menu 'transient--layout))))
               (list :dashboard (transient-get-suffix 'emacs-jira-menu "a")
                     :worklog (transient-get-suffix 'emacs-jira-menu "t")
                     :dashboard-count
                     (let ((count 0) (start 0))
                       (while (string-match ":key \"a\"" menu-text start)
                         (setq count (1+ count) start (match-end 0)))
                       count)))))))
    (should (eq 'init-org-jira-dashboard
                (plist-get (cdr (plist-get result :dashboard)) :command)))
    (should (eq 'init-org-send-worklogs
                (plist-get (cdr (plist-get result :worklog)) :command)))
    (should (= 1 (plist-get result :dashboard-count)))))

(ert-deftest init-org-test-clock-persist ()
  (skip-unless (init-org-test--packages-ready-p))
  (let ((result
         (init-org-test--call-in-fresh-emacs
          '(progn
             (test-helper-initialize-packages)
             (require 'init-org)
             (require 'org)
             (list :persist org-clock-persist
                   :load-on-org-mode (and (memq 'org-clock-load org-mode-hook) t)
                   :save-on-exit (and (memq 'org-clock-save kill-emacs-hook) t))))))
    (should (eq 'history (plist-get result :persist)))
    (should (plist-get result :load-on-org-mode))
    (should (plist-get result :save-on-exit))))

(ert-deftest init-org-test-child-prefers-newer-source ()
  ;; 자식 Emacs가 오래된 .elc 대신 수정된 .el을 로드해야, 모듈을 고친 뒤에도 테스트가
  ;; 옛 컴파일 결과로 통과하는 일이 없음.
  (let ((library-directory (make-temp-file "init-org-test-lib-" t)))
    (unwind-protect
        (let ((source-file (expand-file-name "init-org-test-stale.el" library-directory))
              (coding-system-for-write 'utf-8-unix))
          (with-temp-file source-file
            (insert ";;; init-org-test-stale.el --- 테스트용 -*- lexical-binding: t; -*-\n"
                    "(defun init-org-test-stale-value () 'old)\n"
                    "(provide 'init-org-test-stale)\n"))
          (should (byte-compile-file source-file))
          (with-temp-file source-file
            (insert ";;; init-org-test-stale.el --- 테스트용 -*- lexical-binding: t; -*-\n"
                    "(defun init-org-test-stale-value () 'new)\n"
                    "(provide 'init-org-test-stale)\n"))
          ;; .elc를 .el보다 확실히 오래된 파일로 만듦.
          (set-file-times (byte-compile-dest-file source-file) (time-subtract nil 60))
          (should (eq 'new
                      (init-org-test--call-in-fresh-emacs
                       `(progn
                          (add-to-list 'load-path ,library-directory)
                          (require 'init-org-test-stale)
                          (init-org-test-stale-value))))))
      (delete-directory library-directory t))))

(ert-deftest init-org-test-installs-org-when-missing ()
  ;; elpa/에 Org가 없고 Org도 로드되지 않은 상태에서 모듈을 로드하면 아카이브의 Org를
  ;; 설치해야 함. 네트워크 대신 로컬 패키지 아카이브를 씀. org-ql 등의 설치는 이
  ;; 테스트의 대상이 아니므로 use-package-ensure-function으로 건너뜀.
  (let ((archive-directory (make-temp-file "init-org-test-archive-" t))
        (package-directory (make-temp-file "init-org-test-elpa-" t)))
    (unwind-protect
        (progn
          (init-org-test--write-local-org-archive archive-directory)
          (let ((result
                 (init-org-test--call-in-fresh-emacs
                  `(progn
                     (setq package-user-dir ,package-directory
                           package-gnupghome-dir ,(expand-file-name "gnupg" package-directory)
                           package-archives '(("local" . ,(file-name-as-directory
                                                           archive-directory)))
                           use-package-ensure-function #'ignore)
                     (package-initialize)
                     (require 'init-org)
                     (list :installed (let ((org-description (cadr (assq 'org package-alist))))
                                        (and org-description
                                             (package-version-join
                                              (package-desc-version org-description))))
                           :org-loaded (featurep 'org)
                           :warnings (and (get-buffer "*Warnings*")
                                          (with-current-buffer "*Warnings*"
                                            (buffer-string))))))))
            (should (equal init-org-test--minimum-org-version (plist-get result :installed)))
            (should-not (plist-get result :org-loaded))
            (should-not (plist-get result :warnings))))
      (delete-directory archive-directory t)
      (delete-directory package-directory t))))

(ert-deftest init-org-test-keeps-user-agenda-command ()
  ;; 사용자가 이미 "j" 에이전다 명령을 두었으면 지우지 않고, 대시보드는 C-c j a로 그대로 열림.
  (skip-unless (init-org-test--packages-ready-p))
  (let ((working-directory (make-temp-file "init-org-test-jira-" t)))
    (unwind-protect
        (progn
          (init-org-test--write-jira-file working-directory)
          (let ((result
                 (init-org-test--call-in-fresh-emacs
                  `(progn
                     (test-helper-initialize-packages)
                     (require 'init-coding)
                     (init-coding-setup)
                     (setq org-jira-working-dir ,working-directory
                           org-agenda-custom-commands '(("j" "My own j" todo "TODO")))
                     (require 'init-org)
                     (require 'org-agenda)
                     (let ((command-after-load (assoc "j" org-agenda-custom-commands)))
                       (init-org-jira-dashboard)
                       (list :command-after-load command-after-load
                             :command-after-dashboard (assoc "j" org-agenda-custom-commands)
                             :agenda-text
                             (with-current-buffer org-agenda-buffer-name
                               (buffer-substring-no-properties (point-min) (point-max)))))))))
            (should (equal '("j" "My own j" todo "TODO") (plist-get result :command-after-load)))
            (should (equal '("j" "My own j" todo "TODO")
                           (plist-get result :command-after-dashboard)))
            (should (string-match-p "열린 이슈" (plist-get result :agenda-text)))
            (should (string-match-p "최근 7일 시간 기록" (plist-get result :agenda-text)))))
      (delete-directory working-directory t))))

(ert-deftest init-org-test-worklog-from-dashboard ()
  ;; 대시보드(C-c j a)의 이슈 줄에서 C-c j t를 누르면 그 이슈의 시간 기록이 Jira 작업
  ;; 로그로 전송되어야 함. 실제 HTTP 요청을 가짜 Jira 서버로 받아 확인함.
  (skip-unless (and (init-org-test--packages-ready-p)
                    (test-helper-package-available-p 'org-jira)
                    (executable-find "python")))
  (let ((working-directory (make-temp-file "init-org-test-jira-" t))
        (child-result nil))
    (unwind-protect
        (progn
          (init-org-test--write-jira-file working-directory)
          (let* ((requests
                  (init-org-test--call-with-fake-jira-server
                   (lambda (server-url)
                     (setq child-result
                           (init-org-test--call-in-fresh-emacs
                            `(progn
                               (test-helper-initialize-packages)
                               (require 'init-coding)
                               (init-coding-setup)
                               (setq org-jira-working-dir ,working-directory
                                     jiralib-url ,server-url
                                     jiralib-token '("Authorization" . "Bearer test-token"))
                               (require 'init-org)
                               (init-org-jira-dashboard)
                               (with-current-buffer org-agenda-buffer-name
                                 ;; 첫 이슈 줄(열린 이슈 블록의 PROJ-1)로 이동함.
                                 (goto-char (point-min))
                                 (while (and (not (eobp))
                                             (not (get-text-property (point) 'org-hd-marker)))
                                   (forward-line 1))
                                 (call-interactively #'init-org-send-worklogs))
                               :sent))))))
                 (worklog-post
                  (seq-find (lambda (request)
                              (and (equal "POST" (plist-get request :method))
                                   (equal "/rest/api/2/issue/PROJ-1/worklog"
                                          (plist-get request :path))))
                            requests)))
            (should (eq :sent child-result))
            (should worklog-post)
            (should (= 3600 (plist-get (json-parse-string (plist-get worklog-post :body)
                                                          :object-type 'plist)
                                       :timeSpentSeconds)))))
      (delete-directory working-directory t))))

(ert-deftest init-org-test-worklog-outside-issue-explains ()
  ;; 이슈가 아닌 곳에서 C-c j t를 누르면 오류나 org-element 경고 대신 실행할 곳을 안내함.
  (skip-unless (and (init-org-test--packages-ready-p)
                    (test-helper-package-available-p 'org-jira)))
  (let ((result
         (init-org-test--call-in-fresh-emacs
          '(progn
             (test-helper-initialize-packages)
             (require 'init-org)
             (let ((plain-buffer-message
                    (with-temp-buffer
                      (condition-case worklog-error
                          (progn (call-interactively #'init-org-send-worklogs) :no-error)
                        (user-error (error-message-string worklog-error)))))
                   (org-note-message
                    (with-temp-buffer
                      (org-mode)
                      (insert "* Note\n** Sub note\nbody\n")
                      (condition-case worklog-error
                          (progn (call-interactively #'init-org-send-worklogs) :no-error)
                        (user-error (error-message-string worklog-error))))))
               (list :plain plain-buffer-message
                     :org-note org-note-message
                     :warnings (and (get-buffer "*Warnings*")
                                    (with-current-buffer "*Warnings*"
                                      (buffer-string)))))))))
    (should (stringp (plist-get result :plain)))
    (should (string-match-p "C-c j a" (plist-get result :plain)))
    (should (stringp (plist-get result :org-note)))
    (should-not (plist-get result :warnings))))

(ert-deftest init-org-test-first-run-installs-signed-org ()
  ;; 빈 elpa/에서 모듈을 로드하면 GNU ELPA의 서명을 확인한 Org를 설치해야 함.
  ;; 네트워크가 필요하고 오래 걸리므로 EMACS_TEST_NETWORK=1일 때만 실행함.
  ;; 이 테스트는 모듈만 로드하며 init.el의 순서(jira·org-jira를 먼저 설치)는 재현하지 않음.
  ;; 그 순서에서는 org-jira 컴파일이 내장 Org를 먼저 로드하므로, 처음 시작에서는 재시작
  ;; 안내 경고가 나오고 Org는 다음 시작에서 설치됨(init.el 순서는 코디네이터 소관).
  :tags '(:network)
  (skip-unless (equal (getenv "EMACS_TEST_NETWORK") "1"))
  (let ((package-directory (make-temp-file "init-org-test-first-run-" t)))
    (unwind-protect
        (let ((result
               (init-org-test--call-in-fresh-emacs
                `(progn
                   (setq package-user-dir ,package-directory
                         package-gnupghome-dir ,(expand-file-name "gnupg" package-directory))
                   (add-to-list 'package-archives
                                '("melpa" . "https://melpa.org/packages/") t)
                   (package-initialize)
                   (require 'init-org)
                   (require 'org)
                   (list :version (org-version)
                         :library (locate-library "org")
                         :signed (directory-files ,package-directory nil
                                                  "\\`org-[0-9.]+\\.signed\\'")
                         :org-ql (and (locate-library "org-ql") t)
                         :org-super-agenda (and (locate-library "org-super-agenda") t)
                         :warnings (and (get-buffer "*Warnings*")
                                        (with-current-buffer "*Warnings*"
                                          (buffer-string))))))))
          (should-not (plist-get result :warnings))
          (should (version<= init-org-test--minimum-org-version (plist-get result :version)))
          (should (file-in-directory-p (plist-get result :library) package-directory))
          (should (plist-get result :signed))
          (should (plist-get result :org-ql))
          (should (plist-get result :org-super-agenda)))
      (delete-directory package-directory t))))

(provide 'init-org-test)
