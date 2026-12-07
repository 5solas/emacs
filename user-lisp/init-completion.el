;;; init-completion.el --- 검색·탐색·자동완성 -*- lexical-binding: t; coding: utf-8; -*-

;; 구성:
;; - 미니버퍼: vertico(세로 후보 목록) + orderless(공백으로 나눈 단어를 순서와 무관하게 매칭)
;;   + marginalia(후보 설명) + consult(검색·이동 명령) + embark(후보에 대한 동작).
;; - 버퍼 안 자동완성: corfu(팝업) + cape(현재 버퍼 단어·파일 이름 후보 추가).
;;   한글 IME 조합 중 팝업이 끼어들지 않도록 corfu(자동 팝업 포함)는 prog-mode에서만 켬.
;; - 검색 프로그램(rg, fd, consult-git-grep의 git, xref의 rg): 출력은 UTF-8로 읽고,
;;   검색어 인자는 ANSI 코드페이지(cp949)로 넘기거나 ASCII 이스케이프로 바꿈.
;; 모든 패키지는 명령·키·훅으로 지연 로드하므로 시작 시에는 vertico, marginalia,
;; corfu만 after-init-hook에서 켜짐.

(require 'use-package)

;;; 패키지 설치 시점

(defun init-completion--drop-embark-consult-warning (function type message &rest arguments)
  "embark-consult 설치를 권하는 경고만 버리고 나머지는 FUNCTION에 넘긴다.
TYPE, MESSAGE, ARGUMENTS는 `display-warning'의 인자임."
  (unless (and (stringp message)
               (string-match-p "\\`The package embark-consult should be installed" message))
    (apply function type message arguments)))

(defun init-completion--ensure (package ensure-value)
  "use-package의 설치 확인 함수로 PACKAGE를 ENSURE-VALUE에 따라 설치한다.
처음 설치할 때 consult가 컴파일되며 로드된 뒤 embark를 컴파일하면, embark의 확인
코드가 embark-consult가 아직 없다고 판단해 경고를 남김. embark-consult는 바로 뒤에
설치하고, 설치에 실패하면 use-package가 따로 오류를 남기므로 설치하는 동안에만 이
경고를 버림."
  (advice-add 'display-warning :around #'init-completion--drop-embark-consult-warning)
  (unwind-protect
      (funcall use-package-ensure-function package (list ensure-value) nil)
    (advice-remove 'display-warning #'init-completion--drop-embark-consult-warning)))

(defmacro init-completion--use-package (name &rest args)
  "`use-package'와 같지만 :ensure 설치 확인을 byte-compile 때가 아니라 로드할 때 실행한다.
use-package는 byte-compile 중이면 :ensure를 그 자리에서 실행하고 컴파일 결과에는
설치 확인을 남기지 않음. Emacs 31은 시작할 때 init.el의 `package-initialize'보다 먼저
user-lisp/를 byte-compile하므로, 그대로 두면 설치된 패키지도 없다고 판단해 네트워크에
접속하고 다시 설치함. 그래서 ARGS에서 :ensure만 빼내 로드 시점에 직접 실행하고,
나머지 키워드는 그대로 `use-package'에 넘김. NAME과 ARGS는 `use-package'와 같음."
  (declare (indent defun))
  (let ((ensure-value nil)
        (remaining-arguments nil))
    (while args
      (if (eq (car args) :ensure)
          (setq ensure-value (cadr args)
                args (cddr args))
        (push (car args) remaining-arguments)
        (setq args (cdr args))))
    `(progn
       ,@(when ensure-value
           `((init-completion--ensure ',name ',ensure-value)))
       (use-package ,name ,@(nreverse remaining-arguments)))))

;; 시작 시 byte-compile은 패키지가 활성화되기 전에 일어나므로, :init·:config에서 쓰는
;; 지연 로드 패키지의 함수를 컴파일러에 알려 줌.
(declare-function corfu-popupinfo-mode "corfu-popupinfo" (&optional arg))
(declare-function corfu-history-mode "corfu-history" (&optional arg))
(declare-function cape-file "cape" (&optional interactive))
(declare-function cape-dabbrev "cape" (&optional interactive))
(declare-function cape-wrap-buster "cape" (capf &optional valid))

;;; 공통 동작

