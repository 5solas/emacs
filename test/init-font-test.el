;;; init-font-test.el --- init-font 모듈 테스트 -*- lexical-binding: t; coding: utf-8; -*-

;; batch 모드에는 그래픽 프레임이 없으므로 기본값, 무동작, M-x 안내, 훅 등록만 확인함.
;; 실제 글꼴 적용은 GUI Emacs를 잠깐 띄워 확인하는 :gui 태그 테스트가 담당하며,
;; 화면이 뜨므로 환경 변수 EMACS_TEST_GUI=1일 때만 실행함. :gui 테스트는 글꼴이
;; 설치되지 않은 PC에서는 건너뜀(batch의 `find-font'는 항상 nil이므로 GUI에서 확인).

(require 'ert)
(load (expand-file-name "test-helper.el"
                        (file-name-directory (or load-file-name buffer-file-name)))
      nil t)
;; 시작 시 컴파일된 .elc가 수정된 .el보다 낡았으면 .el을 로드함.
(let ((load-prefer-newer t))
  (require 'init-font nil t))

(ert-deftest init-font-test-defaults ()
  (should (equal (default-value 'init-font-family) "Monoplex KR Nerd Font"))
  (should (equal (default-value 'init-font-height) 110))
  ;; custom.el에서 덮어쓴 값이 아니라 defcustom에 선언된 표준값도 같아야 함.
  (should (equal (eval (car (get 'init-font-family 'standard-value)) t)
                 "Monoplex KR Nerd Font"))
  (should (equal (eval (car (get 'init-font-height 'standard-value)) t) 110)))

(ert-deftest init-font-test-noop-without-graphic-frame ()
  (skip-unless (not (display-graphic-p)))
  (let ((family-before (face-attribute 'default :family))
        (frame-alist-before (copy-tree default-frame-alist)))
    (should-not (init-font-apply))
    (should-not (init-font-apply (selected-frame)))
    ;; 그래픽 프레임이 아니면 face와 새 프레임 설정을 건드리지 않아야 함.
    (should (equal (face-attribute 'default :family) family-before))
    (should (equal default-frame-alist frame-alist-before))))

(defun init-font-test--messages-since (start)
  "*Messages* 버퍼에서 START 위치 이후에 기록된 내용을 반환한다."
  (with-current-buffer (messages-buffer)
    (buffer-substring-no-properties (min start (point-max)) (point-max))))

(ert-deftest init-font-test-interactive-reports-reason ()
  ;; M-x로 실행했는데 적용하지 못했으면 이유를 알려야 함. 훅에서 부를 때는 조용히 넘어감.
  (skip-unless (not (display-graphic-p)))
  (let ((start (with-current-buffer (messages-buffer) (point-max))))
    (should-not (init-font-apply))
    (should (string-empty-p (init-font-test--messages-since start)))
    (should-not (call-interactively #'init-font-apply))
    (should (string-match-p "그래픽 프레임" (init-font-test--messages-since start)))))

(ert-deftest init-font-test-hooked-for-new-frames ()
  ;; 데몬에서 emacsclient -c로 만든 프레임에도 적용되도록 새 프레임 훅에 연결됨.
  ;; batch에는 그래픽 프레임이 없어 아직 적용 전이므로 훅이 남아 있어야 함.
  (skip-unless (not (display-graphic-p)))
  (should (memq #'init-font-apply after-make-frame-functions)))

(defun init-font-test--run-gui (arguments form)
  "GUI Emacs를 ARGUMENTS로 띄워 시작이 끝난 뒤 FORM의 값을 받아 반환한다.
값은 임시 파일로 전달하며, FORM에서 오류가 나면 (error 메시지)를 반환한다."
  (let* ((temporary-directory (make-temp-file "init-font-test-" t))
         (result-file (expand-file-name "result.eld" temporary-directory))
         (result-form
          ;; 오류가 나도 GUI 창이 남지 않도록 항상 종료하고, 오류 내용은 결과 파일에 남김.
          `(unwind-protect
               (with-temp-file ,result-file
                 (let ((print-escape-multibyte t))
                   (prin1 (condition-case gui-error
                              ,form
                            (error (list 'error (error-message-string gui-error))))
                          (current-buffer))))
             (kill-emacs 0)))
         (gui-process
          (make-process
           :name "init-font-test-gui"
           :command (append (list (expand-file-name invocation-name invocation-directory))
                            arguments
                            (list "--eval"
                                  ;; 명령줄 인자는 Windows ANSI 코드페이지로 변환되므로
                                  ;; 한글을 \uXXXX로 이스케이프해 ASCII로 넘김.
                                  (let ((print-escape-multibyte t))
                                    (prin1-to-string result-form))))
           :buffer nil
           :noquery t)))
    (unwind-protect
        (progn
          ;; 패키지 설치 확인과 user-lisp 컴파일까지 기다리되, 멈추면 3분 뒤 포기함.
          (with-timeout (180 (error "GUI Emacs가 시간 안에 끝나지 않음"))
            (while (process-live-p gui-process)
              (accept-process-output gui-process 0.5)))
          (should (file-exists-p result-file))
          (with-temp-buffer
            (insert-file-contents result-file)
            (car (read-from-string (buffer-string)))))
      (when (process-live-p gui-process)
        (delete-process gui-process))
      (delete-directory temporary-directory t))))

