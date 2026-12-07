;;; -*- lexical-binding: t; coding: utf-8; -*-

(require 'ert)
(load (expand-file-name "test-helper.el"
                        (file-name-directory (or load-file-name buffer-file-name)))
      nil t)
(require 'package)
(require 'init-quickstart)

(defmacro init-quickstart-test--with-temporary-quickstart (&rest body)
  "빈 패키지 폴더와 임시 quickstart 파일 경로로 BODY를 실행한다."
  (declare (indent 0))
  `(let* ((temporary-directory (make-temp-file "init-quickstart-test-" t))
          (package-user-dir (expand-file-name "elpa" temporary-directory))
          (package-quickstart-file (expand-file-name "package-quickstart.el"
                                                     temporary-directory))
          (package-quickstart t)
          (init-quickstart--refresh-pending nil))
     (unwind-protect
         (progn ,@body)
       (delete-directory temporary-directory t))))

(ert-deftest init-quickstart-test-refresh-during-init-is-deferred ()
  ;; 시작 중(after-init-time이 nil)에 패키지를 설치하면 quickstart 갱신이
  ;; package-initialize를 다시 불러 "Unnecessary call" 경고가 설치마다 남음.
  (init-quickstart-test--with-temporary-quickstart
    (let ((after-init-time nil)
          (warning-buffer-name "*Warnings*"))
      (when (get-buffer warning-buffer-name)
        (kill-buffer warning-buffer-name))
      (init-quickstart-setup)
      (package--quickstart-maybe-refresh)
      (should-not (file-exists-p package-quickstart-file))
      (should init-quickstart--refresh-pending)
      (should-not (get-buffer warning-buffer-name)))))

(ert-deftest init-quickstart-test-refresh-after-init-when-pending ()
  (init-quickstart-test--with-temporary-quickstart
    (setq init-quickstart--refresh-pending t)
    (with-temp-file package-quickstart-file (insert ";; old\n"))
    (init-quickstart-refresh-after-init)
    (should-not init-quickstart--refresh-pending)
    (should (string-match-p "Quickstart file"
                            (with-temp-buffer
                              (insert-file-contents package-quickstart-file)
                              (buffer-string))))))

(ert-deftest init-quickstart-test-refresh-after-init-when-missing ()
  (init-quickstart-test--with-temporary-quickstart
    (init-quickstart-refresh-after-init)
    (should (file-exists-p package-quickstart-file))))

(ert-deftest init-quickstart-test-no-refresh-when-current ()
  (init-quickstart-test--with-temporary-quickstart
    (with-temp-file package-quickstart-file (insert ";; current\n"))
    (init-quickstart-refresh-after-init)
    (should (equal (with-temp-buffer
                     (insert-file-contents package-quickstart-file)
                     (buffer-string))
                   ";; current\n"))))

(ert-deftest init-quickstart-test-refresh-after-init-is-immediate ()
  ;; 시작이 끝난 뒤의 설치·삭제는 원래대로 바로 갱신해야 함.
  (init-quickstart-test--with-temporary-quickstart
    (let ((after-init-time (current-time)))
      (init-quickstart-setup)
      (package--quickstart-maybe-refresh)
      (should (file-exists-p package-quickstart-file))
      (should-not init-quickstart--refresh-pending))))

(defun init-quickstart-test--make-package (name)
  "package-user-dir에 NAME 패키지(버전 1.0)를 설치된 것처럼 만든다."
  (let ((package-directory (expand-file-name (format "%s-1.0" name) package-user-dir)))
    (make-directory package-directory t)
    (with-temp-file (expand-file-name (format "%s-pkg.el" name) package-directory)
      (insert (format "(define-package \"%s\" \"1.0\" \"test\" nil)\n" name)))
    (with-temp-file (expand-file-name (format "%s-autoloads.el" name) package-directory)
      (insert (format "(defvar %s-autoloads-loaded t)\n" name)))))

(ert-deftest init-quickstart-test-stale-quickstart-is-repaired ()
  ;; 미뤄 둔 갱신이 사라지면(시작 중 종료, 앞선 after-init 함수의 오류) quickstart 파일에
  ;; 새로 설치한 패키지가 빠진 채 남아, 이후 시작마다 그 패키지가 활성화되지 않음.
  (init-quickstart-test--with-temporary-quickstart
    (let ((package-alist nil)
          (package-activated-list nil)
          (package--initialized nil)
          (package-load-list '(all))
          (load-path load-path))
      (make-directory package-user-dir t)
      (package-quickstart-refresh)
      (init-quickstart-test--make-package 'init-quickstart-test-late)
      (package-initialize)
      ;; quickstart 파일에 없으므로 활성화되지 않은 상태.
      (should-not (memq 'init-quickstart-test-late package-activated-list))
      (init-quickstart-activate-missing)
      (should (memq 'init-quickstart-test-late package-activated-list))
      (should init-quickstart--refresh-pending))))

(ert-deftest init-quickstart-test-refresh-runs-before-module-hooks ()
  ;; 모듈이 after-init-hook에 넣은 함수(예: vertico-mode)가 오류를 내도 갱신은 되어야 함.
  ;; 모듈은 init-quickstart-setup 뒤에 로드되어 훅을 추가함.
  (let ((after-init-hook nil))
    (init-quickstart-setup)
    (add-hook 'after-init-hook #'ignore)
    (should (eq (car after-init-hook) #'init-quickstart-refresh-after-init))))

(provide 'init-quickstart-test)