;; TAB은 들여쓰기가 이미 맞으면 자동완성을 시도함. corfu는 prog-mode에서만 켜므로
;; 후보는 prog-mode에서는 corfu 팝업으로, 다른 모드에서는 기본 *Completions* 창으로 표시함.
(setq tab-always-indent 'complete
      ;; text-mode에서 TAB 완성이 ispell 사전을 뒤지지 않게 함. 한글 문서에서는 쓸모가 없음.
      text-mode-ispell-word-completion nil
      ;; M-x 후보에서 현재 모드에 쓸 수 없는 명령을 숨김.
      read-extended-command-predicate #'command-completion-default-include-p)

;;; 미니버퍼 완성

(init-completion--use-package vertico
  :ensure t
  :hook (after-init . vertico-mode))

(init-completion--use-package orderless
  :ensure t
  :defer t
  :init
  ;; orderless를 기본으로 쓰되, 파일 이름은 partial-completion으로 "~/.e/u"처럼
  ;; 경로 단위 약어를 펼침. Eglot 후보는 서버가 걸러 준 목록을 orderless로만 다시 거름.
  (setq completion-styles '(orderless basic)
        completion-category-defaults nil
        completion-category-overrides '((file (styles partial-completion))
                                        (eglot (styles orderless))
                                        (eglot-capf (styles orderless)))))

(init-completion--use-package marginalia
  :ensure t
  :hook (after-init . marginalia-mode)
  :bind (:map minibuffer-local-map
              ("M-A" . marginalia-cycle)))

;;; 검색·이동

(init-completion--use-package consult
  :ensure t
  :custom
  ;; 한글은 두 음절 단어가 많으므로 consult-ripgrep 등 비동기 검색을 두 글자부터 시작함.
  ;; 기본값 3이면 "검색", "설정" 같은 단어로는 아무것도 보이지 않음.
  (consult-async-min-input 2)
  :bind (("C-x b" . consult-buffer)
         ("C-x 4 b" . consult-buffer-other-window)
         ("C-x p b" . consult-project-buffer)
         ("M-y" . consult-yank-pop)
         ("M-g e" . consult-compile-error)
         ("M-g f" . consult-flymake)
         ("M-g i" . consult-imenu)
         ("M-g o" . consult-outline)
         ("M-s d" . consult-fd)
         ("M-s g" . consult-git-grep)
         ("M-s l" . consult-line)
         ("M-s r" . consult-ripgrep)))

;; xref(M-., M-?, project-find-regexp)의 결과 목록을 consult 미리 보기로 보여 주고,
;; 텍스트 검색은 ripgrep으로 함.
;; use-package는 byte-compile할 때 패키지를 미리 로드하는데, Emacs 31은 패키지를 활성화하기
;; 전에 user-lisp/를 컴파일하므로 내장 xref가 먼저 로드되어 이후 ELPA xref(Eglot이 씀)와
;; 충돌함. 그래서 with-eval-after-load로 설정함.
(defvar xref-search-program)
(defvar xref-search-program-alist)
(defvar xref-show-xrefs-function)
(defvar xref-show-definitions-function)
(declare-function consult-xref "consult-xref" (fetcher &optional alist))

;; xref의 텍스트 검색 명령("xargs -0 -s 10000 rg ...")은 셸(cmdproxy)로 실행되는데,
;; Windows에서 xargs는 Git for Windows의 usr/bin에만 있음. Git Bash에서 실행하면 그 폴더가
;; PATH에 들어가지만 runemacs나 바로 가기로 실행하면 없어서 C-x p g와
;; dired-do-find-regexp가 "'xargs'은(는) ... 아닙니다"로 실패함. PATH나 exec-path에
;; usr/bin을 넣으면 그 안의 find·sort 같은 도구가 다른 명령에도 영향을 주므로, 검색
;; 명령의 xargs만 절대 경로로 바꿈.