(defconst init-font-test--font-installed-form
  '(and (find-font (font-spec :family "Monoplex KR Nerd Font")) t)
  "글꼴이 설치되어 있는지 GUI Emacs 안에서 확인하는 폼.")

(defconst init-font-test--hangul-family-form
  '(lambda (face)
     (format "%s" (font-get (font-at 0 nil (propertize (string #xD55C) 'face face))
                            :family)))
  "FACE로 꾸민 한글 문자 한(U+D55C)을 실제로 그리는 글꼴 family를 반환하는 함수 폼.")

(ert-deftest init-font-test-real-gui ()
  :tags '(:gui)
  (skip-unless (equal (getenv "EMACS_TEST_GUI") "1"))
  (skip-unless (eq system-type 'windows-nt))
  (let ((result
         (init-font-test--run-gui
          (list (concat "--init-directory=" test-helper-project-root))
          `(let ((hangul-family ,init-font-test--hangul-family-form)
                 (warnings-before (let ((buffer (get-buffer "*Warnings*")))
                                    (and buffer (with-current-buffer buffer
                                                  (buffer-string)))))
                 (messages-start (with-current-buffer (messages-buffer) (point-max))))
             (list
              :font-installed ,init-font-test--font-installed-form
              :graphic (display-graphic-p)
              :default (face-attribute 'default :family)
              :fixed-pitch (face-attribute 'fixed-pitch :family)
              :hangul (funcall hangul-family 'default)
              :latin (format "%s" (font-get (font-at 0 nil "a") :family))
              ;; 한글이 없는 글꼴(Courier New)로 꾸민 한글도 한글 fontset에 따라
              ;; 이 글꼴로 그려야 함. default face만 바꾸고 fontset을 빼면 실패함.
              :hangul-in-courier (funcall hangul-family '(:family "Courier New"))
              ;; 이미 적용했으므로 새 프레임 훅에서는 빠져 있어야 함.
              :still-hooked (and (memq #'init-font-apply after-make-frame-functions) t)
              ;; 그래픽 프레임이라도 글꼴이 없으면 경고 없이 nil이어야 하고,
              ;; M-x로 실행했을 때만 이유를 알림.
              :missing-font (let ((init-font-family "No Such Font XYZ"))
                              (list (init-font-apply)
                                    (call-interactively #'init-font-apply)))
              :missing-font-message
              (and (string-match-p "No Such Font XYZ"
                                   (with-current-buffer (messages-buffer)
                                     (buffer-substring-no-properties
                                      messages-start (point-max))))
                   t)
              :warnings-changed
              (not (equal warnings-before
                          (let ((buffer (get-buffer "*Warnings*")))
                            (and buffer (with-current-buffer buffer
                                          (buffer-string)))))))))))
    (should-not (eq (car-safe result) 'error))
    (skip-unless (plist-get result :font-installed))
    (should (equal result
                   '(:font-installed t :graphic t
                     :default "Monoplex KR Nerd Font"
                     :fixed-pitch "Monoplex KR Nerd Font"
                     :hangul "Monoplex KR Nerd Font"
                     :latin "Monoplex KR Nerd Font"
                     :hangul-in-courier "Monoplex KR Nerd Font"
                     :still-hooked nil
                     :missing-font (nil nil)
                     :missing-font-message t
                     :warnings-changed nil)))))

(ert-deftest init-font-test-new-frame-keeps-user-changes ()
  ;; 시작 후 사용자가 바꾼 글꼴과 크기(C-x C-M-+ 등)는 새 프레임이나 자식 프레임
  ;; (corfu 같은 팝업)이 생겨도 되돌아가지 않아야 함.
  :tags '(:gui)
  (skip-unless (equal (getenv "EMACS_TEST_GUI") "1"))
  (skip-unless (eq system-type 'windows-nt))
  (let ((result
         (init-font-test--run-gui
          (list "-Q" "-L" (expand-file-name "user-lisp" test-helper-project-root)
                "--eval" "(setq load-prefer-newer t)"
                "-l" "init-font")
          `(let ((original-frame (selected-frame))
                 (heights nil)
                 (families nil))
             (set-face-attribute 'default nil :height 150)
             (let ((new-frame (make-frame '((visibility . nil))))
                   (child-frame (make-frame `((parent-frame . ,original-frame)
                                              (visibility . nil)))))
               (setq heights
                     (list (face-attribute 'default :height original-frame)
                           (face-attribute 'default :height t)
                           (face-attribute 'default :height new-frame)
                           (face-attribute 'default :height child-frame)))
               (delete-frame child-frame)
               (delete-frame new-frame))
             (set-face-attribute 'default nil :family "Consolas")
             (let ((new-frame (make-frame '((visibility . nil)))))
               (setq families
                     (list (face-attribute 'default :family original-frame)
                           (face-attribute 'default :family new-frame)))
               (delete-frame new-frame))
             (list :font-installed ,init-font-test--font-installed-form
                   :heights heights
                   :families families)))))
    (should-not (eq (car-safe result) 'error))
    (skip-unless (plist-get result :font-installed))
    (let ((heights (plist-get result :heights)))
      ;; 원래 프레임, 전역 기본값, 새 프레임, 자식 프레임 모두 처음 크기(110)로
      ;; 돌아가지 않고 바꾼 크기 150을 유지해야 함. 프레임별 높이는 실제 글꼴의
      ;; 픽셀 크기에 맞춰 반올림되므로(150 -> 151 등) 약간의 차이는 허용함.
      (should (= (length heights) 4))
      (should (= (nth 1 heights) 150))
      (dolist (height heights)
        (should (<= 148 height 152))))
    (should (equal (plist-get result :families) '("Consolas" "Consolas")))))

(defun init-font-test--wait-for-process (process seconds)
  "PROCESS가 끝날 때까지 최대 SECONDS초 기다린다. 끝났으면 t를 반환한다."
  (with-timeout (seconds nil)
    (while (process-live-p process)
      (accept-process-output process 0.2))
    t))

(defun init-font-test--run-emacsclient (server-file &rest arguments)
  "SERVER-FILE 서버에 emacsclient를 ARGUMENTS로 실행하고 표준 출력을 반환한다.
데몬이 멈춰도 테스트가 끝나도록 30초 뒤에는 포기하고 nil을 반환한다."
  (let* ((output-buffer (generate-new-buffer " *init-font-test-client*"))
         (error-buffer (generate-new-buffer " *init-font-test-client-stderr*"))
         (client-process
          (make-process
           :name "init-font-test-client"
           :command (append (list (expand-file-name "emacsclient" invocation-directory)
                                  "-f" server-file)
                            arguments)
           :buffer output-buffer
           :stderr error-buffer
           :noquery t)))
    (unwind-protect
        (when (and (init-font-test--wait-for-process client-process 30)
                   (eq (process-exit-status client-process) 0))
          (with-current-buffer output-buffer (buffer-string)))
      (when (process-live-p client-process)
        (delete-process client-process))
      (kill-buffer output-buffer)
      (kill-buffer error-buffer))))

(ert-deftest init-font-test-daemon-client-frame ()
  ;; 데몬에는 시작 시 그래픽 프레임이 없으므로 emacsclient -c 프레임에서 훅으로 적용됨.
  ;; 훅 안에서 프레임 전용 fontset을 바꾸면 그 프레임에서 한글 글꼴을 찾을 때
  ;; Emacs가 abort하는 문제가 있었으므로, 프레임을 만들자마자 한글 글꼴을 확인함.
  :tags '(:gui)
  (skip-unless (equal (getenv "EMACS_TEST_GUI") "1"))
  (skip-unless (eq system-type 'windows-nt))
  (let* ((server-directory
          (file-name-as-directory (make-temp-file "init-font-test-server-" t)))
         (server-file (expand-file-name "init-font-test" server-directory))
         (client-frame-form
          (format "(list %S (display-graphic-p) (face-attribute 'default :family) (format \"%%s\" (font-get (font-at 0 nil (string #xD55C)) :family)) (and (memq #'init-font-apply after-make-frame-functions) t))"
                  init-font-test--font-installed-form))
         (daemon-process
          (make-process
           :name "init-font-test-daemon"
           :command (list (expand-file-name invocation-name invocation-directory)
                          "-Q" "-L" (expand-file-name "user-lisp" test-helper-project-root)
                          ;; GUI 테스트의 전체 시작이 user-lisp/를 컴파일해 둔 .elc가
                          ;; 수정된 .el보다 낡았으면 .el을 로드하도록 함.
                          "--eval" (format "(setq load-prefer-newer t server-auth-dir %S server-use-tcp t)"
                                           server-directory)
                          "-l" "init-font"
                          "--fg-daemon=init-font-test")
           :buffer nil
           :noquery t)))
    (unwind-protect
        (progn
          (with-timeout (60 (error "데몬 서버 파일이 생기지 않음"))
            (while (not (file-exists-p server-file))
              (accept-process-output daemon-process 0.2)))
          ;; 클라이언트 프레임 전에는 그래픽 프레임이 없으므로 적용하지 않고 훅에 남아 있어야 함.
          (let ((output (init-font-test--run-emacsclient
                         server-file "-e"
                         "(list (display-graphic-p) (and (memq #'init-font-apply after-make-frame-functions) t) (face-attribute 'default :family t))")))
            (should output)
            (let ((before-client (car (read-from-string output))))
              (should (equal (butlast before-client) '(nil t)))
              (should-not (equal (car (last before-client)) "Monoplex KR Nerd Font"))))
          (let ((output (init-font-test--run-emacsclient
                         server-file "-c" "-n" "-e" client-frame-form)))
            ;; 데몬이 abort하면 emacsclient가 결과 없이 끝나므로 빈 출력이 됨.
            (should (and output (not (string-empty-p output))))
            (let ((first-client (car (read-from-string output))))
              (skip-unless (car first-client))
              ;; 첫 클라이언트 프레임에서 적용한 뒤에는 훅에서 빠짐.
              (should (equal first-client
                             '(t t "Monoplex KR Nerd Font" "Monoplex KR Nerd Font" nil)))))
          ;; 훅에서 빠진 뒤에 만든 두 번째 클라이언트 프레임도 같은 글꼴을 이어받아야 함.
          (let ((output (init-font-test--run-emacsclient
                         server-file "-c" "-n" "-e" client-frame-form)))
            (should output)
            (should (equal (car (read-from-string output))
                           '(t t "Monoplex KR Nerd Font" "Monoplex KR Nerd Font" nil))))
          ;; abort하지 않았다면 데몬은 계속 응답해야 함.
          (should (init-font-test--run-emacsclient server-file "-e" "(emacs-pid)")))
      (init-font-test--run-emacsclient server-file "-e" "(kill-emacs 0)")
      (unless (init-font-test--wait-for-process daemon-process 10)
        (delete-process daemon-process))
      (delete-directory server-directory t))))

;; 글꼴 프리셋: 영문·한글을 한 글꼴로 맞추는 코딩 글꼴 중에서 고름.

(ert-deftest init-font-test-presets-default ()
  (should (equal (default-value 'init-font-presets)
                 '("Monoplex KR Nerd Font" "Jetendard" "Yeomil Mono" "Source Han Mono K")))
  (should (equal (eval (car (get 'init-font-presets 'standard-value)) t)
                 '("Monoplex KR Nerd Font" "Jetendard" "Yeomil Mono" "Source Han Mono K")))
  (should (equal (default-value 'init-font-family) "Monoplex KR Nerd Font")))

(ert-deftest init-font-test-available-filters ()
  (cl-letf (((symbol-function 'find-font)
             (lambda (spec &optional _frame)
               (and (equal (font-get spec :family) 'Jetendard) 'found))))
    (should (equal (init-font-available-presets) '("Jetendard")))))

(ert-deftest init-font-test-select-applies-and-saves ()
  (let ((init-font-family "Monoplex KR Nerd Font")
        (saved nil))
    (cl-letf (((symbol-function 'init-font-apply) (lambda (&rest _) t))
              ((symbol-function 'customize-save-variable)
               (lambda (&rest arguments) (push arguments saved))))
      (init-font-select "Yeomil Mono")
      (should (equal init-font-family "Yeomil Mono"))
      (should (equal saved '((init-font-family "Yeomil Mono")))))))

(ert-deftest init-font-test-select-failure-not-saved ()
  (let ((init-font-family "Monoplex KR Nerd Font")
        (saved nil))
    (cl-letf (((symbol-function 'init-font-apply) (lambda (&rest _) nil))
              ((symbol-function 'customize-save-variable)
               (lambda (&rest arguments) (push arguments saved))))
      (should-error (init-font-select "Yeomil Mono") :type 'user-error)
      (should-not saved)
      (should (equal init-font-family "Monoplex KR Nerd Font")))))

(ert-deftest init-font-test-select-no-presets-installed ()
  (skip-unless (not (display-graphic-p)))
  (let ((saved nil))
    (cl-letf (((symbol-function 'customize-save-variable)
               (lambda (&rest arguments) (push arguments saved))))
      (should-error (call-interactively #'init-font-select) :type 'user-error)
      (should-not saved))))

(ert-deftest init-font-test-presets-real-gui ()
  ;; 설치된 각 프리셋으로 적용하면 영문과 한글을 모두 그 글꼴로 그려야 함.
  :tags '(:gui)
  (skip-unless (equal (getenv "EMACS_TEST_GUI") "1"))
  (skip-unless (eq system-type 'windows-nt))
  (let ((result
         (init-font-test--run-gui
          (list "-Q" "-L" (expand-file-name "user-lisp" test-helper-project-root)
                "--eval" "(setq load-prefer-newer t)"
                "-l" "init-font")
          `(let ((hangul-family ,init-font-test--hangul-family-form)
                 (rows nil))
             (dolist (family (init-font-available-presets))
               (let ((init-font-family family))
                 (init-font-apply)
                 (push (list family
                             (face-attribute 'default :family)
                             (funcall hangul-family 'default)
                             (format "%s" (font-get (font-at 0 nil "a") :family)))
                       rows)))
             (list :presets (init-font-available-presets)
                   :rows (nreverse rows))))))
    (should-not (eq (car-safe result) 'error))
    (skip-unless (plist-get result :presets))
    (dolist (row (plist-get result :rows))
      (let ((family (car row)))
        (should (equal (nth 1 row) family))
        ;; Windows는 Source Han Mono K를 지역화한 이름("@본모노")으로 알려
        ;; 주므로(face의 family는 그대로임) 실제로 그리는 글꼴은 이름을 느슨하게 비교함.
        (dolist (drawn (nthcdr 2 row))
          (should (if (equal family "Source Han Mono K")
                      (string-match-p "\\`@?\\(Source Han Mono K\\|본모노\\)\\'" drawn)
                    (equal drawn family))))))))

(provide 'init-font-test)
