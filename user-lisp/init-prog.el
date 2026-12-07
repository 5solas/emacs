;;; init-prog.el --- C/Rust/Python/TS 코딩 환경 -*- lexical-binding: t; coding: utf-8; -*-

;; tree-sitter 모드, Eglot 언어 서버, 포맷, dape 디버거 설정.
;; - 문법은 M-x init-prog-install-grammars로 한 번에 설치함(git과 gcc 필요). 문법이
;;   설치된 언어만 ts 모드로 바꾸고, 없는 언어는 기존 모드를 씀.
;; - Eglot 업그레이드가 실패하면 다음 시작부터는 다시 시도하지 않음. 원인을 고친 뒤
;;   M-x init-prog-ensure-eglot-version으로 다시 설치함.
;; - Eglot은 코드 액션·이름 바꾸기가 Refactor 라이브러리로 옮겨 간 GNU ELPA 1.26 이상을 씀.
;; - 저장 시 자동 포맷은 하지 않고 C-c c f로 직접 포맷함.

(require 'package)
(require 'treesit)

(defgroup init-prog nil
  "C/Rust/Python/TypeScript 코딩 환경."
  :group 'programming)

;;; tree-sitter 문법

(defcustom init-prog-grammar-languages '(c cpp rust python typescript tsx bash)
  "`init-prog-install-grammars'가 설치하는 tree-sitter 문법 언어 목록."
  :type '(repeat symbol)
  :group 'init-prog)

(defconst init-prog-grammar-sources
  '((c "https://github.com/tree-sitter/tree-sitter-c"
       :commit "3aa2995549d5d8b26928e8d3fa2770fd4327414e")
    (cpp "https://github.com/tree-sitter/tree-sitter-cpp"
         :commit "f41b4f66a42100be405f96bdc4ebc4a61095d3e8")
    (rust "https://github.com/tree-sitter/tree-sitter-rust"
          :commit "18b0515fca567f5a10aee9978c6d2640e878671a")
    (python "https://github.com/tree-sitter/tree-sitter-python"
            :commit "bffb65a8cfe4e46290331dfef0dbf0ef3679de11")
    (typescript "https://github.com/tree-sitter/tree-sitter-typescript"
                :commit "8e13e1db35b941fc57f2bd2dd4628180448c17d5"
                :source-dir "typescript/src")
    (tsx "https://github.com/tree-sitter/tree-sitter-typescript"
         :commit "8e13e1db35b941fc57f2bd2dd4628180448c17d5"
         :source-dir "tsx/src")
    (bash "https://github.com/tree-sitter/tree-sitter-bash"
          :commit "487734f87fd87118028a65a4599352fa99c9cde8"))
  "문법 저장소와 고정 커밋. Emacs 31.1 ts 모드의 쿼리와 맞는 리비전(ABI 15)을 씀.
Emacs를 올린 뒤 하이라이트가 깨지면 새 Emacs의 기본 커밋으로 바꿔야 함.")

;; 각 ts 모드도 같은 언어의 기본 레시피를 뒤에 추가하지만, 앞에 둔 고정 레시피가 우선함.
(dolist (grammar-source (reverse init-prog-grammar-sources))
  (unless (assq (car grammar-source) treesit-language-source-alist)
    (push grammar-source treesit-language-source-alist)))

(defconst init-prog-ts-mode-languages
  '((c-ts-mode c) (c++-ts-mode cpp) (c-or-c++-ts-mode c cpp) (rust-ts-mode rust)
    (python-ts-mode python) (typescript-ts-mode typescript) (tsx-ts-mode tsx)
    (bash-ts-mode bash))
  "켤 ts 모드와 그 모드에 필요한 문법 언어 목록.")

(defun init-prog-enable-ts-modes ()
  "문법이 설치된 ts 모드만 `treesit-enabled-modes'에 넣고 그 목록을 반환한다.
문법 없이 ts 모드로 바꾸면 하이라이트가 없는 버퍼가 되고 열 때마다 설치를 물으므로,
문법이 없는 언어는 기존 모드(python-mode, sh-mode 등)를 그대로 씀."
  (let ((available-modes
         (and (treesit-available-p)
              (mapcar #'car
                      (seq-filter (lambda (mode-languages)
                                    (seq-every-p #'treesit-language-available-p
                                                 (cdr mode-languages)))
                                  init-prog-ts-mode-languages)))))
    ;; setopt로 :set을 실행해야 major-mode-remap-alist에 반영되고, 빠진 모드는 제거됨.
    (setopt treesit-enabled-modes available-modes)
    available-modes))

(defun init-prog-install-grammars ()
  "`init-prog-grammar-languages' 중 아직 없는 문법만 설치하고 설치한 언어 목록을 반환한다."
  (interactive)
  (let ((installed-languages nil))
    (dolist (language init-prog-grammar-languages)
      (unless (treesit-language-available-p language)
        (treesit-install-language-grammar language (locate-user-emacs-file "tree-sitter"))
        (when (treesit-language-available-p language)
          (push language installed-languages))))
    (setq installed-languages (nreverse installed-languages))
    ;; 새로 설치한 문법의 ts 모드를 재시작 없이 바로 켬.
    (when installed-languages
      (init-prog-enable-ts-modes))
    (when (called-interactively-p 'interactive)
      (message "tree-sitter 문법 설치: %s"
               (if installed-languages
                   (mapconcat #'symbol-name installed-languages ", ")
                 "모두 설치되어 있음")))
    installed-languages))

;; 문법이 있는 언어는 기존 모드(python-mode 등)를 열 때 ts 모드로 바꿈.
(init-prog-enable-ts-modes)

;; ts 모드를 직접 켰는데 문법이 없으면 대화형 세션은 설치 여부를 물음. batch에서는
;; y-or-n-p가 표준 입력을 기다리며 멈추므로 묻지 않음.
(when noninteractive
  (setq treesit-auto-install-grammar 'never))

;;; Eglot 버전

(defconst init-prog-eglot-minimum-version '(1 26)
  "필요한 GNU ELPA Eglot 최소 버전. 1.25부터 코드 액션이 Refactor 라이브러리로 옮겨 감.")

(defun init-prog--eglot-version-satisfied-p ()
  "ELPA로 설치한 Eglot이 `init-prog-eglot-minimum-version' 이상이면 t를 반환한다.
내장 Eglot은 package-alist에 없으므로 충족하지 않은 것으로 봄."
  (let ((installed-descriptors (cdr (assq 'eglot package-alist))))
    (and installed-descriptors
         (version-list-<= init-prog-eglot-minimum-version
                          (package-desc-version (car installed-descriptors)))
         t)))

(defun init-prog--archive-eglot-descriptor ()
  "패키지 목록에서 최소 버전을 충족하는 Eglot 설명자를 찾는다."
  (seq-find (lambda (descriptor)
              (version-list-<= init-prog-eglot-minimum-version
                               (package-desc-version descriptor)))
            (cdr (assq 'eglot package-archive-contents))))

(defcustom init-prog-upgrade-eglot-on-load t
  "non-nil이면 모듈을 로드할 때 Eglot 버전을 확인하고 필요하면 GNU ELPA에서 설치함.
한 번 실패하면 다음 시작부터는 다시 시도하지 않고 안내 메시지만 남김. 테스트는 네트워크
접속을 막으려고 nil로 둠."
  :type 'boolean
  :group 'init-prog)

(defun init-prog--eglot-upgrade-failure-file ()
  "Eglot 업그레이드 실패를 기록하는 파일. Git이 무시하는 package-user-dir 안에 둠."
  (expand-file-name "init-prog-eglot-upgrade-failed" package-user-dir))

(defun init-prog-ensure-eglot-version ()
  "ELPA Eglot이 없거나 최소 버전 미만일 때만 GNU ELPA에서 설치한다.
이미 충족하면 네트워크에 접속하지 않고 nil을 반환함. 설치했으면 t를 반환하고, 실패하면
오류를 냄. 이전 실패 기록은 설치에 성공하면 지움."
  (interactive)
  (if (init-prog--eglot-version-satisfied-p)
      (progn
        (when (called-interactively-p 'interactive)
          (message "Eglot이 이미 %s 이상입니다"
                   (mapconcat #'number-to-string init-prog-eglot-minimum-version ".")))
        nil)
    ;; 목록 갱신이 GNU ELPA 서명 키(package-keyring.gpg)도 가져오므로, 캐시된 목록에
    ;; Eglot이 있어도 설치 전에 항상 갱신함.
    (package-refresh-contents)
    (let ((eglot-descriptor (init-prog--archive-eglot-descriptor))
          ;; 내장 패키지를 ELPA 버전으로 올리려면 이 변수가 필요함.
          (package-install-upgrade-built-in t))
      (unless eglot-descriptor
        (error "패키지 목록에 Eglot %s 이상이 없음"
               (mapconcat #'number-to-string init-prog-eglot-minimum-version ".")))
      (package-install eglot-descriptor))
    (let ((failure-file (init-prog--eglot-upgrade-failure-file)))
      (when (file-exists-p failure-file)
        (delete-file failure-file)))
    t))

(defun init-prog--upgrade-eglot-on-load ()
  "모듈 로드 시 Eglot을 확인한다. 실패는 기록하고 경고로 바꿔 시작을 막지 않는다.
이전에 실패한 기록이 있으면 시작마다 네트워크에 접속하거나 경고를 남기지 않도록
다시 시도하지 않고 수동 명령만 안내함."
  (let ((failure-file (init-prog--eglot-upgrade-failure-file)))
    (cond
     ((init-prog--eglot-version-satisfied-p)
      (when (file-exists-p failure-file)
        (delete-file failure-file)))
     ((file-exists-p failure-file)
      (message "이전 Eglot 업그레이드가 실패해 다시 시도하지 않습니다. M-x init-prog-ensure-eglot-version으로 다시 시도하세요."))
     (t
      (condition-case install-error
          (init-prog-ensure-eglot-version)
        (error
         (make-directory (file-name-directory failure-file) t)
         (let ((coding-system-for-write 'utf-8-unix))
           (write-region (concat (error-message-string install-error) "\n")
                         nil failure-file nil 'silent))
         (display-warning 'init-prog
                          (format "Eglot 업그레이드 실패: %s (다음 시작부터는 다시 시도하지 않음. M-x init-prog-ensure-eglot-version으로 다시 시도)"
                                  (error-message-string install-error))
                          :warning)))))))

;; 다른 모듈이 Eglot을 로드하기 전에 올려야 하므로 모듈 로드 시 확인함.
(when init-prog-upgrade-eglot-on-load
  (init-prog--upgrade-eglot-on-load))

;;; Eglot 언어 서버

(defcustom init-prog-server-programs
  '(((python-mode python-ts-mode) "ty" "server")
    ((rust-ts-mode rust-mode)
     "rust-analyzer" :initializationOptions (:check (:command "clippy")))
    ((c-mode c-ts-mode c++-mode c++-ts-mode c-or-c++-mode c-or-c++-ts-mode)
     . init-prog-clangd-contact)
    ((typescript-ts-mode tsx-ts-mode) . init-prog-typescript-contact))
  "Eglot 기본값보다 앞에 두는 언어 서버 목록. 형식은 `eglot-server-programs'와 같음."
  :type '(repeat sexp)
  :group 'init-prog)

(defvar eglot-server-programs)
(defvar eglot-autoshutdown)
(defvar eglot-watch-files-outside-project-root)
(defvar eglot-events-buffer-config)
(declare-function eglot-ensure "eglot" ())
(declare-function eglot-format-buffer "eglot" ())
(declare-function eglot-managed-p "eglot" ())
(declare-function eglot--major-modes "eglot" (server))

(defcustom init-prog-project-only-watch-modes
  '(typescript-ts-mode tsx-ts-mode python-mode python-ts-mode)
  "프로젝트 밖 폴더 감시 요청을 받아들이지 않을 언어 서버의 major mode 목록.
이 모드를 맡는 서버에만 `eglot-watch-files-outside-project-root'를 nil로 적용함.
tsc 7은 AppData 전체 감시를 요청해 수 분 동안 멈추게 하고, ty는 프로젝트에 .venv가 없으면
전역 site-packages를 감시해 서버를 끌 때마다 감시 해제로 수 초 멈추게 함. 프로젝트 안의
.venv는 프로젝트 안이므로 계속 감시함."
  :type '(repeat symbol)
  :group 'init-prog)

;;; TypeScript 언어 서버 선택

(defvar init-prog--tsc-major-version-cache 'unchecked
  "전역 tsc의 주 버전 번호 캐시. 세션마다 한 번만 확인함.")

(defun init-prog--tsc-major-version ()
  "PATH에 있는 tsc의 주 버전 번호. tsc가 없거나 버전을 읽지 못하면 nil."
  (when (eq init-prog--tsc-major-version-cache 'unchecked)
    (setq init-prog--tsc-major-version-cache
          (when-let* ((tsc-path (executable-find "tsc")))
            (with-temp-buffer
              (and (eq 0 (condition-case nil
                             (call-process tsc-path nil t nil "--version")
                           (error nil)))
                   (progn
                     (goto-char (point-min))
                     (re-search-forward "Version \\([0-9]+\\)" nil t))
                   (string-to-number (match-string 1)))))))
  init-prog--tsc-major-version-cache)

(defun init-prog--project-typescript-major-version (directory)
  "DIRECTORY 또는 상위 폴더의 node_modules/typescript 주 버전 번호. 없으면 nil."
  (when-let* ((package-root
               (locate-dominating-file directory "node_modules/typescript/package.json")))
    (condition-case nil
        (with-temp-buffer
          (insert-file-contents
           (expand-file-name "node_modules/typescript/package.json" package-root))
          (let ((version (gethash "version" (json-parse-buffer))))
            (and (stringp version)
                 (string-to-number version))))
      (error nil))))

(declare-function project-root "project" (project))

(defun init-prog-typescript-contact (&optional _interactive project)
  "TypeScript 언어 서버 명령을 고른다. `eglot-server-programs'의 contact 함수.
TypeScript 7(네이티브 tsc)에는 tsserver가 없어 typescript-language-server가 시작되지
않으므로, 프로젝트에 TypeScript 5·6이 설치되어 있을 때만 typescript-language-server를
쓰고 그 밖에는 전역 tsc 7 이상의 내장 언어 서버(tsc --lsp)를 씀.
TypeScript는 연결하는 버퍼의 폴더(`default-directory')부터 찾음. 모노레포의 하위 패키지에만
TypeScript가 있어도 서버 사전 확인(`init-prog--server-executable')과 같은 서버를 고르기
위해서이고, PROJECT의 루트는 `default-directory'가 없을 때만 씀."
  (let* ((directory (or default-directory
                        (and project (project-root project))))
         (project-version (init-prog--project-typescript-major-version directory)))
    (if (or (and project-version (< project-version 7))
            (and (null project-version)
                 (< (or (init-prog--tsc-major-version) 0) 7)))
        '("typescript-language-server" "--stdio")
      '("tsc" "--lsp" "--stdio"))))

;;; clangd 명령

(defvar init-prog--gcc-target-cache nil
  "(gcc 경로 . gcc -dumpmachine 결과) 캐시. 같은 gcc는 세션마다 한 번만 확인함.")

(defun init-prog--gcc-target ()
  "PATH에 있는 gcc의 대상 트리플(예: x86_64-w64-mingw32). gcc가 없거나 읽지 못하면 nil."
  (when-let* ((gcc-path (executable-find "gcc")))
    (unless (equal (car init-prog--gcc-target-cache) gcc-path)
      (setq init-prog--gcc-target-cache
            (cons gcc-path
                  (with-temp-buffer
                    (and (eq 0 (condition-case nil
                                   (call-process gcc-path nil t nil "-dumpmachine")
                                 (error nil)))
                         (let ((target (string-trim (buffer-string))))
                           (and (not (string-empty-p target)) target)))))))
    (cdr init-prog--gcc-target-cache)))

(defun init-prog--clangd-query-driver (gcc-directory)
  "GCC-DIRECTORY의 gcc.exe와 g++.exe만 허용하는 clangd --query-driver 인자를 만든다.
clangd의 패턴 비교는 대소문자를 구분하는데, Emacs는 드라이브 문자를 소문자(c:/)로,
PATH에서 찾은 경로는 대문자(C:\\)로 주므로 드라이브 문자는 두 가지를 모두 넣음."
  (let ((drive (substring gcc-directory 0 1))
        (rest (substring gcc-directory 1)))
    (concat "--query-driver="
            (mapconcat #'identity
                       (list (concat (upcase drive) rest "gcc.exe")
                             (concat (downcase drive) rest "gcc.exe")
                             (concat (upcase drive) rest "g++.exe")
                             (concat (downcase drive) rest "g++.exe"))
                       ","))))

(defun init-prog-clangd-contact (&optional _interactive _project)
  "clangd 명령을 고른다. `eglot-server-programs'의 contact 함수.
compile_commands.json이 없으면 clangd는 clang 기본 대상으로 검사하는데, Windows의 기본
대상은 MSVC라 MinGW gcc만 있는 PC에서는 모든 C 파일에 \"stdio.h file not found\"가 남.
그래서 Windows에서 PATH에 gcc가 있으면 기본 플래그(fallbackFlags)의 대상을 gcc 대상으로
두고, gcc로 빌드하는 compile_commands.json도 헤더 경로를 찾도록 --query-driver로 gcc에
물어보게 함. 프로젝트의 compile_commands.json·compile_flags.txt가 있으면 기본 플래그는
쓰지 않고, .clangd의 CompileFlags는 기본 플래그 뒤에 붙으므로 프로젝트 설정이 우선함."
  (let ((gcc-target (and (eq system-type 'windows-nt)
                         (init-prog--gcc-target))))
    (if gcc-target
        ;; 헤더 경로를 묻기 위해 clangd가 실행할 컴파일러는 PATH의 gcc가 있는 폴더의 것만
        ;; 허용함. **/gcc.exe로 열면 저장소의 compile_commands.json이 지정한 임의의 gcc.exe를
        ;; 파일을 여는 것만으로 실행하게 됨.
        `("clangd" ,(init-prog--clangd-query-driver
                     (file-name-directory (car init-prog--gcc-target-cache)))
          :initializationOptions
          (:fallbackFlags ,(vector (concat "--target=" gcc-target))))
      '("clangd"))))

(defun init-prog--server-executable (mode)
  "MODE에 쓸 언어 서버 실행 파일 이름. `init-prog-server-programs'에 없으면 nil.
contact가 함수면 현재 폴더 기준으로 호출해 나온 명령을 씀."
  (seq-some (lambda (server-entry)
              (let ((modes (car server-entry))
                    (contact (cdr server-entry)))
                (and (memq mode (if (listp modes) modes (list modes)))
                     (car (if (functionp contact) (funcall contact) contact)))))
            init-prog-server-programs))

(defvar init-prog--server-check-results (make-hash-table :test #'equal)
  "언어 서버 실행 파일 경로별 --version 실행 결과(t/nil). 세션마다 한 번만 확인함.")

(defun init-prog--server-runs-p (server-path)
  "SERVER-PATH가 --version에 성공하면 t를 반환한다. 결과는 세션 동안 기억함.
rustup 프록시처럼 PATH에는 있지만 구성 요소가 없어 바로 끝나는 서버를 걸러 냄."
  (let ((check-result (gethash server-path init-prog--server-check-results 'unchecked)))
    (when (eq check-result 'unchecked)
      (setq check-result
            (eq 0 (condition-case nil
                      (call-process server-path nil nil nil "--version")
                    (error nil))))
      (puthash server-path check-result init-prog--server-check-results))
    check-result))

(defun init-prog-eglot-ensure ()
  "언어 서버가 PATH에 있고 실행되면 Eglot을 시작하고, 아니면 안내 메시지만 남긴다.
서버 문제로 파일 열기가 실패하지 않도록 오류 대신 메시지를 씀."
  (when buffer-file-name
    (let* ((server-executable (init-prog--server-executable major-mode))
           (server-path (and server-executable (executable-find server-executable))))
      (cond
       ((and server-executable (not server-path))
        (message "%s이(가) PATH에 없어 언어 서버를 시작하지 않습니다. M-x init-env-check로 확인하세요."
                 server-executable))
       ((and server-path (not (init-prog--server-runs-p server-path)))
        (message "%s이(가) 실행되지 않아(--version 실패) 언어 서버를 시작하지 않습니다. M-x init-env-check로 확인하세요."
                 server-executable))
       (t
        (eglot-ensure))))))

;; 문법이 없어 기존 모드(c-mode 등)로 열린 버퍼도 언어 서버를 씀.
(dolist (mode-hook '(c-ts-base-mode-hook c-mode-hook c++-mode-hook rust-ts-mode-hook
                     python-base-mode-hook typescript-ts-base-mode-hook))
  (add-hook mode-hook #'init-prog-eglot-ensure))

;; use-package는 byte-compile할 때 패키지를 미리 로드함. Emacs 31은 init.el의
;; package-initialize보다 먼저 user-lisp/를 컴파일하므로, 그때 내장 Eglot(과 xref,
;; jsonrpc, flymake)이 로드되면 ELPA 버전이 "activated too late" 경고를 냄. 그래서
;; 내장 패키지인 Eglot은 with-eval-after-load로 설정함.
(with-eval-after-load 'eglot
  ;; 서버를 쓰는 버퍼가 모두 닫히면 서버도 종료하고, 이벤트 로그는 남기지 않아 Windows 성능을 아낌.
  (setq eglot-autoshutdown t
        eglot-events-buffer-config '(:size 0 :format full))
  ;; tsc 7과 ty는 프로젝트 밖(AppData 전체, 전역 site-packages)의 폴더 감시도 요청함. 받아들이면
  ;; Windows에서 감시를 붙이고 떼는 데 수 초~수 분 멈추므로 그 서버만 프로젝트 안을 감시함.
  ;; 다른 서버를 위해 전역 기본값(t)은 그대로 둠.
  (cl-defmethod eglot-register-capability :around
    (server (_method (eql 'workspace/didChangeWatchedFiles)) _id &rest _params)
    "`init-prog-project-only-watch-modes'를 맡는 서버는 프로젝트 밖 폴더를 감시하지 않는다."
    (let ((eglot-watch-files-outside-project-root
           (and eglot-watch-files-outside-project-root
                (not (seq-intersection (eglot--major-modes server)
                                       init-prog-project-only-watch-modes)))))
      (cl-call-next-method)))
  ;; Eglot은 연결할 때 설정을 직접 보내므로, 서버가 설정 변경 알림을 동적으로 등록하려
  ;; 하면 경고 없이 받아들임(기본 동작은 연결마다 *Warnings* 경고를 띄움).
  (cl-defmethod eglot-register-capability
    (_server (_method (eql 'workspace/didChangeConfiguration)) _id &rest _params)
    "설정 변경 알림의 동적 등록을 경고 없이 받아들인다."
    nil)
  (cl-defmethod eglot-unregister-capability
    (_server (_method (eql 'workspace/didChangeConfiguration)) _id &rest _params)
    "설정 변경 알림의 동적 등록 해제를 경고 없이 받아들인다."
    nil)
  (dolist (server-entry (reverse init-prog-server-programs))
    (add-to-list 'eglot-server-programs server-entry)))

;;; 코드 액션·이름 바꾸기·포맷

(defun init-prog-code-actions ()
  "코드 액션을 고른다. Eglot 1.25+는 `refactor', 그 이전은 `eglot-code-actions'를 씀."
  (interactive)
  (call-interactively (if (fboundp 'refactor) 'refactor 'eglot-code-actions)))

(defun init-prog-rename ()
  "점 위치의 심볼 이름을 바꾼다. Eglot 1.25+는 `refactor-rename', 그 이전은 `eglot-rename'을 씀."
  (interactive)
  (call-interactively (if (fboundp 'refactor-rename) 'refactor-rename 'eglot-rename)))

(defun init-prog--ruff-format-buffer ()
  "버퍼 내용을 ruff format 표준 입력으로 포맷해 바꾼다. 실패하면 user-error를 낸다."
  (let ((ruff-executable (executable-find "ruff")))
    (unless ruff-executable
      (user-error "ruff가 PATH에 없습니다. M-x init-env-check로 확인하세요"))
    (let ((source-buffer (current-buffer))
          (formatted-buffer (generate-new-buffer " *init-prog-ruff*"))
          (error-file (make-temp-file "init-prog-ruff-")))
      (unwind-protect
          (let* ((coding-system-for-read 'utf-8-unix)
                 (coding-system-for-write 'utf-8-unix)
                 (exit-code
                  (apply #'call-process-region nil nil ruff-executable nil
                         (list formatted-buffer error-file) nil
                         (append '("format")
                                 ;; 파일 이름을 주면 ruff가 프로젝트의 pyproject.toml 설정을 찾음.
                                 ;; Windows는 인자도 coding-system-for-write(UTF-8)로 바꿔 넘겨
                                 ;; 한글 경로가 깨지므로, 시스템 인코딩으로 미리 바꾼 바이트를 넘김.
                                 (and buffer-file-name
                                      (list "--stdin-filename"
                                            (encode-coding-string buffer-file-name
                                                                  locale-coding-system)))
                                 '("-")))))
            (unless (eq exit-code 0)
              (user-error "ruff format 실패: %s"
                          (with-temp-buffer
                            (insert-file-contents error-file)
                            (string-trim (buffer-string)))))
            ;; 바뀐 부분만 고쳐 점 위치와 표시를 유지함.
            (with-current-buffer source-buffer
              (save-restriction
                (widen)
                (replace-region-contents (point-min) (point-max) formatted-buffer))))
        (kill-buffer formatted-buffer)
        (delete-file error-file)))))

(defun init-prog-format-buffer ()
  "버퍼를 포맷한다. Python은 ruff format, 그 외는 언어 서버(Eglot)를 씀."
  (interactive)
  (cond
   ((derived-mode-p 'python-base-mode)
    (init-prog--ruff-format-buffer))
   ((and (fboundp 'eglot-managed-p) (eglot-managed-p))
    (eglot-format-buffer))
   (t
    (user-error "이 버퍼에 연결된 언어 서버가 없어 포맷할 수 없습니다. M-x init-env-check로 확인하세요"))))

(keymap-global-set "C-c c a" #'init-prog-code-actions)
(keymap-global-set "C-c c r" #'init-prog-rename)
(keymap-global-set "C-c c f" #'init-prog-format-buffer)

;;; dape 디버거

(defvar dape-configs)
(declare-function dape-config-get "dape" (config prop))

(defun init-prog-dape-python ()
  "debugpy를 실행할 Python. 프로젝트의 .venv가 있으면 그 Python을, 없으면 PATH의 python을 씀."
  (let* ((venv-relative-path (if (eq system-type 'windows-nt)
                                 ".venv/Scripts/python.exe"
                               ".venv/bin/python"))
         (venv-parent (locate-dominating-file
                       default-directory
                       (lambda (directory)
                         (file-exists-p (expand-file-name venv-relative-path directory))))))
    (if venv-parent
        (expand-file-name venv-relative-path venv-parent)
      (or (executable-find "python") "python"))))

(defun init-prog--dape-ensure-debugpy (config)
  "CONFIG의 Python에 debugpy가 없으면 설치 방법을 알려 주는 user-error를 낸다."
  (let ((python-executable (dape-config-get config 'command)))
    (unless (eq 0 (call-process python-executable nil nil nil
                                "-c" "import debugpy.adapter"))
      (user-error "%s에 debugpy가 없습니다. 프로젝트에서 uv add --dev debugpy로 설치하세요"
                  python-executable))))

(defun init-prog-dape-encode-terminal-arguments (arguments)
  "runInTerminal 요청 ARGUMENTS의 :args를 시스템 인코딩 바이트로 바꾼 사본을 반환한다.
Windows Emacs는 프로세스 인자를 프로세스 입력 인코딩으로 바꿔 넘기는데, init-coding이 그
인코딩을 UTF-8로 두므로 debugpy가 넘긴 한글 경로가 cp949로 잘못 읽혀 프로그램이 실행되지
않음. 미리 `locale-coding-system'으로 바꾼 바이트는 Emacs가 다시 바꾸지 않으므로 프로세스의
입출력 인코딩은 그대로 둔 채 인자만 고칠 수 있음. 실행 파일 이름(첫 인자)은 Emacs가 파일
이름으로 따로 바꾸므로 그대로 두고, 셸로 실행하는 요청은 모든 인자를 바꿈."
  (let* ((encode-argument
          (lambda (argument)
            (if (multibyte-string-p argument)
                (encode-coding-string argument locale-coding-system)
              argument)))
         (terminal-arguments (append (plist-get arguments :args) nil))
         (encoded-arguments
          (if (or (plist-get arguments :argsCanBeInterpretedByShell)
                  (null terminal-arguments))
              (mapcar encode-argument terminal-arguments)
            (cons (car terminal-arguments)
                  (mapcar encode-argument (cdr terminal-arguments))))))
    (plist-put (copy-sequence arguments) :args (vconcat encoded-arguments))))

(defun init-prog-dape-autoport-ipv4 (config)
  "CONFIG의 `port'가 :autoport이면 127.0.0.1에서 빈 포트를 찾아 넣고 반환한다.
dape 기본 함수는 localhost에서 포트를 찾는데, 이 PC에서는 localhost가 ::1로 풀려 포트 0을
받으므로 어댑터에 연결하지 못함. 그래서 `host'가 없거나 localhost이면 127.0.0.1로 둠."
  (when (eq (plist-get config 'port) :autoport)
    (let ((port-probe (make-network-process :name "init-prog-port-probe"
                                            :server t
                                            :host "127.0.0.1"
                                            :service 0)))
      (setq config (plist-put config 'port
                              (unwind-protect
                                  (process-contact port-probe :service)
                                (delete-process port-probe)))))
    (when (member (plist-get config 'host) '(nil "localhost"))
      (setq config (plist-put config 'host "127.0.0.1"))))
  config)

;; use-package는 byte-compile 중이면 매크로를 펼칠 때 패키지를 설치함. Emacs 31은
;; init.el보다 먼저 user-lisp/를 컴파일하므로, 그때 설치하면 위치 정보가 붙은 심볼이
;; package-selected-packages에 들어가 after-init-hook에서 오류가 남. 그래서 컴파일 때
;; 펼치지 않고 로드할 때 펼치도록 eval로 감쌈.
(eval
 '(use-package dape
    :ensure t
    :defer t
    :config
    ;; dape 기본 포트 함수(dape-config-autoport)보다 먼저 실행되도록 앞에 둠.
    (add-to-list 'dape-default-config-functions #'init-prog-dape-autoport-ipv4)
    ;; debugpy는 :console "integratedTerminal"이면 runInTerminal로 dape에 프로그램 실행을
    ;; 맡김. 한글 폴더의 프로젝트도 실행되도록 그 요청의 인자만 시스템 인코딩으로 바꿈.
    (when (eq system-type 'windows-nt)
      (cl-defmethod dape-handle-request :around
        (conn (command (eql 'runInTerminal)) arguments)
        "runInTerminal 인자를 시스템 인코딩으로 바꿔 넘긴다."
        (cl-call-next-method conn command
                             (init-prog-dape-encode-terminal-arguments arguments))))
    (add-to-list 'dape-configs
                 '(init-prog-debugpy
                   modes (python-mode python-ts-mode)
                   ensure init-prog--dape-ensure-debugpy
                   command init-prog-dape-python
                   command-args ("-m" "debugpy.adapter" "--host" "127.0.0.1" "--port" :autoport)
                   host "127.0.0.1"
                   port :autoport
                   :request "launch"
                   :type "python"
                   :cwd dape-cwd
                   :program dape-buffer-default
                   :args []
                   :justMyCode nil
                   :console "integratedTerminal"
                   :showReturnValue t
                   :stopOnEntry nil))
    ;; :program은 빌드 결과 경로(C는 a.exe, Rust는 target/debug/<이름>.exe)로 바꿔 실행함.
    (add-to-list 'dape-configs
                 `(init-prog-lldb
                   modes (c-mode c-ts-mode c++-mode c++-ts-mode rust-mode rust-ts-mode)
                   ensure dape-ensure-command
                   command "lldb-dap"
                   command-cwd dape-command-cwd
                   :type "lldb-dap"
                   :request "launch"
                   :cwd "."
                   :program ,(if (eq system-type 'windows-nt) "a.exe" "a.out"))))
 t)

(provide 'init-prog)
;;; init-prog.el ends here
