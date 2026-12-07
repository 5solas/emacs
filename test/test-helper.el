;;; test-helper.el --- 테스트 공통 도우미 -*- lexical-binding: t; coding: utf-8; -*-

;; 패키지(MELPA/ELPA)가 필요한 모듈 테스트는 -Q로 실행되므로, 저장소의 elpa/를
;; 직접 초기화해야 설치된 패키지를 찾을 수 있음. 네트워크에는 접속하지 않음.

(require 'package)

(defconst test-helper-project-root
  (file-name-directory
   (directory-file-name
    (file-name-directory (or load-file-name buffer-file-name))))
  "저장소 루트 경로.")

(add-to-list 'load-path (expand-file-name "user-lisp" test-helper-project-root))

;; init.el과 같이 MSYS gpg에서도 서명 확인이 되도록 함.
(with-eval-after-load 'epg (require 'init-package))

;; -Q에서는 user-emacs-directory가 저장소가 아니므로, 저장소에 설치한 tree-sitter
;; 문법을 찾도록 경로를 추가함.
(defvar treesit-extra-load-path)
(with-eval-after-load 'treesit
  (add-to-list 'treesit-extra-load-path
               (expand-file-name "tree-sitter" test-helper-project-root)))

(defvar test-helper--packages-initialized nil)

(defun test-helper-initialize-packages ()
  "저장소의 elpa/를 package-user-dir로 두고 설치된 패키지를 활성화한다."
  (unless test-helper--packages-initialized
    (setq package-user-dir (expand-file-name "elpa" test-helper-project-root)
          ;; package.el 로드 시점의 package-user-dir로 계산된 값이므로 함께 바꿈.
          package-gnupghome-dir (expand-file-name "gnupg" package-user-dir))
    (add-to-list 'package-archives '("melpa" . "https://melpa.org/packages/") t)
    (package-initialize)
    (setq test-helper--packages-initialized t)))

(defun test-helper-package-available-p (package)
  "패키지를 초기화한 뒤 PACKAGE 라이브러리를 찾을 수 있으면 t를 반환한다."
  (test-helper-initialize-packages)
  (and (locate-library (symbol-name package)) t))

(provide 'test-helper)
