;;; run-tests.el --- 전체 ERT 테스트 실행기 -*- lexical-binding: t; coding: utf-8; -*-

;; 사용법 (저장소 루트에서):
;;   emacs -Q --batch -l test/run-tests.el
;; test/ 아래의 모든 *-test.el을 로드한 뒤 실행하고, 실패가 있으면 0이 아닌 코드로 종료함.
;; Emacs 31부터 batch 모드의 `debug'가 Emacs를 종료하지 않으므로, 종료 코드는
;; `ert-run-tests-batch-and-exit'에 맡기고 `debug-on-error'는 켜지 않음.

(require 'ert)

(let* ((test-directory (file-name-directory (or load-file-name buffer-file-name)))
       (project-root-directory (file-name-directory (directory-file-name test-directory))))
  (add-to-list 'load-path (expand-file-name "user-lisp" project-root-directory))
  (dolist (test-file (directory-files test-directory t "-test\\.el\\'"))
    (load test-file nil t)))

(ert-run-tests-batch-and-exit)
