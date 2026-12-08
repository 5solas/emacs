;;; init-agent-test.el --- init-agent 모듈 테스트 -*- lexical-binding: t; coding: utf-8; -*-

;; 실제 에이전트 프로세스나 게이트웨이에는 접속하지 않음. agent-shell 시작 함수를
;; cl-letf로 바꿔 그 시점의 설정값을 기록하고, 가짜 주소와 임시 authinfo로 확인함.
;; 환경 변수·키 테스트는 agent-shell 없이 동작하고, 시작 함수 테스트는 agent-shell이
;; 없으면 건너뜀.

(require 'ert)
(require 'cl-lib)
(require 'auth-source)
(load (expand-file-name "test-helper.el"
                        (file-name-directory (or load-file-name buffer-file-name)))
      nil t)

(test-helper-initialize-packages)
(require 'use-package)

;; 낡은 .elc 대신 수정한 .el을 로드하고, 로드할 때 패키지를 설치하지 않음.
(let ((load-prefer-newer t)
      (use-package-ensure-function #'ignore))
  (require 'init-agent))

(defvar init-llm-gateway-host)
(defvar init-llm-gateway-endpoint)
(defvar init-llm-gateway-models)
(defvar init-llm-gateway-protocol)
(defvar agent-shell-qwen-authentication)
(defvar agent-shell-qwen-environment)
(defvar agent-shell-qwen-acp-command)
(defvar agent-shell-anthropic-authentication)
(defvar agent-shell-google-authentication)
(defvar agent-shell-mode-hook)

(defun init-agent-test--agent-shell-available-p ()
  "agent-shell이 설치되어 있으면 t."
  (test-helper-package-available-p 'agent-shell))

(defmacro init-agent-test--with-gateway (host &rest body)
  "게이트웨이 HOST와 임시 authinfo(키 sk-test)를 두고 BODY를 실행한다."
  (declare (indent 1))
  (let ((authinfo-file (make-symbol "authinfo-file")))
    `(let ((,authinfo-file (make-temp-file "init-agent-test-authinfo-")))
       (unwind-protect
           (let ((init-llm-gateway-host ,host)
                 (init-llm-gateway-endpoint "/v1/chat/completions")
                 (init-llm-gateway-models '(model-a model-b))
                 (init-llm-gateway-protocol "https")
                 (auth-sources (list ,authinfo-file))
                 (auth-source-cache-expiry nil))
             (with-temp-file ,authinfo-file
               (insert "machine llm-gw.example.com login apikey password sk-test\n"
                       "machine llm-gw.example.com:8443 login apikey password sk-test\n"))
             (auth-source-forget-all-cached)
             ,@body)
         (auth-source-forget-all-cached)
         (delete-file ,authinfo-file)))))

(defun init-agent-test--fake-executable-find (program &rest _)
  "모든 PROGRAM이 설치된 것처럼 경로를 반환한다."
  (concat "c:/fake/bin/" program ".cmd"))

(defun init-agent-test--resolve-key (authentication)
  "agent-shell 인증 alist AUTHENTICATION의 :openai-api-key를 문자열로 반환한다."
  (let ((key (alist-get :openai-api-key authentication)))
    (if (functionp key) (funcall key) key)))

(ert-deftest init-agent-test-key ()
  (should (eq (keymap-global-lookup "C-c a") #'init-agent-start)))

(ert-deftest init-agent-test-definitions-and-dispatch ()
  (should (equal (mapcar #'cdr init-agent-definitions)
                 '(init-agent-start-claude-code init-agent-start-gemini init-agent-start-qwen)))
  (let (called)
    (cl-letf (((symbol-function 'completing-read)
               (lambda (&rest _) "Gemini CLI"))
              ((symbol-function 'init-agent-start-gemini)
               (lambda () (setq called 'gemini))))
      (init-agent-start))
    (should (eq called 'gemini))))

(ert-deftest init-agent-test-qwen-environment ()
  (init-agent-test--with-gateway "llm-gw.example.com"
    (let ((environment (init-agent--qwen-environment)))
      (should (member "OPENAI_BASE_URL=https://llm-gw.example.com/v1" environment))
      (should (member "OPENAI_MODEL=model-a" environment))
      (should-not (string-match-p "sk-test" (prin1-to-string environment))))
    (let ((init-llm-gateway-models nil))
      (let ((caught (should-error (init-agent--qwen-environment) :type 'user-error)))
        (should (equal (error-message-string caught)
                       "init-llm-gateway-models에 모델을 설정하세요"))))))

(ert-deftest init-agent-test-qwen-port-and-no-key-leak ()
  ;; Review Focus 5: 포트가 있는 호스트, 키는 *Messages*·전역 변수에 남지 않음.
  (skip-unless (init-agent-test--agent-shell-available-p))
  (require 'agent-shell-qwen)
  (init-agent-test--with-gateway "llm-gw.example.com:8443"
    (should (equal (init-llm-gateway-base-url) "https://llm-gw.example.com:8443/v1"))
    (let ((global-authentication agent-shell-qwen-authentication)
          (global-environment agent-shell-qwen-environment)
          (shell-buffer (generate-new-buffer " *init-agent-test-qwen*"))
          recorded-environment recorded-authentication recorded-command)
      (unwind-protect
          (progn
            (cl-letf (((symbol-function 'executable-find) #'init-agent-test--fake-executable-find)
                      ((symbol-function 'agent-shell-qwen-start)
                       (lambda ()
                         (setq recorded-environment agent-shell-qwen-environment
                               recorded-authentication agent-shell-qwen-authentication
                               recorded-command agent-shell-qwen-acp-command)
                         ;; agent-shell은 새 셸 버퍼에서 agent-shell-mode-hook을 실행함.
                         (with-current-buffer shell-buffer
                           (run-hooks 'agent-shell-mode-hook)))))
              (init-agent-start-qwen))
            (should (member "OPENAI_BASE_URL=https://llm-gw.example.com:8443/v1"
                            recorded-environment))
            (should (member "OPENAI_MODEL=model-a" recorded-environment))
            (should-not (string-match-p "sk-test" (prin1-to-string recorded-environment)))
            ;; 인증에는 키가 전달됨(값이 아니라 키를 꺼내는 함수로).
            (should (equal (init-agent-test--resolve-key recorded-authentication) "sk-test"))
            (should-not (string-match-p "sk-test" (prin1-to-string recorded-authentication)))
            (should (equal recorded-command '("qwen" "--acp")))
            ;; 인증 요청은 비동기로 나중에 가므로 셸 버퍼에 버퍼 로컬로 남아야 함.
            (with-current-buffer shell-buffer
              (should (equal (init-agent-test--resolve-key agent-shell-qwen-authentication)
                             "sk-test"))
              (should (equal agent-shell-qwen-environment recorded-environment)))
            ;; 전역 값은 그대로.
            (should (equal (default-value 'agent-shell-qwen-authentication) global-authentication))
            (should (equal (default-value 'agent-shell-qwen-environment) global-environment))
            (should-not (memq #'init-agent--keep-qwen-settings
                              (default-value 'agent-shell-mode-hook)))
            (should-not (string-match-p
                         "sk-test"
                         (with-current-buffer (messages-buffer) (buffer-string)))))
        (kill-buffer shell-buffer)))))

(ert-deftest init-agent-test-missing-host ()
  (init-agent-test--with-gateway nil
    (cl-letf (((symbol-function 'executable-find) #'init-agent-test--fake-executable-find)
              ((symbol-function 'agent-shell-qwen-start) #'ignore))
      (let ((caught (should-error (init-agent-start-qwen) :type 'user-error)))
        (should (equal (error-message-string caught) init-llm-missing-host-message))))))

(ert-deftest init-agent-test-missing-executable ()
  (init-agent-test--with-gateway "llm-gw.example.com"
    (cl-letf (((symbol-function 'executable-find) #'ignore)
              ((symbol-function 'agent-shell-qwen-start) #'ignore))
      (let ((caught (should-error (init-agent-start-qwen) :type 'user-error)))
        (should (string-match-p (regexp-quote "npm install -g @qwen-code/qwen-code")
                                (error-message-string caught)))))
    (cl-letf (((symbol-function 'executable-find) #'ignore))
      (let ((caught (should-error (init-agent-start-claude-code) :type 'user-error)))
        (should (string-match-p
                 (regexp-quote "npm install -g @agentclientprotocol/claude-agent-acp")
                 (error-message-string caught)))))))

(ert-deftest init-agent-test-claude-and-gemini-use-login ()
  (skip-unless (init-agent-test--agent-shell-available-p))
  (require 'agent-shell-anthropic)
  (require 'agent-shell-google)
  (let (claude-authentication gemini-authentication)
    (cl-letf (((symbol-function 'executable-find) #'init-agent-test--fake-executable-find)
              ((symbol-function 'agent-shell-anthropic-start-claude-code)
               (lambda () (setq claude-authentication agent-shell-anthropic-authentication)))
              ((symbol-function 'agent-shell-google-start-gemini)
               (lambda () (setq gemini-authentication agent-shell-google-authentication))))
      (init-agent-start-claude-code)
      (init-agent-start-gemini))
    (should (alist-get :login claude-authentication))
    (should (alist-get :login gemini-authentication))))

(provide 'init-agent-test)
