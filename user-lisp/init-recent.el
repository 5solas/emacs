;;; init-recent.el --- 최근 파일 시작 화면 -*- lexical-binding: t; coding: utf-8; -*-

;; 인자 없이 시작하면 *scratch* 대신 최근 파일 20개를 보여 주는 화면을 띄움.
;; - 숫자 키 1~9,0이 1~10번 파일을 열고, RET/마우스는 그 줄 파일을 열며, g는 새로 고침, q는 닫음.
;; - C-x C-r은 consult-recent-file(전체 검색), C-c r은 이 화면을 다시 띄움.
;; initial-buffer-choice는 쓰지 않음: 명령줄 파일이 있어도 그 버퍼를 앞에 얹어 창을 나누고,
;; emacsclient 새 프레임에도 적용되기 때문. 대신 emacs-startup-hook에서 *scratch*일 때만 전환함
;; (이 훅은 emacsclient 프레임에서는 실행되지 않음).

(require 'recentf)
(require 'subr-x)

(defgroup init-recent nil
  "최근 파일 시작 화면."
  :group 'convenience)

(defcustom init-recent-display-count 20
  "시작 화면에 보여 줄 최근 파일의 최대 개수."
  :type 'integer
  :group 'init-recent)

(defconst init-recent-buffer-name "*최근 파일*"
  "최근 파일 화면의 버퍼 이름.")

(declare-function consult-recent-file "consult")

;; recentf: 패키지 설치물, Org Jira 동기화 파일, 원격 파일, 임시 파일, git 내부 파일은 기록하지 않음.
(setq recentf-max-saved-items 50
      recentf-save-file (expand-file-name "recentf" user-emacs-directory)
      recentf-exclude
      (list "/elpa/"
            "/org-jira/"
            "\\`/[A-Za-z0-9_-]+:"
            (concat "\\`" (regexp-quote (file-name-as-directory
                                         (expand-file-name temporary-file-directory))))
            "/\\.git/"))

(if after-init-time
    (recentf-mode 1)
  (add-hook 'after-init-hook (lambda () (recentf-mode 1))))

;; 시작 화면은 이 모듈이 대신하므로 기본 시작 화면은 끔(*scratch*가 남아 훅이 판단함).
(setq inhibit-startup-screen t)

(defun init-recent-files ()
  "recentf-list에서 존재하는 로컬 파일만 앞에서부터 최대 `init-recent-display-count'개 반환한다."
  (let (result (count 0))
    (dolist (file recentf-list)
      (when (and (< count init-recent-display-count)
                 (not (file-remote-p file))
                 (file-regular-p file))
        (push file result)
        (setq count (1+ count))))
    (nreverse result)))

(defun init-recent--digit-label (index)
  "0부터 세는 INDEX의 숫자 키 표시를 반환한다. 10번째부터는 공백."
  (cond ((< index 9) (number-to-string (1+ index)))
        ((= index 9) "0")
        (t " ")))

(defun init-recent--render ()
  "현재 버퍼에 최근 파일 목록을 그린다."
  (let ((inhibit-read-only t)
        (files (init-recent-files))
        (index 0))
    (erase-buffer)
    (insert (propertize "최근 파일" 'face 'bold)
            "   C-x C-r: 전체 검색   숫자 키/RET: 열기   g: 새로 고침   q: 닫기\n\n")
    (if (null files)
        (insert "  최근 파일이 없음. C-x C-f로 파일을 열면 여기에 쌓임.\n")
      (dolist (file files)
        (insert (propertize (format "  %s  %s\n" (init-recent--digit-label index) file)
                            'init-recent-file file
                            'mouse-face 'highlight
                            'follow-link t))
        (setq index (1+ index))))
    (goto-char (point-min))
    (when files (forward-line 2))))

(defun init-recent--open (file)
  "FILE을 현재 창에서 연다."
  (if file
      (find-file file)
    (user-error "이 줄에는 파일이 없음")))

(defun init-recent-open-at-point ()
  "커서 줄의 파일을 연다."
  (interactive)
  (init-recent--open (get-text-property (line-beginning-position) 'init-recent-file)))

(defun init-recent-open-at-mouse (event)
  "마우스로 누른 줄의 파일을 연다. EVENT는 마우스 이벤트."
  (interactive "e")
  (let ((position (event-end event)))
    (with-current-buffer (window-buffer (posn-window position))
      (init-recent--open (get-text-property (posn-point position) 'init-recent-file)))))

(defun init-recent-open-by-digit ()
  "눌린 숫자 키에 해당하는 번호(1~9, 0은 10번)의 파일을 연다."
  (interactive)
  (let* ((digit (- (event-basic-type last-command-event) ?0))
         (number (if (zerop digit) 10 digit))
         (file (nth (1- number) (init-recent-files))))
    (init-recent--open file)))

(defun init-recent-refresh ()
  "목록을 다시 그린다."
  (interactive)
  (init-recent--render))

(defvar-keymap init-recent-mode-map
  :doc "최근 파일 화면의 키맵."
  "RET" #'init-recent-open-at-point
  "<mouse-1>" #'init-recent-open-at-mouse
  "<mouse-2>" #'init-recent-open-at-mouse
  "g" #'init-recent-refresh
  "q" #'quit-window)

(dolist (digit '("1" "2" "3" "4" "5" "6" "7" "8" "9" "0"))
  (keymap-set init-recent-mode-map digit #'init-recent-open-by-digit))

(define-derived-mode init-recent-mode special-mode "최근파일"
  "최근 파일 시작 화면 모드."
  (setq-local revert-buffer-function (lambda (&rest _) (init-recent--render))))

(defun init-recent-show ()
  "최근 파일 화면을 만들어 현재 창에 보이고 그 버퍼를 반환한다."
  (interactive)
  (let ((buffer (get-buffer-create init-recent-buffer-name)))
    (with-current-buffer buffer
      (unless (derived-mode-p 'init-recent-mode)
        (init-recent-mode))
      (init-recent--render))
    (switch-to-buffer buffer)
    buffer))

(defun init-recent--should-show-at-startup-p (buffer)
  "시작할 때 최근 파일 화면으로 바꿀지 반환한다.
대화형 시작이고 데몬이 아니며 BUFFER가 파일을 방문하지 않는 *scratch*일 때만 t."
  (and (not noninteractive)
       (not (daemonp))
       (buffer-live-p buffer)
       (equal (buffer-name buffer) "*scratch*")
       (not (buffer-local-value 'buffer-file-name buffer))))

(defun init-recent--startup ()
  "emacs-startup-hook에서 조건이 맞으면 최근 파일 화면으로 바꾼다."
  (when (init-recent--should-show-at-startup-p (window-buffer))
    (init-recent-show)))

(add-hook 'emacs-startup-hook #'init-recent--startup)

(keymap-global-set "C-x C-r" #'consult-recent-file)
(keymap-global-set "C-c r" #'init-recent-show)

(provide 'init-recent)
