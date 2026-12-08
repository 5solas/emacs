;;; early-init.el --- 시작 성능 및 패키지 초기화 제어 -*- lexical-binding: t; no-byte-compile: t; -*-

;; 시작 중 GC와 파일 핸들러 검사를 멈춰 init.el 및 패키지 로딩 시간을 줄임.
(defvar early-init--saved-file-name-handler-alist nil
  "시작 전 `file-name-handler-alist' 값. after-init-hook에서 복원함.")
(setq early-init--saved-file-name-handler-alist file-name-handler-alist
      gc-cons-threshold most-positive-fixnum
      file-name-handler-alist nil)

;; after-init-hook은 명령줄로 받은 파일(예: emacs secrets.gpg)을 열기 전에 실행되므로
;; 여기서 복원해야 .gpg 복호화 같은 핸들러 의존 동작이 깨지지 않음.
;; init 중 패키지가 추가한 핸들러도 유지하도록 병합함.
(add-hook 'after-init-hook
          (lambda ()
            (setq file-name-handler-alist
                  (delete-dups (append file-name-handler-alist
                                       early-init--saved-file-name-handler-alist)))))

(add-hook 'emacs-startup-hook
          (lambda ()
            (setq gc-cons-threshold (* 32 1024 1024))))

;; init.el이 package-initialize를 직접 호출하므로 시작 시 중복 활성화를 막음.
(setq package-enable-at-startup nil)
;; 패키지 활성화 정보를 package-quickstart.el 하나로 모아 시작 시 읽음. ELPA의 Org·Eglot처럼
;; 내장 패키지를 대체하는 패키지는 그냥 활성화하면 이미 로드된 파일을 모두 검사하느라
;; Windows에서 수 초가 걸림. 패키지를 설치·삭제하면 Emacs가 이 파일을 자동으로 갱신함.
(setq package-quickstart t)

;; LSP 서버의 대용량 JSON 응답을 한 번에 읽도록 기본값(64 KB)보다 크게 잡음.
(setq read-process-output-max (* 1024 1024))

;; Emacs 31은 user-lisp/를 시작 시 byte-compile하므로, .elc가 낡았을 때
;; 수정된 .el을 우선 로드하도록 함.
(setq load-prefer-newer t)

;; 한글 등 글리프가 많은 폰트에서 폰트 캐시 압축으로 인한 멈춤을 방지함.
(setq inhibit-compacting-font-caches t)

(when (eq system-type 'windows-nt)
  ;; LSP 요청처럼 큰 데이터를 서브프로세스에 쓸 때 파이프 버퍼가 작으면 지연이 생김.
  (setq w32-pipe-buffer-size (* 128 1024)))

;; Emacs 31.1의 browse-url.el은 로드될 때 exec-path의 모든 디렉터리를 뒤져 브라우저 실행 파일을
;; 찾는데(`browse-url--find-executable', lynx 검색), `package'가 browse-url을 require하므로
;; 시작마다 약 0.15초가 듦. 검색 실패 시 기본값과 같은 값을 미리 지정해 이 검색을 건너뜀.
;; Windows는 `browse-url-default-windows-browser'를 쓰므로 이 값들은 실제로 쓰이지 않음.
(setq browse-url-firefox-program "firefox"
      browse-url-chrome-program "chromium"
      browse-url-chromium-program "chromium"
      browse-url-text-browser "lynx")
