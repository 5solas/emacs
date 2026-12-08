;;; init-modules.el --- 기능 모듈 로더 -*- lexical-binding: t; coding: utf-8; -*-

;; 기능 모듈은 user-lisp/init-<영역>.el에 하나씩 둠. 한 모듈이 없거나 로드 중
;; 오류가 나도 나머지 모듈과 Jira 설정은 계속 로드되도록, 오류를 경고로 바꿔 보고함.

(defconst init-feature-modules
  '(init-font init-input init-editing init-completion init-recent init-git init-prog init-tags init-shell init-org init-llm init-agent)
  "init.el이 순서대로 로드하는 기능 모듈 목록.")

(defun init-modules-load (modules)
  "MODULES를 순서대로 require하고, 없거나 로드에 실패한 모듈 목록을 반환한다.
문제가 있는 모듈마다 *Warnings*에 경고를 남긴다."
  (let ((failed-modules nil))
    (dolist (module modules)
      (condition-case load-error
          (unless (require module nil t)
            (push module failed-modules)
            (display-warning 'init-modules (format "모듈 없음: %s" module) :warning))
        (error
         (push module failed-modules)
         (display-warning 'init-modules
                          (format "모듈 로드 실패: %s: %s"
                                  module (error-message-string load-error))
                          :error))))
    (nreverse failed-modules)))

(provide 'init-modules)
