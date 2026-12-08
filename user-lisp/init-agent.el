;;; init-agent.el --- 코딩 에이전트(agent-shell) 설정 -*- lexical-binding: t; coding: utf-8; -*-

;; agent-shell로 ACP 코딩 에이전트를 Emacs 버퍼에서 씀. C-c a로 에이전트를 골라 시작함.
;; - Claude Code: claude-agent-acp(npm)와 기존 Claude Code 로그인을 씀.
;; - Gemini CLI: gemini --experimental-acp와 기존 Google 로그인을 씀.
;; - Qwen Code: 사내 OpenAI 호환 게이트웨이(init-llm의 주소·모델·auth-source 키)를 씀.
;;   키는 qwen 프로세스의 환경 변수 OPENAI_API_KEY로만 넘기고, 파일·로그·*Messages*나
;;   전역 변수에 남기지 않음. 전역 설정에는 키 대신 키를 꺼내는 함수만 잠시 둠.
;; - 시작을 늦추지 않도록 agent-shell은 C-c a를 처음 쓸 때 로드함.

(require 'init-llm)
(eval-when-compile (require 'cl-lib))

(declare-function agent-shell-anthropic-make-authentication "agent-shell-anthropic")
(declare-function agent-shell-anthropic-start-claude-code "agent-shell-anthropic")
(declare-function agent-shell-google-make-authentication "agent-shell-google")
(declare-function agent-shell-google-start-gemini "agent-shell-google")
(declare-function agent-shell-qwen-make-authentication "agent-shell-qwen")
(declare-function agent-shell-qwen-start "agent-shell-qwen")
(defvar agent-shell-anthropic-authentication)
(defvar agent-shell-google-authentication)
(defvar agent-shell-qwen-authentication)
(defvar agent-shell-qwen-environment)
(defvar agent-shell-qwen-acp-command)
(defvar agent-shell-mode-hook)

(defgroup init-agent nil
  "agent-shell 코딩 에이전트 설정."
  :group 'tools
  :prefix "init-agent-")

(defcustom init-agent-definitions
  '(("Claude Code" . init-agent-start-claude-code)
    ("Gemini CLI" . init-agent-start-gemini)
    ("Qwen Code (회사 게이트웨이)" . init-agent-start-qwen))
  "`init-agent-start'가 보여 주는 에이전트 목록. (이름 . 시작 함수) 꼴."
  :type '(alist :key-type string :value-type function))

(defconst init-agent--qwen-acp-command '("qwen" "--acp")
  "Qwen Code ACP 실행 명령.
설치된 Qwen Code 0.29는 agent-shell 기본값의 --experimental-acp를 경고와 함께
받지만 곧 없앤다고 하므로 --acp를 씀.")

(defun init-agent--require-executable (program install-hint)
  "PROGRAM이 PATH에 없으면 INSTALL-HINT 설치 방법을 알려 주는 `user-error'를 낸다."
  (unless (executable-find program)
    (user-error "%s이(가) 없습니다. 설치: %s" program install-hint)))

(defun init-agent-start ()
  "`init-agent-definitions'에서 에이전트를 골라 시작한다."
  (interactive)
  (let* ((name (completing-read "에이전트: " init-agent-definitions nil t))
         (start-function (cdr (assoc name init-agent-definitions))))
    (unless start-function
      (user-error "알 수 없는 에이전트: %s" name))
    (funcall start-function)))

(defun init-agent-start-claude-code ()
  "기존 Claude Code 로그인으로 Claude Code 에이전트를 시작한다."
  (interactive)
  (init-agent--require-executable
   "claude-agent-acp" "npm install -g @agentclientprotocol/claude-agent-acp")
  (require 'agent-shell)
  (require 'agent-shell-anthropic)
  (setq agent-shell-anthropic-authentication
        (agent-shell-anthropic-make-authentication :login t))
  (agent-shell-anthropic-start-claude-code))

(defun init-agent-start-gemini ()
  "기존 Google 로그인으로 Gemini CLI 에이전트를 시작한다."
  (interactive)
  (init-agent--require-executable "gemini" "npm install -g @google/gemini-cli")
  (require 'agent-shell)
  (require 'agent-shell-google)
  (setq agent-shell-google-authentication
        (agent-shell-google-make-authentication :login t))
  (agent-shell-google-start-gemini))

(defun init-agent--qwen-environment ()
  "Qwen Code에 넘길 게이트웨이 환경 변수 목록(\"NAME=VALUE\")을 반환한다.
`agent-shell-make-environment-variables'가 만드는 꼴과 같음. 키는 넣지 않음."
  (let ((base-url (or (init-llm-gateway-base-url)
                      (user-error "%s" init-llm-missing-host-message)))
        (model (or (car init-llm-gateway-models)
                   (user-error "init-llm-gateway-models에 모델을 설정하세요"))))
    (list (concat "OPENAI_BASE_URL=" base-url)
          (concat "OPENAI_MODEL=" (symbol-name model)))))

(defun init-agent--keep-qwen-settings ()
  "현재 셸 버퍼에 게이트웨이용 Qwen 설정을 버퍼 로컬로 남긴다.
agent-shell은 프로세스를 띄운 뒤 응답을 받고 나서야 인증 요청을 만들므로,
`init-agent-start-qwen'이 잠시 바꾼 전역 값이 돌아간 뒤에도 이 버퍼는 게이트웨이
설정을 써야 함. 키가 아니라 키를 꺼내는 함수만 남음."
  (setq-local agent-shell-qwen-authentication
              (default-value 'agent-shell-qwen-authentication))
  (setq-local agent-shell-qwen-environment
              (default-value 'agent-shell-qwen-environment))
  (setq-local agent-shell-qwen-acp-command
              (default-value 'agent-shell-qwen-acp-command)))

(defun init-agent-start-qwen ()
  "사내 게이트웨이 설정으로 Qwen Code 에이전트를 시작한다."
  (interactive)
  (init-agent--require-executable "qwen" "npm install -g @qwen-code/qwen-code")
  (let ((environment (init-agent--qwen-environment)))
    ;; 키 항목이 없으면 시작 전에 안내함. 값은 쓰지 않고 버림.
    (init-llm-gateway-api-key)
    (require 'agent-shell)
    (require 'agent-shell-qwen)
    ;; let 대신 기본값(default-value)을 잠시 바꿈: 현재 버퍼에 이 변수들의 버퍼 로컬 값이
    ;; 있으면(Qwen 셸에서 다시 시작) let은 그 로컬 값만 묶어 새 셸 버퍼가 보지 못함.
    (cl-letf (((default-value 'agent-shell-qwen-environment) environment)
              ((default-value 'agent-shell-qwen-authentication)
               (agent-shell-qwen-make-authentication
                :openai-api-key #'init-llm-gateway-api-key))
              ((default-value 'agent-shell-qwen-acp-command) init-agent--qwen-acp-command)
              ((default-value 'agent-shell-mode-hook)
               (cons #'init-agent--keep-qwen-settings
                     (default-value 'agent-shell-mode-hook))))
      (agent-shell-qwen-start))))

(keymap-global-set "C-c a" #'init-agent-start)

;; init-llm과 같은 이유로 eval로 감싸 :ensure를 모듈 로드 시점으로 미룸.
(eval '(use-package agent-shell
         :ensure t
         :defer t)
      t)

(provide 'init-agent)
