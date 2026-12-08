;;; init-llm-test.el --- init-llm 모듈 테스트 -*- lexical-binding: t; coding: utf-8; -*-

;; 실제 게이트웨이에는 접속하지 않음. 가짜 주소와 임시 authinfo로 백엔드 구성과
;; 키 조회(요청 헤더)까지만 확인함.

(require 'ert)
(require 'auth-source)
(load (expand-file-name "test-helper.el"
                        (file-name-directory (or load-file-name buffer-file-name)))
      nil t)

(defvar gptel-backend)
(defvar gptel-model)
(defvar gptel--known-backends)
(defvar init-llm--backend)
(defvar init-llm--backend-settings)
(defvar init-llm-gateway-host)
(defvar init-llm-gateway-endpoint)
(defvar init-llm-gateway-models)
(defvar init-llm-gateway-protocol)

(defconst init-llm-test--guidance
  "LLM 게이트웨이 주소가 없습니다. custom.el에 init-llm-gateway-host를 설정하세요."
  "게이트웨이 주소가 없을 때 사용자에게 보여야 하는 안내 문구.")

(defun init-llm-test--require-module ()
  "gptel이 설치되어 있으면 init-llm을 로드하고, 없으면 테스트를 건너뛴다."
  (unless (test-helper-package-available-p 'gptel)
    (ert-skip "gptel이 설치되어 있지 않음"))
  ;; 시작 확인 등으로 남은 낡은 .elc 대신 현재 .el을 로드함.
  (let ((load-prefer-newer t))
    (require 'init-llm))
  (require 'gptel))

(defmacro init-llm-test--with-clean-state (&rest body)
  "gptel 전역 상태와 init-llm 설정을 테스트 안에서만 바꾸고 BODY를 실행한다."
  (declare (indent 0))
  `(let ((gptel-backend nil)
         (gptel-model nil)
         (gptel--known-backends gptel--known-backends)
         (init-llm--backend nil)
         (init-llm--backend-settings nil)
         (init-llm-gateway-host nil)
         (init-llm-gateway-endpoint "/v1/chat/completions")
         (init-llm-gateway-models nil)
         (init-llm-gateway-protocol "https"))
     ,@body))

(ert-deftest init-llm-test-no-host-gives-guidance ()
  ;; Review Focus 5: 주소가 없으면 스택 트레이스가 아니라 설정 방법을 알려 주는 user-error.
  (init-llm-test--require-module)
  (init-llm-test--with-clean-state
    (dolist (command '(init-llm-chat init-llm-send init-llm-rewrite init-llm-menu))
      (let ((caught (should-error (call-interactively command) :type 'user-error)))
        (should (equal (error-message-string caught) init-llm-test--guidance))))
    (should-error (init-llm-ensure-backend) :type 'user-error)
    (should-not (init-llm-setup-backend))
    ;; 주소가 없으면 gptel 백엔드 목록에 아무것도 등록하지 않음.
    (should-not (assoc "사내 게이트웨이" gptel--known-backends))))

(ert-deftest init-llm-test-backend-from-settings ()
  (init-llm-test--require-module)
  (init-llm-test--with-clean-state
    (setq init-llm-gateway-host "llm-gw.example.com"
          init-llm-gateway-endpoint "/api/v1/chat/completions"
          init-llm-gateway-models '(gw-model-a gw-model-b)
          init-llm-gateway-protocol "http")
    (let ((backend (init-llm-setup-backend)))
      (should (gptel-backend-p backend))
      (should (equal (gptel-backend-name backend) "사내 게이트웨이"))
      (should (equal (gptel-backend-host backend) "llm-gw.example.com"))
      (should (equal (gptel-backend-endpoint backend) "/api/v1/chat/completions"))
      (should (equal (gptel-backend-protocol backend) "http"))
      (should (equal (gptel-backend-models backend) '(gw-model-a gw-model-b)))
      (should (equal (gptel-backend-url backend)
                     "http://llm-gw.example.com/api/v1/chat/completions"))
      ;; gptel의 기본 백엔드와 모델이 게이트웨이와 그 첫 모델이 됨.
      (should (eq gptel-backend backend))
      (should (eq gptel-model 'gw-model-a))
      (should (eq (gptel-get-backend "사내 게이트웨이") backend))
      ;; 설정이 그대로면 기존 백엔드를 재사용하고, 바뀌면 새로 만듦.
      (should (eq (init-llm-ensure-backend) backend))
      (setq init-llm-gateway-models '(gw-model-c))
      (let ((rebuilt (init-llm-ensure-backend)))
        (should-not (eq rebuilt backend))
        (should (equal (gptel-backend-models rebuilt) '(gw-model-c)))
        (should (eq gptel-model 'gw-model-c))))))

(ert-deftest init-llm-test-key-from-authinfo ()
  (init-llm-test--require-module)
  (let ((authinfo-file (make-temp-file "init-llm-test-authinfo-")))
    (unwind-protect
        (init-llm-test--with-clean-state
          (with-temp-file authinfo-file
            (insert "machine other-host.example.com login apikey password wrong-key\n"
                    "machine llm-gw.example.com login apikey password test-key\n"))
          (let ((auth-sources (list authinfo-file))
                (auth-source-cache-expiry nil))
            (auth-source-forget-all-cached)
            (setq init-llm-gateway-host "llm-gw.example.com"
                  init-llm-gateway-models '(gw-model-a))
            (let ((backend (init-llm-setup-backend)))
              (should (gptel-backend-stream backend))
              ;; gptel이 요청을 보낼 때 쓰는 키와 Authorization 헤더를 그대로 확인함.
              (should (equal (gptel--get-api-key) "test-key"))
              (should (equal (funcall (gptel-backend-header backend) nil)
                             '(("Authorization" . "Bearer test-key"))))
              ;; 다른 백엔드가 활성이어도 게이트웨이 호스트의 키를 찾음.
              (let ((gptel-backend (gptel-make-openai "init-llm-test 다른 백엔드"
                                     :host "other-host.example.com")))
                (should (equal (funcall (gptel-backend-key backend)) "test-key"))))))
      (auth-source-forget-all-cached)
      (delete-file authinfo-file))))

(ert-deftest init-llm-test-missing-key-gives-guidance ()
  ;; authinfo에 게이트웨이 항목이 없으면 추가할 줄을 알려 주는 user-error를 냄.
  (init-llm-test--require-module)
  (let ((authinfo-file (make-temp-file "init-llm-test-authinfo-")))
    (unwind-protect
        (init-llm-test--with-clean-state
          (with-temp-file authinfo-file
            (insert "machine other-host.example.com login apikey password wrong-key
"))
          (let ((auth-sources (list authinfo-file))
                (auth-source-cache-expiry nil))
            (auth-source-forget-all-cached)
            (setq init-llm-gateway-host "llm-gw.example.com"
                  init-llm-gateway-models '(gw-model-a))
            (let* ((backend (init-llm-setup-backend))
                   (caught (should-error (funcall (gptel-backend-header backend) nil)
                                         :type 'user-error)))
              (should (string-match-p
                       (regexp-quote "machine llm-gw.example.com login apikey password <키>")
                       (error-message-string caught))))))
      (auth-source-forget-all-cached)
      (delete-file authinfo-file))))

(ert-deftest init-llm-test-base-url ()
  ;; 코딩 에이전트(init-agent)가 OPENAI_BASE_URL로 쓰는 게이트웨이 주소.
  (init-llm-test--require-module)
  (init-llm-test--with-clean-state
    (setq init-llm-gateway-host "llm-gw.example.com")
    (should (equal (init-llm-gateway-base-url) "https://llm-gw.example.com/v1"))
    (setq init-llm-gateway-endpoint "/api/v1/chat/completions")
    (should (equal (init-llm-gateway-base-url) "https://llm-gw.example.com/api/v1"))
    (setq init-llm-gateway-host nil)
    (should-not (init-llm-gateway-base-url))))

(ert-deftest init-llm-test-gateway-api-key ()
  (init-llm-test--require-module)
  (let ((authinfo-file (make-temp-file "init-llm-test-authinfo-")))
    (unwind-protect
        (init-llm-test--with-clean-state
          (with-temp-file authinfo-file
            (insert "machine llm-gw.example.com login apikey password sk-test\n"))
          (let ((auth-sources (list authinfo-file))
                (auth-source-cache-expiry nil))
            (auth-source-forget-all-cached)
            (setq init-llm-gateway-host "llm-gw.example.com")
            (should (equal (init-llm-gateway-api-key) "sk-test"))
            ;; 항목이 없으면 authinfo에 추가할 줄을 알려 줌.
            (setq init-llm-gateway-host "other-gw.example.com")
            (let ((caught (should-error (init-llm-gateway-api-key) :type 'user-error)))
              (should (string-match-p
                       (regexp-quote "machine other-gw.example.com login apikey password <키>")
                       (error-message-string caught))))
            ;; 주소가 없으면 설정 안내.
            (setq init-llm-gateway-host nil)
            (let ((caught (should-error (init-llm-gateway-api-key) :type 'user-error)))
              (should (equal (error-message-string caught) init-llm-test--guidance)))))
      (auth-source-forget-all-cached)
      (delete-file authinfo-file))))

;; Emacs 31은 init.el보다 먼저(패키지 활성화·MELPA 추가 전) user-lisp/를 byte-compile함.
;; 그래서 gptel 설치는 컴파일 시점이 아니라 모듈을 로드할 때 일어나야 함.
;; 실제 시작 순서를 별도 Emacs에서 재현하고, 네트워크 대신 로컬 패키지 저장소의
;; 가짜 gptel을 설치 대상으로 씀.

(defconst init-llm-test--source-file
  (expand-file-name "user-lisp/init-llm.el" test-helper-project-root)
  "테스트 대상 모듈 소스 경로.")

(defun init-llm-test--write-local-archive (archive-directory)
  "ARCHIVE-DIRECTORY에 가짜 gptel 0.0.1 하나만 있는 로컬 패키지 저장소를 만든다."
  (make-directory archive-directory t)
  (with-temp-file (expand-file-name "archive-contents" archive-directory)
    (prin1 '(1 (gptel . [(0 0 1) nil "init-llm 테스트용 가짜 gptel" single nil]))
           (current-buffer)))
  (with-temp-file (expand-file-name "gptel-0.0.1.el" archive-directory)
    (insert ";;; gptel.el --- 테스트용 -*- lexical-binding: t; -*-
"
            ";; Version: 0.0.1
"
            "(provide 'gptel)
"
            ";;; gptel.el ends here
")))

(defun init-llm-test--compile-then-load-in-child (work-directory)
  "WORK-DIRECTORY 아래에서 시작 순서(컴파일 → 패키지 활성화 → 로드)를 새 Emacs로 재현한다.
컴파일 직후 gptel 설치 여부와 로드 후 설치 여부를 목록으로 반환한다."
  (let* ((archive-directory (expand-file-name "archive/" work-directory))
         (package-directory (expand-file-name "elpa" work-directory))
         (compiled-file (expand-file-name "init-llm.elc" work-directory))
         (script-file (expand-file-name "child.el" work-directory))
         (child-form
          `(progn
             (setq package-user-dir ,package-directory
                   package-archives '(("local" . ,archive-directory))
                   package-check-signature nil
                   custom-file ,(expand-file-name "custom.el" work-directory))
             ;; prepare-user-lisp처럼 패키지를 활성화하기 전에 컴파일함.
             (let ((byte-compile-dest-file-function (lambda (_source) ,compiled-file)))
               (byte-compile-file ,init-llm-test--source-file))
             (let ((installed-at-compile
                    (and (file-expand-wildcards
                          (expand-file-name "gptel-*" ,package-directory))
                         t)))
               ;; init.el처럼 패키지를 활성화한 뒤 init-modules처럼 모듈을 로드함.
               (package-initialize)
               (load ,compiled-file nil t)
               (prin1 (list installed-at-compile
                            (and (package-installed-p 'gptel) t)))))))
    (init-llm-test--write-local-archive archive-directory)
    (with-temp-file script-file
      (let ((print-escape-multibyte t))
        (prin1 child-form (current-buffer))))
    (with-temp-buffer
      (let ((exit-code
             (call-process (expand-file-name invocation-name invocation-directory)
                           nil '(t nil) nil
                           "-Q" "--batch" "-l" script-file)))
        (unless (eq exit-code 0)
          (error "Child Emacs failed (%s): %s" exit-code (buffer-string)))
        (car (read-from-string
              (buffer-substring (save-excursion
                                  (goto-char (point-max))
                                  (backward-sexp)
                                  (point))
                                (point-max))))))))

(ert-deftest init-llm-test-installs-gptel-at-load-not-compile ()
  ;; 컴파일 시점에 설치를 시도하면 MELPA 없이 실패하고 .elc에 설치 코드가 빠져서
  ;; 이후 시작에서도 gptel이 설치되지 않음. 로드할 때 설치되어야 함.
  (let ((work-directory (make-temp-file "init-llm-test-ensure-" t)))
    (unwind-protect
        (should (equal (init-llm-test--compile-then-load-in-child work-directory)
                       '(nil t)))
      (delete-directory work-directory t))))

(ert-deftest init-llm-test-keys ()
  (init-llm-test--require-module)
  (should (eq (keymap-lookup global-map "C-c l l") #'init-llm-chat))
  (should (eq (keymap-lookup global-map "C-c l s") #'init-llm-send))
  (should (eq (keymap-lookup global-map "C-c l r") #'init-llm-rewrite))
  (should (eq (keymap-lookup global-map "C-c l m") #'init-llm-menu)))

(provide 'init-llm-test)
