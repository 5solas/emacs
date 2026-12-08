;;; init-editing-test.el --- init-editing 모듈 테스트 -*- lexical-binding: t; coding: utf-8; -*-

;; 키 조회와 키보드 매크로로 한 손 붙여넣기·실행 취소 키를 확인함.
;; vundo는 저장소 elpa/에 설치되어 있어야 하며, 없으면 모듈을 로드하지 않고 건너뜀
;; (로드하면 use-package :ensure가 네트워크에 접속하므로).

(require 'ert)
(load (expand-file-name "test-helper.el"
                        (file-name-directory (or load-file-name buffer-file-name)))
      nil t)

(defun init-editing-test--require-module ()
  "vundo가 설치되어 있으면 init-editing을 로드하고, 없으면 테스트를 건너뛴다."
  (unless (test-helper-package-available-p 'vundo)
    (ert-skip "vundo가 설치되어 있지 않음"))
  (let ((load-prefer-newer t))
    (require 'init-editing)))

(ert-deftest init-editing-test-keys ()
  (init-editing-test--require-module)
  (should (eq (keymap-global-lookup "M-z") 'yank))
  (should (eq (keymap-global-lookup "M-Z") 'zap-to-char))
  (should (eq (keymap-global-lookup "C-z") 'undo))
  (should (eq (keymap-global-lookup "C-S-z") 'undo-redo))
  (should (eq (keymap-global-lookup "C-c u") 'vundo))
  (should (eq (keymap-global-lookup "C-y") 'yank))
  (should (eq (keymap-global-lookup "M-w") 'kill-ring-save))
  (should (eq (keymap-global-lookup "C-/") 'undo))
  (should (eq (keymap-global-lookup "C-x u") 'undo)))

(defmacro init-editing-test--with-window-buffer (&rest body)
  "BODY를 선택된 창에 보이는 임시 버퍼에서 실행한다.
키보드 매크로는 명령 루프가 선택된 창의 버퍼로 돌아가므로 창에 연결해야 함."
  (declare (indent 0))
  `(save-window-excursion
     (let ((test-buffer (generate-new-buffer " *init-editing-test*")))
       (unwind-protect
           (progn
             (set-window-buffer (selected-window) test-buffer)
             (with-current-buffer test-buffer
               ,@body))
         (kill-buffer test-buffer)))))

(defun init-editing-test--check-m-z-then-m-y ()
  "M-z로 붙인 직후 M-y가 이전 kill로 바꾸는지 확인한다."
  (let ((kill-ring nil)
        (kill-ring-yank-pointer nil)
        (interprogram-paste-function nil)
        (interprogram-cut-function nil))
    (init-editing-test--with-window-buffer
      (kill-new "first")
      (kill-new "second")
      (execute-kbd-macro (kbd "M-z"))
      (should (equal (buffer-string) "second"))
      ;; execute-kbd-macro 호출 사이에서는 last-command가 이어지지 않으므로,
      ;; M-z 다음 M-y는 한 매크로로 실행함.
      (erase-buffer)
      (setq last-command nil)
      (execute-kbd-macro (kbd "M-z M-y"))
      (should (equal (buffer-string) "first")))))

(ert-deftest init-editing-test-m-z-then-m-y ()
  (init-editing-test--require-module)
  (init-editing-test--check-m-z-then-m-y))

(ert-deftest init-editing-test-undo-redo ()
  (init-editing-test--require-module)
  (init-editing-test--with-window-buffer
    (buffer-enable-undo)
    (insert "a")
    (undo-boundary)
    (insert "b")
    (undo-boundary)
    (setq last-command nil)
    (execute-kbd-macro (kbd "C-z"))
    (should (equal (buffer-string) "a"))
    (execute-kbd-macro (kbd "C-S-z"))
    (should (equal (buffer-string) "ab"))))

(ert-deftest init-editing-test-korean-input-method ()
  (init-editing-test--require-module)
  (unwind-protect
      (progn
        (activate-input-method "korean-hangul390")
        (init-editing-test--check-m-z-then-m-y))
    (deactivate-input-method)))

(provide 'init-editing-test)
