;;; init-input-test.el --- init-input 테스트 -*- lexical-binding: t; coding: utf-8; -*-

;; 3벌식 390 입력은 실제 입력기(quail/hangul)에 키보드 매크로로 키를 넣어 확인함.
;; 키 시퀀스는 손으로 적지 않고 hangul.el의 hangul390-keymap에서 거꾸로 계산하여,
;; 테스트가 배열표 오타가 아니라 실제 입력기 동작을 검증하도록 함.
;; OS IME와 Windows 키 이름은 그래픽 프레임이 있어야 하므로, 화면이 잠깐 뜨는 테스트는
;; EMACS_TEST_GUI=1일 때만 실행함.

(require 'ert)
(load (expand-file-name "test-helper.el"
                        (file-name-directory (or load-file-name buffer-file-name)))
      nil t)

;; git checkout 등으로 .el이 .elc보다 새로우면 낡은 .elc 대신 .el을 로드함.
(let ((load-prefer-newer t))
  (require 'init-input nil t))
(require 'quail)
(load "quail/hangul" nil t)

(defvar hangul390-keymap)

(defun init-input-test--390-key (role jamo)
  "3벌식 390에서 ROLE(cho/jung/jong) 자리의 JAMO(호환 자모 문자)를 입력하는 키를 반환한다.
hangul.el의 `hangul390-input-method-internal'과 같은 규칙으로 키맵을 거꾸로 찾음."
  (let ((jamo-index (- jamo #x3130))
        (found-key nil))
    (dotimes (key-offset (length hangul390-keymap))
      (let ((code (aref hangul390-keymap key-offset)))
        (when (and (null found-key)
                   (pcase role
                     ('cho (or (and (> code 86) (< code 91) (= (- code 86) jamo-index))
                               (and (> code 96) (< code 123) (= (- code 92) jamo-index))))
                     ('jung (and (> code 64) (< code 86) (= (- code 34) jamo-index)))
                     ('jong (and (< code 31) (= code jamo-index)))))
          (setq found-key (+ key-offset 33)))))
    (or found-key (error "390 배열에서 %s %c 키를 찾지 못함" role jamo))))

(defun init-input-test--hangul-geul-keys ()
  "3벌식 390으로 \"한글\"을 입력하는 키 목록."
  (list (init-input-test--390-key 'cho ?ㅎ)
        (init-input-test--390-key 'jung ?ㅏ)
        (init-input-test--390-key 'jong ?ㄴ)
        (init-input-test--390-key 'cho ?ㄱ)
        (init-input-test--390-key 'jung ?ㅡ)
        (init-input-test--390-key 'jong ?ㄹ)))

(defun init-input-test--nat-keys ()
  "3벌식 390으로 \"낮\"을 입력하는 키 목록.
390의 받침 ㅈ 자리(!)는 3벌식 최종(korean-hangul3f)에서 받침 ㄲ이므로 두 배열을 구별함."
  (list (init-input-test--390-key 'cho ?ㄴ)
        (init-input-test--390-key 'jung ?ㅏ)
        (init-input-test--390-key 'jong ?ㅈ)))

(defun init-input-test--type-with-method (method keys)
  "새 버퍼에서 입력기 METHOD를 켜고 KEYS를 키보드 매크로로 입력한 결과 문자열을 반환한다.
마지막에 공백을 넣어 조합 루프를 끝냄(끝나지 않으면 batch가 표준 입력을 기다림)."
  (with-temp-buffer
    (let ((original-buffer (window-buffer (selected-window))))
      (unwind-protect
          (progn
            (set-window-buffer (selected-window) (current-buffer))
            (activate-input-method method)
            (execute-kbd-macro (vconcat keys [?\s]))
            (buffer-string))
        (deactivate-input-method)
        (set-window-buffer (selected-window) original-buffer)))))

(defun init-input-test--type-with-default-method (keys)
  "기본 입력기로 KEYS를 입력한 결과 문자열을 반환한다."
  (init-input-test--type-with-method default-input-method keys))

(ert-deftest init-input-test-default-method ()
  (should (featurep 'init-input))
  (should (equal default-input-method "korean-hangul390")))

(ert-deftest init-input-test-390-layout ()
  (should (equal (init-input-test--type-with-default-method
                  (init-input-test--hangul-geul-keys))
                 "한글 "))
  ;; "한글"은 3벌식 최종에서도 같은 키이므로, 두 배열에서 결과가 다른 "낮"으로 390임을 확인함.
  ;; 3벌식 최종은 korean-hangul3f임(leim-list에서 korean-hangul3은 390의 별칭임).
  (should (equal (init-input-test--type-with-default-method (init-input-test--nat-keys))
                 "낮 "))
  (should-not (equal (init-input-test--type-with-method "korean-hangul3f"
                                                        (init-input-test--nat-keys))
                     "낮 ")))

(ert-deftest init-input-test-toggle-keys ()
  ;; <kana>는 Windows가 VK_HANGUL(한/영 키)에 붙이는 이름, <Hangul>은 X11 이름임.
  (dolist (key '("C-\\" "S-SPC" "<kana>" "<Hangul>"))
    (should (eq (keymap-global-lookup key) #'toggle-input-method))))

(ert-deftest init-input-test-hanja-key-while-composing ()
  ;; 입력기를 켠 상태에서 한자 키(Windows 이름 <kanji>)를 누르면 방금 조합한 음절을 한자로 바꿈.
  (let ((typed (init-input-test--type-with-default-method
                (append (seq-take (init-input-test--hangul-geul-keys) 3)
                        '(kanji return)))))
    (should (= (length typed) 2))
    (should (eq (aref char-script-table (aref typed 0)) 'han))))

;;; isearch 안의 전환 키와 한자 키
;; isearch는 overriding-terminal-local-map으로 isearch-mode-map을 쓰므로 전역 바인딩이 닿지 않음.
;; isearch-mode-map에 없는 키는 검색을 끝낸 뒤 버퍼에서 실행되므로 isearch-mode-map에 직접 둠.

(ert-deftest init-input-test-isearch-keymap ()
  (dolist (key '("C-\\" "S-SPC" "<kana>" "<Hangul>"))
    (should (eq (keymap-lookup isearch-mode-map key) #'isearch-toggle-input-method)))
  ;; 한자 키는 검색을 끝내지 않도록 isearch-mode-map의 명령이어야 함.
  (dolist (key '("<kanji>" "<Hangul_Hanja>"))
    (should (commandp (keymap-lookup isearch-mode-map key)))))

(defun init-input-test--isearch (text keys)
  "TEXT가 든 새 버퍼에서 C-s 뒤에 KEYS를 키보드 매크로로 넣고 RET로 검색을 끝낸다.
\(검색 문자열 버퍼 내용 검색 종료 후 입력기)를 반환함."
  (with-temp-buffer
    (let ((original-buffer (window-buffer (selected-window))))
      (unwind-protect
          (progn
            (set-window-buffer (selected-window) (current-buffer))
            (insert text)
            (goto-char (point-min))
            (setq isearch-string "")
            (execute-kbd-macro (vconcat [?\C-s] keys [return]))
            (list isearch-string (buffer-string) current-input-method))
        (when isearch-mode (isearch-done))
        (deactivate-input-method)
        (set-window-buffer (selected-window) original-buffer)))))

(ert-deftest init-input-test-isearch-toggle-keys-compose-search-string ()
  ;; 검색 중 전환 키로 입력기를 켜고 390 키를 치면 검색 문자열에 한글 음절이 들어가야 하고,
  ;; 검색이 끝나 버퍼에 글자가 입력되는 일이 없어야 함. C-\는 isearch 기본 동작의 기준임.
  (dolist (toggle '("C-\\" "S-SPC" "<kana>" "<Hangul>"))
    (should (equal (cons toggle
                         (init-input-test--isearch
                          "가나 한글 다라"
                          (vconcat (key-parse toggle) (init-input-test--hangul-geul-keys))))
                   (list toggle "한글" "가나 한글 다라" "korean-hangul390")))))

(ert-deftest init-input-test-isearch-hanja-keys-keep-search ()
  ;; 조합 중이 아닐 때 한자 키는 검색을 끝내거나 버퍼를 바꾸지 않아야 함.
  (dolist (hanja '(kanji Hangul_Hanja))
    (should (equal (cons hanja (init-input-test--isearch "xx ab 한" (vector ?a hanja ?b)))
                   (list hanja "ab" "xx ab 한" nil)))
    ;; 조합 중에는 입력기 키맵이 받아 검색 문자열의 음절을 한자로 바꿈(RET로 첫 후보 선택).
    (let ((result (init-input-test--isearch
                   "xx 漢 한"
                   (vconcat (key-parse "S-SPC")
                            (seq-take (init-input-test--hangul-geul-keys) 3)
                            (vector hanja 'return)))))
      (should (= (length (car result)) 1))
      (should (eq (aref char-script-table (aref (car result) 0)) 'han))
      (should (equal (nth 1 result) "xx 漢 한")))))

(ert-deftest init-input-test-os-ime-hook-safe-without-frame ()
  ;; 훅 등록과, 그래픽 프레임이 없는 batch에서 오류 없이 nil을 돌려주는지만 확인함.
  ;; OS IME를 실제로 닫는 동작은 init-input-test-real-gui-closes-os-ime(EMACS_TEST_GUI=1)에서만 검증됨.
  (should (memq #'init-input-close-os-ime input-method-activate-hook))
  (should-not (init-input-close-os-ime)))

;;; 새 Emacs 프로세스 테스트
;; 이 파일은 키 계산을 위해 quail/hangul을 미리 로드하므로, 입력기를 한 번도 켜지 않은
;; 상태(quail/hangul 미로드)는 새 프로세스에서 확인함.

(defun init-input-test--run-child (form &rest emacs-args)
  "새 Emacs(-Q EMACS-ARGS)에서 init-input만 로드하고 FORM의 값을 돌려받는다."
  (let* ((result-file (make-temp-file "init-input-test-child-" nil ".eld"))
         (script-file (make-temp-file "init-input-test-child-" nil ".el")))
    (unwind-protect
        (progn
          (with-temp-file script-file
            (insert ";;; -*- lexical-binding: t; -*-\n")
            ;; 모듈 로드 오류가 나도 창이 남지 않도록 결과를 기록한 뒤 항상 종료함.
            (prin1 `(let ((result
                           (condition-case err
                               (progn
                                 (setq load-prefer-newer t)
                                 (add-to-list 'load-path
                                              ,(expand-file-name "user-lisp"
                                                                 test-helper-project-root))
                                 (require 'init-input)
                                 (sit-for 0.5)
                                 ,form)
                             (error (list 'error (error-message-string err))))))
                      (with-temp-file ,result-file
                        (let ((print-escape-multibyte t))
                          (prin1 result (current-buffer))))
                      (kill-emacs 0))
                   (current-buffer)))
          (should (eq 0 (apply #'call-process
                               (expand-file-name invocation-name invocation-directory)
                               nil nil nil
                               (append '("-Q") emacs-args (list "-l" script-file)))))
          (with-temp-buffer
            (insert-file-contents result-file)
            (car (read-from-string (buffer-string)))))
      (delete-file result-file)
      (delete-file script-file))))

(ert-deftest init-input-test-hanja-key-without-input-method ()
  ;; 입력기를 한 번도 켜지 않아 quail/hangul이 없는 상태에서도 한자 키가
  ;; 커서 뒤 한글 음절을 한자로 바꿔야 함(변환 명령 autoload 확인).
  (should (equal (init-input-test--run-child
                  '(progn
                     (let ((hangul-loaded-before (featurep 'hangul))
                           (bindings (mapcar #'keymap-global-lookup
                                             '("<kanji>" "<Hangul_Hanja>"))))
                       (with-temp-buffer
                         (set-window-buffer (selected-window) (current-buffer))
                         (insert "한")
                         (goto-char (point-min))
                         (execute-kbd-macro [kanji return])
                         (list hangul-loaded-before bindings
                               (aref char-script-table (char-after (point-min)))))))
                  "--batch")
                 '(nil (hangul-to-hanja-conversion hangul-to-hanja-conversion) han))))

;;; 실제 GUI 프레임 테스트 (EMACS_TEST_GUI=1)

(defun init-input-test--gui-enabled-p ()
  (and (eq system-type 'windows-nt)
       (equal (getenv "EMACS_TEST_GUI") "1")))

(defun init-input-test--run-gui (form)
  "그래픽 프레임이 있는 새 Emacs에서 init-input을 로드하고 FORM의 값을 돌려받는다."
  (init-input-test--run-child form))

(ert-deftest init-input-test-real-gui-closes-os-ime ()
  :tags '(:gui)
  (skip-unless (init-input-test--gui-enabled-p))
  ;; OS IME가 열린(한글 조합) 상태에서 Emacs 입력기를 켜면 OS IME가 닫혀야 이중 조합이 없음.
  (should (equal (init-input-test--run-gui
                  '(progn
                     (w32-set-ime-open-status t)
                     (sit-for 0.3)
                     (let ((before (w32-get-ime-open-status)))
                       (switch-to-buffer (get-buffer-create "init-input-gui"))
                       (activate-input-method default-input-method)
                       (sit-for 0.3)
                       (list before (w32-get-ime-open-status) current-input-method))))
                 '(t nil "korean-hangul390"))))

(ert-deftest init-input-test-real-gui-hangul-key-name ()
  :tags '(:gui)
  (skip-unless (and (init-input-test--gui-enabled-p) (executable-find "pwsh")))
  ;; 창에 VK_HANGUL(0x15)/VK_HANJA(0x19) 키 메시지를 보내 Emacs가 받는 키 이름과 바인딩을 확인함.
  ;; PostMessage는 OS IME를 거치지 않으므로 "키 이름" 검증이며 물리 키보드 동작 검증은 아님.
  (let ((post-script (make-temp-file "init-input-test-post-" nil ".ps1")))
    (unwind-protect
        (progn
          (with-temp-file post-script
            (insert "param([string]$Hwnd)\n"
                    "Add-Type -Namespace W -Name U -MemberDefinition '[DllImport(\"user32.dll\")] public static extern bool PostMessage(System.IntPtr h, uint m, System.IntPtr w, System.IntPtr l);'\n"
                    "$h = [System.IntPtr][int64]$Hwnd\n"
                    "foreach ($v in 0x15, 0x19) {\n"
                    "  [void][W.U]::PostMessage($h, 0x100, [System.IntPtr]$v, [System.IntPtr]1)\n"
                    "  Start-Sleep -Milliseconds 200\n"
                    "  [void][W.U]::PostMessage($h, 0x101, [System.IntPtr]$v, [System.IntPtr]0xC0000001)\n"
                    "  Start-Sleep -Milliseconds 200\n"
                    "}\n"))
          (should (equal (init-input-test--run-gui
                          `(progn
                             (start-process "post" nil "pwsh" "-NoProfile" "-File"
                                            ,post-script (frame-parameter nil 'window-id))
                             ;; 메시지가 오지 않아도 테스트가 멈추지 않도록 시간 제한을 둠.
                             (with-timeout (15 'timeout)
                               (let* ((hangul-key (read-key-sequence-vector nil))
                                      (hanja-key (read-key-sequence-vector nil)))
                                 (list hangul-key (key-binding hangul-key)
                                       hanja-key (key-binding hanja-key))))))
                         '([kana] toggle-input-method
                           [kanji] hangul-to-hanja-conversion))))
      (delete-file post-script))))

(provide 'init-input-test)
