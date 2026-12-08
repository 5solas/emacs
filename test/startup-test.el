;;; startup-test.el --- 시작 시간 단축 회귀 테스트 -*- lexical-binding: t; coding: utf-8; -*-

;; 실제 init.el을 하위 Emacs에서 실행한 뒤 식을 평가해 시작 직후의 상태를 확인함.
;; 시작 시 무거운 기능(transient, dired)이 로드되지 않았는지, 지연한 기능이 처음 쓸 때
;; 정상 동작하는지 본다. 식은 명령줄 인코딩(cp949) 문제를 피하려고 ASCII만 씀.

(require 'ert)
(load (expand-file-name "test-helper.el"
                        (file-name-directory (or load-file-name buffer-file-name)))
      nil t)

(defun startup-test--eval-after-init (form)
  "실제 init을 실행한 하위 Emacs에서 FORM을 평가하고 그 값을 반환한다.
실패하면 하위 프로세스 출력과 함께 테스트를 실패시킨다."
  (let ((result-file (make-temp-file "startup-test-result-")))
    (unwind-protect
        (with-temp-buffer
          (let* ((program-form
                  `(let ((startup-test--result ,form)
                         (coding-system-for-write 'utf-8-unix))
                     (with-temp-file ,result-file
                       (prin1 startup-test--result (current-buffer)))))
                 (exit-code
                  (call-process (expand-file-name invocation-name invocation-directory)
                                nil t nil
                                "--batch"
                                (concat "--init-directory="
                                        (directory-file-name test-helper-project-root))
                                "--user" ""
                                "--eval" (prin1-to-string program-form))))
            (unless (eql exit-code 0)
              (ert-fail (list "startup child failed" exit-code (buffer-string))))
            (with-temp-buffer
              (insert-file-contents result-file)
              (car (read-from-string (buffer-string))))))
      (delete-file result-file))))

(defvar startup-test--cache nil
  "한 번 평가한 하위 Emacs 결과. 시작 한 번이면 충분하므로 테스트들이 공유함.")

(defun startup-test--state ()
  "시작 직후 상태 plist를 반환한다. 처음 한 번만 하위 Emacs를 띄움."
  (or startup-test--cache
      (setq startup-test--cache
            (startup-test--eval-after-init
             '(let ((state
                     (list :transient (featurep 'transient)
                           :dired (featurep 'dired)
                           :citre (featurep 'citre)
                           :eglot (featurep 'eglot)
                           :xref (featurep 'xref)
                           :agent-shell (featurep 'agent-shell)
                           :firefox (and (boundp 'browse-url-firefox-program)
                                         browse-url-firefox-program)
                           :chrome (and (boundp 'browse-url-chrome-program)
                                        browse-url-chrome-program)
                           :chromium (and (boundp 'browse-url-chromium-program)
                                          browse-url-chromium-program)
                           :text (and (boundp 'browse-url-text-browser)
                                      browse-url-text-browser)
                           :jira-key (keymap-global-lookup "C-c j")
                           :agent-key (keymap-global-lookup "C-c a"))))
                (require 'browse-url)
                (append state (list :browser-function browse-url-browser-function)))))))

(defun startup-test--plain-browser-function ()
  "-Q로 띄운 Emacs의 `browse-url-browser-function' 값을 반환한다."
  (let ((result-file (make-temp-file "startup-test-plain-")))
    (unwind-protect
        (progn
          (call-process (expand-file-name invocation-name invocation-directory)
                        nil nil nil "-Q" "--batch" "--eval"
                        (prin1-to-string
                         `(progn (require 'browse-url)
                                 (with-temp-file ,result-file
                                   (prin1 browse-url-browser-function
                                          (current-buffer))))))
          (with-temp-buffer
            (insert-file-contents result-file)
            (car (read-from-string (buffer-string)))))
      (delete-file result-file))))

(ert-deftest startup-test-heavy-features-not-loaded ()
  (let ((state (startup-test--state)))
    (should-not (plist-get state :transient))
    (should-not (plist-get state :dired))
    ;; C/C++ 이어 찾기(init-tags)는 M-.를 처음 쓸 때 xref·citre를 로드함.
    (should-not (plist-get state :citre))
    (should-not (plist-get state :eglot))
    (should-not (plist-get state :xref))
    ;; 코딩 에이전트(init-agent)는 C-c a를 처음 쓸 때 agent-shell을 로드함.
    (should-not (plist-get state :agent-shell))
    (should (eq 'init-agent-start (plist-get state :agent-key)))))

(ert-deftest startup-test-browse-url-programs ()
  (let ((state (startup-test--state)))
    (should (equal "firefox" (plist-get state :firefox)))
    (should (equal "chromium" (plist-get state :chrome)))
    (should (equal "chromium" (plist-get state :chromium)))
    (should (equal "lynx" (plist-get state :text)))
    (should (equal (startup-test--plain-browser-function)
                   (plist-get state :browser-function)))))

(ert-deftest startup-test-jira-menu-still-works ()
  (should (eq 'emacs-jira-menu (plist-get (startup-test--state) :jira-key)))
  (let ((result
         (startup-test--eval-after-init
          '(progn
             (require 'emacs-jira-bridge-menu)
             (list :a (and (transient-get-suffix 'emacs-jira-menu "a") t)
                   :t (and (transient-get-suffix 'emacs-jira-menu "t") t)
                   :w (and (transient-get-suffix 'emacs-jira-menu "w") t))))))
    (should (plist-get result :a))
    (should (plist-get result :t))
    (should (plist-get result :w))))

(provide 'startup-test)
