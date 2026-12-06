;;; -*- lexical-binding: t; coding: utf-8; -*-

;; 인코딩 우선순위는 전역 상태라 테스트 간에 되돌리기 어렵기 때문에,
;; 각 테스트는 별도 Emacs 프로세스에서 init-coding-setup을 적용한 뒤 결과만 돌려받음.
;; 결과는 부모 프로세스의 디코딩 영향을 받지 않도록 ASCII 값(t/nil/심볼)으로만 출력함.

(require 'ert)

(defconst init-coding-test--user-lisp-directory
  (expand-file-name
   "user-lisp"
   (file-name-directory
    (directory-file-name
     (file-name-directory (or load-file-name buffer-file-name))))))

(defconst init-coding-test--korean-text
  "'nonexistent'은(는) 내부 또는 외부 명령, 실행할 수 있는 프로그램, 또는\n배치 파일이 아닙니다.\n"
  "한국어 Windows cmd가 cp949로 출력하는 실제 오류 메시지.")

(defun init-coding-test--eval-after-setup (form)
  "새 Emacs에서 `init-coding-setup'을 적용한 뒤 FORM을 평가한 값을 반환한다."
  (with-temp-buffer
    (let* (;; 명령줄 인자는 Windows ANSI 코드페이지로 변환되므로 한글을 \uXXXX로 이스케이프해 ASCII로 넘김.
           (print-escape-multibyte t)
           (exit-code
           (call-process (expand-file-name invocation-name invocation-directory)
                         ;; stdout만 결과로 읽고 stderr의 경고 메시지는 버림.
                         nil '(t nil) nil
                         "-Q" "--batch"
                         "-L" init-coding-test--user-lisp-directory
                         ;; git checkout 등으로 .el이 .elc보다 새로우면 낡은 .elc 대신 .el을 로드함.
                         "--eval" "(setq load-prefer-newer t)"
                         "-l" "init-coding"
                         "--eval" "(init-coding-setup)"
                         "--eval" (format "(prin1 %S)" form))))
      (unless (eq exit-code 0)
        (error "Child Emacs failed (%s): %s" exit-code (buffer-string)))
      (car (read-from-string (buffer-string))))))

(defun init-coding-test--call-with-encoded-file (coding-system callback-function)
  "한국어 텍스트를 CODING-SYSTEM 바이트로 저장한 임시 파일 경로를 CALLBACK-FUNCTION에 넘긴다."
  (let ((temporary-directory (make-temp-file "init-coding-test-" t)))
    (unwind-protect
        (let ((encoded-file (expand-file-name "korean.txt" temporary-directory)))
          (let ((coding-system-for-write coding-system))
            (write-region init-coding-test--korean-text nil encoded-file nil 'silent))
          (funcall callback-function encoded-file))
      (delete-directory temporary-directory t))))

(defun init-coding-test--shell-command-list (command-text)
  "COMMAND-TEXT를 실행하는 명령 목록. Windows에서는 SHELL 환경 변수와 무관하게
실제 Emacs가 쓰는 cmdproxy를 사용하도록 명시함."
  (if (eq system-type 'windows-nt)
      (list (expand-file-name "cmdproxy.exe" exec-directory) "-c" command-text)
    (list "/bin/sh" "-c" command-text)))

(defun init-coding-test--print-file-command (file-path)
  "FILE-PATH 내용을 표준 출력으로 내보내는 셸 명령 문자열."
  (if (eq system-type 'windows-nt)
      (format "type \"%s\"" (subst-char-in-string ?/ ?\\ file-path))
    (format "cat %s" (shell-quote-argument file-path))))

(defun init-coding-test--shell-output-form (command-text)
  "자식 Emacs에서 COMMAND-TEXT의 출력을 기본 프로세스 디코딩으로 읽는 폼."
  `(with-temp-buffer
     (apply #'call-process (car ',(init-coding-test--shell-command-list command-text))
            nil t nil (cdr ',(init-coding-test--shell-command-list command-text)))
     (buffer-string)))

;;; 파일

(ert-deftest init-coding-test-opens-cp949-file-as-korean ()
  (init-coding-test--call-with-encoded-file
   'cp949-unix
   (lambda (cp949-file)
     (should (equal (init-coding-test--eval-after-setup
                     `(with-current-buffer (find-file-noselect ,cp949-file)
                        (list (coding-system-base buffer-file-coding-system)
                              (equal (buffer-string) ,init-coding-test--korean-text))))
                    '(korean-cp949 t))))))

(ert-deftest init-coding-test-opens-utf-8-file-as-utf-8 ()
  (init-coding-test--call-with-encoded-file
   'utf-8-unix
   (lambda (utf-8-file)
     (should (equal (init-coding-test--eval-after-setup
                     `(with-current-buffer (find-file-noselect ,utf-8-file)
                        (list (coding-system-base buffer-file-coding-system)
                              (equal (buffer-string) ,init-coding-test--korean-text))))
                    '(utf-8 t))))))

(ert-deftest init-coding-test-saving-cp949-file-keeps-cp949 ()
  ;; 레거시 파일을 편집해 저장해도 UTF-8로 조용히 바뀌어 다른 도구에서 깨지지 않아야 함.
  (init-coding-test--call-with-encoded-file
   'cp949-unix
   (lambda (cp949-file)
     (init-coding-test--eval-after-setup
      `(with-current-buffer (find-file-noselect ,cp949-file)
         (goto-char (point-max))
         (insert "추가된 줄\n")
         (save-buffer)
         t))
     (let ((saved-bytes (with-temp-buffer
                          (set-buffer-multibyte nil)
                          (insert-file-contents-literally cp949-file)
                          (buffer-string))))
       (should (equal saved-bytes
                      (encode-coding-string
                       (concat init-coding-test--korean-text "추가된 줄\n")
                       'cp949)))))))

(ert-deftest init-coding-test-new-file-is-saved-as-utf-8 ()
  (let ((temporary-directory (make-temp-file "init-coding-test-" t)))
    (unwind-protect
        (let ((new-file (expand-file-name "new.txt" temporary-directory)))
          (init-coding-test--eval-after-setup
           `(with-current-buffer (find-file-noselect ,new-file)
              (insert "새 파일\n")
              (save-buffer)
              t))
          (should (equal (with-temp-buffer
                           (set-buffer-multibyte nil)
                           (insert-file-contents-literally new-file)
                           (buffer-string))
                         ;; 줄바꿈은 기존 정책(Windows는 CRLF)을 유지하고 UTF-8인지만 검증함.
                         (encode-coding-string "새 파일\n"
                                               (if (eq system-type 'windows-nt)
                                                   'utf-8-dos
                                                 'utf-8-unix)))))
      (delete-directory temporary-directory t))))

;;; 프로세스 출력

(ert-deftest init-coding-test-decodes-cp949-process-output ()
  (init-coding-test--call-with-encoded-file
   'cp949-unix
   (lambda (cp949-file)
     (should (init-coding-test--eval-after-setup
              `(equal ,(init-coding-test--shell-output-form
                        (init-coding-test--print-file-command cp949-file))
                      ,init-coding-test--korean-text))))))

(ert-deftest init-coding-test-decodes-utf-8-process-output ()
  (init-coding-test--call-with-encoded-file
   'utf-8-unix
   (lambda (utf-8-file)
     (should (init-coding-test--eval-after-setup
              `(equal ,(init-coding-test--shell-output-form
                        (init-coding-test--print-file-command utf-8-file))
                      ,init-coding-test--korean-text))))))

(ert-deftest init-coding-test-async-output-detects-after-ascii-prefix ()
  ;; compile 버퍼처럼 ASCII 줄이 먼저 나오고 한글이 나중에 나오는 비동기 출력에서도
  ;; 첫 ASCII 청크 때문에 인코딩이 잘못 고정되지 않아야 함.
  (init-coding-test--call-with-encoded-file
   'cp949-unix
   (lambda (cp949-file)
     (should (init-coding-test--eval-after-setup
              `(with-temp-buffer
                 (let ((process
                        (make-process
                         :name "init-coding-test"
                         :buffer (current-buffer)
                         :command ',(init-coding-test--shell-command-list
                                   (concat "echo ascii-first && "
                                           (init-coding-test--print-file-command
                                            cp949-file))))))
                   (while (process-live-p process)
                     (accept-process-output process 0.1))
                   (accept-process-output nil 0.1)
                   (and (string-match-p "ascii-first" (buffer-string))
                        (string-match-p "내부 또는 외부 명령" (buffer-string))
                        t))))))))

(ert-deftest init-coding-test-decodes-real-cmd-error-message ()
  (skip-unless (and (eq system-type 'windows-nt)
                    (equal (w32-get-console-codepage) 949)))
  (should (init-coding-test--eval-after-setup
           `(and (string-match-p "내부 또는 외부 명령"
                                 ,(init-coding-test--shell-output-form "nonexistentcmd123"))
                 t))))

(ert-deftest init-coding-test-decodes-pwsh-no-profile-output ()
  (skip-unless (and (eq system-type 'windows-nt) (executable-find "pwsh")))
  (should (init-coding-test--eval-after-setup
           '(with-temp-buffer
              (call-process "pwsh" nil t nil "-NoProfile" "-Command"
                            "[char]0xD55C+[char]0xAE00")
              (and (string-match-p "한글" (buffer-string)) t)))))

(provide 'init-coding-test)
