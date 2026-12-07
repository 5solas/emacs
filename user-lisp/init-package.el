;;; init-package.el --- 패키지 서명 확인(gpg) 보정 -*- lexical-binding: t; coding: utf-8; -*-

;; Git for Windows에 들어 있는 MSYS gpg는 "D:/..." 같은 Windows 경로를 상대 경로로
;; 해석함. package.el은 keyring 폴더(package-gnupghome-dir)를 --homedir로 넘기므로,
;; 이 gpg로는 GNU ELPA·NonGNU ELPA 서명 확인이 항상 실패함. 서명 확인을 끄지 않고,
;; MSYS gpg에 넘기는 --homedir 경로만 "/d/..." 형식으로 바꿔 해결함.

(require 'subr-x)
;; setf로 epg-context 슬롯을 바꾸려면 구조체 정의가 먼저 있어야 함.
(require 'epg)

(defvar init-package--msys-gpg-cache nil
  "gpg 실행 파일 경로별 MSYS 여부 캐시. (경로 . t/nil) 목록.")

(defun init-package-msys-path (path)
  "Windows 경로 PATH를 MSYS 형식(/d/...)으로 바꾼다. 드라이브 문자가 없으면 그대로."
  (let ((slashed (subst-char-in-string ?\\ ?/ path)))
    (if (string-match "\\`\\([A-Za-z]\\):/" slashed)
        (concat "/" (downcase (match-string 1 slashed))
                (substring slashed 2))
      slashed)))

(defun init-package-msys-gpg-p (&optional program)
  "PROGRAM(기본 `epg-gpg-program')이 MSYS gpg면 t를 반환한다.
gpg --version의 Home 줄이 /로 시작하는지로 판단하고, 결과는 경로별로 캐시한다."
  (when-let* ((executable (executable-find (or program
                                               (bound-and-true-p epg-gpg-program)
                                               "gpg"))))
    (let ((cached (assoc executable init-package--msys-gpg-cache)))
      (if cached
          (cdr cached)
        (let ((msys-p
               (with-temp-buffer
                 (and (eq 0 (call-process executable nil t nil "--version"))
                      (progn
                        (goto-char (point-min))
                        (re-search-forward "^Home: /" nil t))
                      t))))
          (push (cons executable msys-p) init-package--msys-gpg-cache)
          msys-p)))))

(defun init-package-gpg-path (path &optional program)
  "gpg PROGRAM에 넘길 형태로 PATH를 바꾼다. MSYS gpg면 /d/... 형식."
  (if (and (eq system-type 'windows-nt) (init-package-msys-gpg-p program))
      (init-package-msys-path path)
    path))

(defun init-package--call-with-gpg-home (function context &rest arguments)
  "CONTEXT의 keyring 경로를 gpg가 이해하는 형식으로 바꿔 FUNCTION을 호출한다.
epg는 gpg 인자를 만드는 순간에만 이 값을 읽으므로, 호출 뒤 원래 값으로 되돌린다."
  (let ((home-directory (epg-context-home-directory context)))
    (if (and home-directory
             (eq system-type 'windows-nt)
             (string-match-p "\\`[A-Za-z]:" home-directory)
             (init-package-msys-gpg-p (epg-context-program context)))
        (progn
          (setf (epg-context-home-directory context)
                (init-package-msys-path home-directory))
          (unwind-protect
              (apply function context arguments)
            (setf (epg-context-home-directory context) home-directory)))
      (apply function context arguments))))

;; --homedir를 붙이는 곳은 이 두 함수뿐임(epg.el).
(advice-add 'epg--start :around #'init-package--call-with-gpg-home)
(advice-add 'epg--list-keys-1 :around #'init-package--call-with-gpg-home)

(provide 'init-package)
