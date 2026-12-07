;;; init-quickstart.el --- 시작 중 설치 시 quickstart 갱신 지연 -*- lexical-binding: t; coding: utf-8; -*-

;; package-quickstart가 켜져 있으면 패키지를 설치·삭제할 때마다 quickstart 파일을 다시
;; 만드는데, 그 함수는 package-initialize를 다시 부름. 시작 중(처음 시작해 여러 패키지를
;; 설치할 때)에는 그때마다 "Unnecessary call to package-initialize" 경고가 남으므로,
;; 시작이 끝날 때까지 갱신을 미뤘다가 한 번만 함. 시작 뒤의 설치·삭제는 원래대로 바로 갱신함.

(require 'package)

(defvar init-quickstart--refresh-pending nil
  "non-nil이면 시작 중 패키지가 바뀌어 quickstart 파일을 다시 만들어야 함.")

(defun init-quickstart--defer-during-init (function &rest arguments)
  "시작 중이면 FUNCTION(quickstart 갱신)을 미루고, 아니면 ARGUMENTS로 바로 호출한다."
  (if after-init-time
      (apply function arguments)
    (setq init-quickstart--refresh-pending t)
    nil))

(defun init-quickstart-refresh-after-init ()
  "시작 중 미룬 갱신이 있거나 quickstart 파일이 없으면 지금 만든다."
  (when (and package-quickstart
             (or init-quickstart--refresh-pending
                 (not (file-exists-p package-quickstart-file))))
    (setq init-quickstart--refresh-pending nil)
    (package-quickstart-refresh)))

(defun init-quickstart-activate-missing ()
  "설치되어 있지만 quickstart 파일에 빠져 활성화되지 않은 패키지를 활성화한다.
미뤄 둔 갱신이 사라진 경우(시작 중 종료나 앞선 after-init 함수의 오류)를 복구하며,
그런 패키지가 있으면 시작이 끝난 뒤 quickstart 파일을 다시 만들도록 표시한다."
  (dolist (package-entry package-alist)
    (let ((package-name (car package-entry)))
      (unless (memq package-name package-activated-list)
        (when (package-activate package-name)
          (setq init-quickstart--refresh-pending t))))))

(defun init-quickstart-setup ()
  "시작 중 quickstart 갱신을 미루고, 시작이 끝나면 필요할 때 한 번 갱신하도록 설정한다."
  (advice-add 'package--quickstart-maybe-refresh :around
              #'init-quickstart--defer-during-init)
  ;; 모듈이 나중에 추가하는 after-init 함수(예: vertico-mode)가 오류를 내도 갱신되도록
  ;; 가장 앞에서 실행함.
  (add-hook 'after-init-hook #'init-quickstart-refresh-after-init -90))

(provide 'init-quickstart)
