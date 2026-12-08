;;; init-llm.el --- 사내 LLM 게이트웨이(gptel) 설정 -*- lexical-binding: t; coding: utf-8; -*-

;; gptel로 사내 OpenAI 호환 게이트웨이를 사용함.
;; - 주소·엔드포인트·모델 목록은 환경마다 다르므로 custom.el에 둠(Git이 추적하지 않음).
;; - API 키는 저장소 밖의 auth-source에 둠. 예: .authinfo.gpg
;;     machine llm-gw.example.com login apikey password <키>
;; - 시작을 늦추지 않도록 gptel은 C-c l 명령을 처음 쓸 때 로드함.
;; - 주소가 없으면 백엔드를 만들지 않고, 명령을 쓸 때 설정 방법을 알려 주는 user-error를 냄.
;; - 키 항목이 없으면 authinfo에 추가할 줄을 알려 주는 user-error를 냄.

(require 'subr-x)

(declare-function auth-source-pick-first-password "auth-source")
(declare-function gptel-make-openai "gptel-openai")
(declare-function gptel-api-key-from-auth-source "gptel-request")
(declare-function gptel "gptel")
(declare-function gptel-send "gptel")
(declare-function gptel-rewrite "gptel-rewrite")
(declare-function gptel-menu "gptel-transient")
(defvar gptel-backend)
(defvar gptel-model)

(defgroup init-llm nil
  "사내 OpenAI 호환 LLM 게이트웨이 설정."
  :group 'tools
  :prefix "init-llm-")

(defcustom init-llm-gateway-host nil
  "LLM 게이트웨이 호스트(포트 포함 가능). 예: \"llm-gw.example.com\".
nil이면 백엔드를 만들지 않는다. API 키는 auth-source의 같은 machine 항목에서 읽는다."
  :type '(choice (const :tag "설정 안 함" nil) string))

(defcustom init-llm-gateway-endpoint "/v1/chat/completions"
  "LLM 게이트웨이의 채팅 완성 엔드포인트 경로."
  :type 'string)

(defcustom init-llm-gateway-models nil
  "게이트웨이에서 사용할 모델 이름(심볼) 목록. 첫 모델이 기본 모델이 된다."
  :type '(repeat symbol))

(defcustom init-llm-gateway-protocol "https"
  "LLM 게이트웨이 접속 프로토콜(\"https\" 또는 \"http\")."
  :type 'string)

(defconst init-llm-backend-name "사내 게이트웨이"
  "gptel에 등록하는 게이트웨이 백엔드 이름.")

(defconst init-llm-missing-host-message
  "LLM 게이트웨이 주소가 없습니다. custom.el에 init-llm-gateway-host를 설정하세요."
  "게이트웨이 주소가 없을 때 보여 주는 안내 문구.")

(defvar init-llm--backend nil
  "`init-llm-setup-backend'가 마지막으로 만든 gptel 백엔드.")

(defvar init-llm--backend-settings nil
  "`init-llm--backend'를 만들 때 쓴 설정값. 설정이 바뀌었는지 판단하는 데 씀.")

(defun init-llm--host ()
  "설정된 게이트웨이 호스트를 반환한다. 없거나 빈 문자열이면 nil."
  (and (stringp init-llm-gateway-host)
       (not (string-empty-p init-llm-gateway-host))
       init-llm-gateway-host))

(defun init-llm--settings ()
  "현재 게이트웨이 설정값 목록을 반환한다."
  (list (init-llm--host) init-llm-gateway-endpoint
        init-llm-gateway-models init-llm-gateway-protocol))

(defun init-llm--api-key (host)
  "auth-source에서 HOST의 apikey 항목 비밀번호를 읽어 반환한다.
항목이 없으면 authinfo에 추가할 줄을 알려 주는 `user-error'를 낸다."
  (condition-case nil
      (gptel-api-key-from-auth-source host "apikey")
    (user-error
     (user-error "LLM 게이트웨이 API 키가 없습니다. auth-source(예: .authinfo.gpg)에 \"machine %s login apikey password <키>\" 줄을 추가하세요"
                 host))))

(defun init-llm-gateway-base-url ()
  "OpenAI 호환 클라이언트가 쓰는 게이트웨이 기본 주소를 반환한다.
엔드포인트에서 \"/chat/completions\"를 뺀 값. 예: \"https://llm-gw.example.com/v1\".
호스트가 없으면 nil."
  (when-let* ((host (init-llm--host)))
    (concat init-llm-gateway-protocol "://" host
            (string-remove-suffix "/chat/completions" init-llm-gateway-endpoint))))

(defun init-llm-gateway-api-key ()
  "auth-source에서 게이트웨이 API 키를 읽어 반환한다.
호스트가 없거나 키 항목이 없으면 설정 방법을 알려 주는 `user-error'를 낸다."
  (let ((host (or (init-llm--host)
                  (user-error "%s" init-llm-missing-host-message))))
    ;; auth-source는 시작을 늦추지 않도록 키가 필요할 때 로드함.
    (require 'auth-source)
    (or (auth-source-pick-first-password :host host :user "apikey")
        (user-error "LLM 게이트웨이 API 키가 없습니다. auth-source(예: .authinfo.gpg)에 \"machine %s login apikey password <키>\" 줄을 추가하세요"
                    host))))

(defun init-llm-setup-backend ()
  "사내 게이트웨이 gptel 백엔드를 만들어 기본 백엔드로 두고 반환한다.
`init-llm-gateway-host'가 없으면 아무것도 하지 않고 nil을 반환한다."
  (let ((host (init-llm--host)))
    (when host
      ;; gptel.el 전체가 아니라 백엔드 생성에 필요한 부분만 로드함.
      (require 'gptel-openai)
      (let ((backend
             (gptel-make-openai init-llm-backend-name
               :host host
               :endpoint init-llm-gateway-endpoint
               :protocol init-llm-gateway-protocol
               :models init-llm-gateway-models
               :stream t
               ;; 활성 백엔드와 상관없이 항상 이 호스트의 키를 찾도록 호스트를 고정함.
               :key (lambda () (init-llm--api-key host)))))
        (setq init-llm--backend backend
              init-llm--backend-settings (init-llm--settings))
        (setq-default gptel-backend backend)
        (when init-llm-gateway-models
          (setq-default gptel-model (car init-llm-gateway-models)))
        backend))))

(defun init-llm-ensure-backend ()
  "게이트웨이 백엔드를 반환한다. 설정이 바뀌었으면 다시 만든다.
주소가 없으면 설정 방법을 알려 주는 `user-error'를 낸다."
  (cond
   ((not (init-llm--host))
    (user-error "%s" init-llm-missing-host-message))
   ((and init-llm--backend
         (equal init-llm--backend-settings (init-llm--settings)))
    init-llm--backend)
   (t (init-llm-setup-backend))))

(defun init-llm-chat ()
  "게이트웨이 백엔드를 확인한 뒤 gptel 대화 버퍼를 연다."
  (interactive)
  (init-llm-ensure-backend)
  (call-interactively #'gptel))

(defun init-llm-send ()
  "게이트웨이 백엔드를 확인한 뒤 현재 버퍼 내용이나 영역을 보낸다."
  (interactive)
  (init-llm-ensure-backend)
  (call-interactively #'gptel-send))

(defun init-llm-rewrite ()
  "게이트웨이 백엔드를 확인한 뒤 선택 영역 다시 쓰기를 시작한다."
  (interactive)
  (init-llm-ensure-backend)
  (call-interactively #'gptel-rewrite))

(defun init-llm-menu ()
  "게이트웨이 백엔드를 확인한 뒤 gptel 메뉴를 연다."
  (interactive)
  (init-llm-ensure-backend)
  (call-interactively #'gptel-menu))

(defvar-keymap init-llm-command-map
  :doc "C-c l 아래의 LLM 명령."
  "l" #'init-llm-chat
  "s" #'init-llm-send
  "r" #'init-llm-rewrite
  "m" #'init-llm-menu)

(keymap-global-set "C-c l" init-llm-command-map)

;; Emacs 31은 init.el보다 먼저(패키지 활성화·MELPA 추가 전) user-lisp/를 byte-compile함.
;; use-package는 byte-compile 중이면 :ensure를 컴파일 시점에 실행하고 .elc에서 빼므로,
;; 그대로 두면 gptel 설치가 MELPA 없이 시도되어 실패하고 이후 시작에서도 다시 시도하지 않음.
;; eval로 감싸 매크로 전개와 :ensure를 모듈 로드 시점(init.el의 package-initialize 이후)으로 미룸.
(eval '(use-package gptel
         :ensure t
         :defer t
         :config
         ;; C-c l을 거치지 않고 M-x gptel 등으로 먼저 로드한 경우에도 게이트웨이를 기본으로 씀.
         (unless init-llm--backend
           (init-llm-setup-backend)))
      t)

(provide 'init-llm)