(defun init-completion--git-xargs ()
  "Git for Windows에 들어 있는 xargs.exe의 절대 경로를 반환한다. 없으면 nil.
\"git --exec-path\"가 알려 주는 <Git 루트>/mingw64/libexec/git-core(scoop은 ucrt64)에서
세 단계 위를 Git 루트로 보고 <Git 루트>/usr/bin/xargs.exe를 찾음."
  (let ((git (executable-find "git")))
    (when git
      (condition-case nil
          (with-temp-buffer
            ;; 원격 버퍼에서 xref가 로드되어도 로컬 폴더에서 git을 실행함.
            (let ((default-directory (expand-file-name "~/")))
              (when (eq 0 (call-process git nil '(t nil) nil "--exec-path"))
                (let* ((exec-path-directory
                        (car (split-string (buffer-string) "[\r\n]+" t)))
                       (xargs (and exec-path-directory
                                   (expand-file-name
                                    "../../../usr/bin/xargs.exe"
                                    (file-name-as-directory exec-path-directory)))))
                  (and xargs (file-executable-p xargs) xargs)))))
        (error nil)))))

(defun init-completion--xref-use-git-xargs ()
  "xargs가 PATH에 없으면 xref 검색 명령이 Git for Windows의 xargs.exe를 쓰게 한다.
`xref-search-program-alist'에서 \"xargs \"로 시작하는 명령(grep, ripgrep 등)의
xargs를 따옴표로 감싼 절대 경로로 바꿈. 셸이 cmdproxy든 bash든 같은 명령이 되도록
경로는 슬래시로 쓰고 큰따옴표로 감쌈. Git의 xargs도 찾지 못하면 그대로 둠."
  (when (and (eq system-type 'windows-nt)
             (not (executable-find "xargs")))
    (let ((xargs (init-completion--git-xargs)))
      (when xargs
        (setq xref-search-program-alist
              (mapcar (lambda (entry)
                        (if (and (stringp (cdr entry))
                                 (string-match "\\`xargs " (cdr entry)))
                            (cons (car entry)
                                  (replace-match (concat "\"" xargs "\" ")
                                                 t t (cdr entry)))
                          entry))
                      xref-search-program-alist))))))

