;;; init-git.el --- Git(Magit) 설정 -*- lexical-binding: t; coding: utf-8; -*-

;; scoop은 git을 shims/git.exe(실행 파일을 다시 띄우는 중계 프로그램)로 PATH에 올리고,
;; 그 shim이 가리키는 Git for Windows의 cmd/git.exe도 실제 git을 자식 프로세스로 띄우는
;; 중계 프로그램임. 그대로 쓰면 Magit이 git을 부를 때마다 프로세스가 한두 개 더 생김.
;; Windows에서는 프로세스 생성이 비싸므로 두 단계를 모두 건너뛴 실제 git.exe를 쓰도록 함.
;; 실제 git.exe는 훅을 실행할 sh를 PATH에서 찾는데, scoop git은 shims/sh.exe를 함께 두므로
;; shim 폴더가 PATH에 있으면 훅도 그대로 동작함.

(defconst init-git--msystem-directories '("ucrt64" "mingw64" "clangarm64")
  "Git for Windows 설치 폴더 안에서 실제 git.exe가 있는 bin/의 상위 폴더 후보.")

(defun init-git--read-shim-target (shim-file)
  "scoop SHIM-FILE의 `path = ...' 줄에 적힌 실행 파일 경로를 반환한다. 없으면 nil."
  (with-temp-buffer
    (insert-file-contents shim-file)
    (goto-char (point-min))
    (when (re-search-forward "^[ \t]*path[ \t]*=[ \t]*\"?\\([^\"\r\n]+?\\)\"?[ \t]*\r?$" nil t)
      (match-string 1))))

(defun init-git--skip-launcher (executable)
  "EXECUTABLE이 Git for Windows의 중계 프로그램이면 같은 설치의 실제 git.exe를 반환한다.
중계 프로그램은 <설치 폴더>/cmd/git.exe와 <설치 폴더>/bin/git.exe이고, 실제 파일은
<설치 폴더>/<ucrt64|mingw64|clangarm64>/bin/git.exe임. 해당하지 않으면 EXECUTABLE을 반환함."
  (let* ((parent-directory (directory-file-name (file-name-directory executable)))
         (root-directory (file-name-directory parent-directory)))
    (or (and (string-equal-ignore-case (file-name-nondirectory executable) "git.exe")
             (member (downcase (file-name-nondirectory parent-directory)) '("cmd" "bin"))
             (seq-find #'file-executable-p
                       (mapcar (lambda (msystem-directory)
                                 (expand-file-name (concat msystem-directory "/bin/git.exe")
                                                   root-directory))
                               init-git--msystem-directories)))
        executable)))

(defun init-git-real-executable (&optional shim-directory)
  "scoop shim을 거치지 않는 실제 git 실행 파일 경로를 반환한다.
SHIM-DIRECTORY(기본값은 `executable-find'로 찾은 git이 있는 폴더)에 git.shim이 있고
그 `path'가 가리키는 파일이 있으면 그 경로를, 아니면 (executable-find \"git\")을 반환한다.
shim이 가리키는 파일이 Git for Windows의 중계 프로그램이면 같은 설치의 실제 git.exe로 바꿈."
  (let* ((found-executable (executable-find "git"))
         (shim-directory (or shim-directory
                             (and found-executable
                                  (file-name-directory found-executable))))
         (shim-file (and shim-directory
                         (expand-file-name "git.shim" shim-directory)))
         (shim-target (and shim-file
                           (file-readable-p shim-file)
                           (init-git--read-shim-target shim-file))))
    (if (and shim-target (file-executable-p shim-target))
        (init-git--skip-launcher (expand-file-name shim-target))
      found-executable)))

;; 아래 설정은 로드할 때 use-package-ensure-elpa로 설치하므로 실행 시에도 필요함.
;; init.el이 이미 로드하므로 추가 비용은 없음.
(require 'use-package)

;; :bind가 만드는 autoload 대상. magit은 C-x g를 처음 누를 때 로드됨.
(declare-function magit-status "magit")

(eval-when-compile
  (defvar byte-compile-current-file)

  (defmacro init-git--use-package (&rest use-package-arguments)
    "`use-package'와 같되 :ensure 설치를 컴파일할 때가 아니라 로드할 때 하도록 펼친다.
use-package는 byte-compile 중이면 :ensure 설치를 그 자리에서 하고 .elc에서는 뺌.
Emacs 31은 init.el보다 먼저(패키지 활성화·MELPA 등록 전) user-lisp/를 컴파일하므로,
그대로 두면 새 PC에서 설치가 실패해 경고가 남고 .elc에는 설치 코드가 없어 패키지가
끝내 설치되지 않음. 그래서 펼칠 때만 컴파일 중이 아닌 것으로 보이게 함."
    (let ((byte-compile-current-file nil))
      (macroexpand-all `(use-package ,@use-package-arguments)
                       macroexpand-all-environment))))

(init-git--use-package magit
  :ensure t
  ;; magit은 C-x g가 비어 있을 때만 스스로 바인딩하므로 명시적으로 바인딩함.
  :bind ("C-x g" . magit-status)
  :custom
  ;; :custom 값은 magit-git이 로드될 때 평가되므로 시작 시간에 영향이 없음. 이 값이 있으면
  ;; magit은 Windows에서 git을 두 번 실행해 경로를 알아내는 기본값 계산을 건너뜀.
  (magit-git-executable (or (init-git-real-executable) "git")))

(provide 'init-git)
