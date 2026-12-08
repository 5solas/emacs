;;; init-recent-test.el --- init-recent 모듈 테스트 -*- lexical-binding: t; coding: utf-8; -*-

;; 임시 폴더에 실제 파일을 만들어 최근 파일 목록, 시작 화면 키, 시작 조건을 확인함.
;; 창을 띄우는 시작 테스트는 EMACS_TEST_GUI=1일 때만 실행함.

(require 'ert)
(require 'cl-lib)
(require 'recentf)
(defvar init-recent-display-count)
(load (expand-file-name "test-helper.el"
                        (file-name-directory (or load-file-name buffer-file-name)))
      nil t)

(defun init-recent-test--require-module ()
  "init-recent를 로드하고 테스트가 사용자 recentf 파일을 건드리지 않게 한다."
  (let ((load-prefer-newer t))
    (require 'init-recent))
  (defvar recentf-save-file)
  (setq recentf-save-file (make-temp-file "init-recent-test-save-")))

(defmacro init-recent-test--with-files (names-var &rest body)
  "임시 폴더에 파일을 만들고 NAMES-VAR에 경로 목록을 묶어 BODY를 실행한다.
NAMES-VAR 앞에 (DIR 파일이름...) 형태로 넘긴다."
  (declare (indent 1))
  (let ((dir (make-symbol "dir")))
    `(let* ((,dir (make-temp-file "init-recent-test-" t))
            (,(car names-var)
             (mapcar (lambda (name)
                       (let ((path (expand-file-name name ,dir)))
                         (make-directory (file-name-directory path) t)
                         (with-temp-file path (insert name))
                         path))
                     ',(cdr names-var)))
            (recentf-list nil)
            (init-recent-display-count 20))
       (init-recent-test--require-module)
       (save-window-excursion
         (unwind-protect
             (progn ,@body)
           (when (get-buffer init-recent-buffer-name)
             (kill-buffer init-recent-buffer-name))
           (delete-directory ,dir t))))))

(defun init-recent-test--goto-line-of (path)
  "시작 화면 버퍼에서 PATH가 있는 줄 처음으로 이동한다."
  (goto-char (point-min))
  (let (found)
    (while (and (not found) (not (eobp)))
      (if (equal (get-text-property (point) 'init-recent-file) path)
          (setq found t)
        (forward-line 1)))
    (should found)))

(ert-deftest init-recent-test-recentf-settings ()
  (init-recent-test--require-module)
  (should recentf-mode)
  (should (= recentf-max-saved-items 50))
  (let ((temp-file (expand-file-name "x.txt" temporary-file-directory)))
    (should-not (recentf-include-p "/home/u/.emacs.d/elpa/x.el"))
    (should-not (recentf-include-p "/home/u/.emacs.d/org-jira/PROJ.org"))
    (should-not (recentf-include-p "/ssh:host:/a"))
    (should-not (recentf-include-p temp-file))
    (should-not (recentf-include-p "/home/u/repo/.git/COMMIT_EDITMSG"))
    (should (recentf-include-p "/home/u/work/memo.txt"))))

(ert-deftest init-recent-test-limits-to-20 ()
  (init-recent-test--with-files (files "f01" "f02" "f03" "f04" "f05" "f06" "f07"
                                       "f08" "f09" "f10" "f11" "f12" "f13" "f14"
                                       "f15" "f16" "f17" "f18" "f19" "f20" "f21"
                                       "f22" "f23" "f24" "f25")
    (setq recentf-list (copy-sequence files))
    (should (= (length (init-recent-files)) 20))
    (should (equal (init-recent-files) (cl-subseq files 0 20)))))

(ert-deftest init-recent-test-skips-missing-files ()
  (init-recent-test--with-files (files "a.txt" "b.txt" "c.txt")
    (delete-file (nth 1 files))
    (setq recentf-list (copy-sequence files))
    (should (equal (init-recent-files) (list (nth 0 files) (nth 2 files))))
    (should (bufferp (init-recent-show)))
    (should-not (string-match-p "b\\.txt"
                                (with-current-buffer init-recent-buffer-name
                                  (buffer-string))))))

(ert-deftest init-recent-test-korean-path ()
  (init-recent-test--with-files (files "작업 폴더/메모.txt" "other.txt")
    (setq recentf-list (copy-sequence files))
    (init-recent-show)
    (should (string-match-p (regexp-quote "작업 폴더/메모.txt")
                            (with-current-buffer init-recent-buffer-name
                              (buffer-string))))
    (execute-kbd-macro "1")
    (should (file-equal-p (buffer-file-name (window-buffer (selected-window)))
                          (car files)))
    (kill-buffer (window-buffer (selected-window)))))

(ert-deftest init-recent-test-keys-11th ()
  (init-recent-test--with-files (files "f01" "f02" "f03" "f04" "f05" "f06" "f07"
                                       "f08" "f09" "f10" "f11" "f12")
    (setq recentf-list (copy-sequence files))
    (init-recent-show)
    ;; 0은 10번째 파일을 엶.
    (execute-kbd-macro "0")
    (should (file-equal-p (buffer-file-name (window-buffer (selected-window)))
                          (nth 9 files)))
    (kill-buffer (window-buffer (selected-window)))
    (init-recent-show)
    ;; 11번째는 숫자 키가 없고 줄에서 RET로 엶.
    (with-current-buffer init-recent-buffer-name
      (init-recent-test--goto-line-of (nth 10 files))
      (init-recent-open-at-point))
    (should (file-equal-p (buffer-file-name (window-buffer (selected-window)))
                          (nth 10 files)))
    (kill-buffer (window-buffer (selected-window)))
    (init-recent-show)
    (with-current-buffer init-recent-buffer-name
      (should (eq (keymap-lookup init-recent-mode-map "RET")
                  'init-recent-open-at-point)))))

(ert-deftest init-recent-test-empty ()
  (init-recent-test--with-files (files)
    (should (null files))
    (init-recent-show)
    (should (string-match-p "최근 파일이 없음"
                            (with-current-buffer init-recent-buffer-name
                              (buffer-string))))))

(ert-deftest init-recent-test-global-keys ()
  (init-recent-test--require-module)
  (should (eq (keymap-global-lookup "C-x C-r") 'consult-recent-file))
  (should (eq (keymap-global-lookup "C-c r") 'init-recent-show)))

(ert-deftest init-recent-test-startup-predicate ()
  (init-recent-test--require-module)
  (let ((scratch (get-buffer-create "*scratch*"))
        (file-buffer (generate-new-buffer " *init-recent-file*")))
    (unwind-protect
        (progn
          (with-current-buffer file-buffer
            (setq buffer-file-name "/tmp/init-recent-test-file.txt"))
          (let ((noninteractive t))
            (should-not (init-recent--should-show-at-startup-p scratch)))
          (let ((noninteractive nil))
            (should (init-recent--should-show-at-startup-p scratch))
            (should-not (init-recent--should-show-at-startup-p file-buffer))))
      (with-current-buffer file-buffer (setq buffer-file-name nil))
      (kill-buffer file-buffer))))

(defconst init-recent-test--root test-helper-project-root)

(defun init-recent-test--run-gui (args)
  "ARGS로 GUI Emacs를 실행해 시작 1초 뒤의 창 버퍼 이름 목록을 반환한다."
  (let* ((result-file (make-temp-file "init-recent-test-result-"))
         (recorder (make-temp-file "init-recent-test-recorder-" nil ".el")))
    (unwind-protect
        (progn
          (let ((coding-system-for-write 'utf-8-unix))
            (with-temp-file recorder
              (insert (format ";;; -*- lexical-binding: t -*-
(add-hook 'emacs-startup-hook (lambda () (run-at-time 1 nil (lambda () (let ((coding-system-for-write 'utf-8-unix)) (with-temp-file %S (insert (prin1-to-string (mapcar (lambda (w) (buffer-name (window-buffer w))) (window-list)))))) (kill-emacs)))))"
                              result-file))))
          (apply #'call-process "emacs" nil nil nil
                 (append (list (concat "--init-directory=" init-recent-test--root))
                         args (list "-l" recorder)))
          (let ((coding-system-for-read 'utf-8-unix))
            (with-temp-buffer
              (insert-file-contents result-file)
              (car (read-from-string (buffer-string))))))
      (delete-file result-file)
      (delete-file recorder))))

(ert-deftest init-recent-test-not-shown-with-file ()
  (let* ((file (make-temp-file "init-recent-test-open-" nil ".txt"))
         (name (file-name-nondirectory file)))
    (unwind-protect
        (progn
          ;; batch에서는 기본적으로 시작 화면을 만들지 않음.
          (let ((output (with-temp-buffer
                          (call-process "emacs" nil t nil "--batch"
                                        (concat "--init-directory=" init-recent-test--root)
                                        "--user" ""
                                        "--eval" "(princ (if (get-buffer \"*최근 파일*\") \"shown\" \"none\"))"
                                        file)
                          (buffer-string))))
            (should (string-match-p "none" output)))
          (unless (getenv "EMACS_TEST_GUI")
            (ert-skip "EMACS_TEST_GUI=1일 때만 GUI 시작을 확인함"))
          (should (equal (init-recent-test--run-gui (list file)) (list name))))
      (delete-file file))))

(ert-deftest init-recent-test-shown-without-file ()
  (unless (getenv "EMACS_TEST_GUI")
    (ert-skip "EMACS_TEST_GUI=1일 때만 GUI 시작을 확인함"))
  (should (equal (init-recent-test--run-gui nil) (list "*최근 파일*"))))

(provide 'init-recent-test)