(with-eval-after-load 'xref
  (setq xref-search-program 'ripgrep
        xref-show-xrefs-function #'consult-xref
        xref-show-definitions-function #'consult-xref)
  (init-completion--xref-use-git-xargs))

(init-completion--use-package embark
  :ensure t
  :bind (("C-." . embark-act)
         ("C-h B" . embark-bindings)))

(init-completion--use-package embark-consult
  :ensure t
  :hook (embark-collect-mode . consult-preview-at-point-mode))

;;; 버퍼 안 자동완성

(init-completion--use-package corfu
  :ensure t
  :hook (after-init . global-corfu-mode)
  :custom
  ;; 한글은 IME 조합 중에도 버퍼에 글자가 들어가므로, 텍스트 모드에서 자동 팝업이 켜지면
  ;; 조합 중인 글자를 후보로 바꾸는 간섭이 생길 수 있음. 실측 전까지 prog-mode에서만 켬.
  (global-corfu-modes '(prog-mode))
  (corfu-auto t)
  (corfu-auto-delay 0.2)
  (corfu-auto-prefix 2)
  (corfu-cycle t)
  :config
  ;; 후보 옆 문서 팝업과, 자주 고른 후보를 앞에 두는 정렬을 켬.
  (corfu-popupinfo-mode 1)
  (corfu-history-mode 1))

(init-completion--use-package cape
  :ensure t
  :defer t
  :init
  ;; 모드별 완성 함수가 후보를 내지 못할 때 파일 이름과 현재 버퍼 단어를 제안함.
  (add-hook 'completion-at-point-functions #'cape-file)
  (add-hook 'completion-at-point-functions #'cape-dabbrev)
  ;; Eglot 후보는 입력할 때마다 서버에서 다시 받아야 하므로 캐시를 쓰지 않게 함.
  (with-eval-after-load 'eglot
    (advice-add 'eglot-completion-at-point :around #'cape-wrap-buster)))

;;; 검색 프로그램 인코딩

(defconst init-completion-rg-coding-system 'utf-8
  "ripgrep 출력을 읽을 때 쓰는 인코딩.
rg는 파일 내용을 바이트 그대로 출력하므로 cp949 파일과 UTF-8 파일이 섞인 폴더를
검색하면 한 출력에 두 인코딩이 섞임. 이때 자동 판별(init-coding)은 전체를 cp949로
읽어 UTF-8 줄까지 깨뜨리므로, 출력은 UTF-8로 고정해 UTF-8 줄만이라도 보존함.
fd와 git grep 출력에도 같은 인코딩을 씀.")

(defconst init-completion--search-program-regexp
  "\\(?:\\`\\|[/\\\\]\\)\\(?:rg\\|fd\\|fdfind\\)\\(?:\\.exe\\)?\\'"
  "`process-coding-system-alist'에서 rg와 fd 실행 파일 이름에 맞는 정규식.")

(defconst init-completion--git-program-regexp
  "\\(?:\\`\\|[/\\\\]\\)git\\(?:\\.exe\\)?\\'"
  "`consult-git-grep' 안에서만 쓰는, git 실행 파일 이름에 맞는 정규식.")

(defun init-completion--search-process-coding-system ()
  "검색 프로세스의 (출력 디코딩 . 인자·입력 인코딩) 쌍을 반환한다.
출력은 `init-completion-rg-coding-system'(CRLF 제거)으로 읽음. Windows의 Emacs는
명령줄 인자를 ANSI 코드페이지로 넘기므로, 인자를 UTF-8로 인코딩하면 검색 프로그램이
한글 검색어를 깨진 패턴으로 받아 아무것도 찾지 못함. 그래서 인자는
`locale-coding-system'(한국어 Windows에서는 cp949)으로 인코딩함."
  (cons (coding-system-change-eol-conversion init-completion-rg-coding-system 'dos)
        (coding-system-change-eol-conversion
         (if (eq system-type 'windows-nt)
             (or locale-coding-system init-completion-rg-coding-system)
           init-completion-rg-coding-system)
         'unix)))

;; consult-ripgrep, consult-fd처럼 rg·fd를 직접 실행하는 경우에 적용됨.
(add-to-list 'process-coding-system-alist
             (cons init-completion--search-program-regexp
                   (init-completion--search-process-coding-system)))

(defun init-completion--call-with-git-grep-coding (function &rest arguments)
  "git 프로세스에 검색용 인코딩을 쓰도록 한 상태로 FUNCTION에 ARGUMENTS를 넘긴다.
git grep 출력은 --null 때문에 자동 판별이 바이너리로 보고 한글을 바이트로 남김.
git 전체에 적용하면 다른 git 호출의 인코딩까지 바뀌므로, `consult-git-grep'이
실행되는 동안(미니버퍼 입력에 따라 git을 실행하는 동안)에만 적용함."
  (let ((process-coding-system-alist
         (cons (cons init-completion--git-program-regexp
                     (init-completion--search-process-coding-system))
               process-coding-system-alist)))
    (apply function arguments)))

(advice-add 'consult-git-grep :around #'init-completion--call-with-git-grep-coding)

;; xref(project-find-regexp, dired-do-find-regexp)는 셸(cmdproxy)과 xargs를 거쳐 rg를
;; 실행하므로 위의 rg 항목이 적용되지 않음. cmdproxy 출력은 --null 때문에 바이너리로
;; 판별되어 UTF-8 줄과 한글 파일 이름이 깨지므로, 출력은 직접 UTF-8로 읽게 함.
;; 검색어는 명령줄(ANSI 코드페이지)로, 파일 목록은 표준 입력(UTF-8)으로 넘어가 한
;; 인코딩으로 둘 다 맞출 수 없음. 그래서 검색어의 한글은 rg 정규식 이스케이프
;; \x{HHHH}로 바꿔 ASCII만 넘김. cp949 파일 안의 한글 줄은 rg 직접 검색과 마찬가지로
;; 한글 검색어로 찾을 수 없음.

(defvar init-completion--xref-ripgrep-search nil
  "non-nil이면 xref가 rg로 검색하는 중임.")

(defun init-completion--escape-non-ascii (pattern)
  "PATTERN의 ASCII 밖 글자를 rg 정규식 이스케이프 \\x{HHHH}로 바꾼다."
  (replace-regexp-in-string "[^[:ascii:]]"
                            (lambda (character)
                              (format "\\x{%X}" (string-to-char character)))
                            pattern t t))

(defun init-completion--xref-search-pattern (pattern)
  "xref가 rg로 검색하는 중이면 PATTERN의 한글을 이스케이프한다."
  (if init-completion--xref-ripgrep-search
      (init-completion--escape-non-ascii pattern)
    pattern))

(defun init-completion--xref-matches-in-files (function regexp files)
  "rg로 검색할 때 출력을 UTF-8로 읽고 검색어를 ASCII로 바꿔 FUNCTION을 부른다.
REGEXP와 FILES는 `xref-matches-in-files'의 인자임."
  (if (eq xref-search-program 'ripgrep)
      (let ((coding-system-for-read (car (init-completion--search-process-coding-system)))
            (init-completion--xref-ripgrep-search t))
        (funcall function regexp files))
    (funcall function regexp files)))

(with-eval-after-load 'xref
  (advice-add 'xref-matches-in-files :around #'init-completion--xref-matches-in-files)
  (advice-add 'xref--regexp-to-extended :filter-return
              #'init-completion--xref-search-pattern))

(provide 'init-completion)
