;;; init-tags.el --- C/C++ 정의 찾기를 Eglot에서 citre로 잇기 -*- lexical-binding: t; coding: utf-8; -*-

;; xref는 `xref-backend-functions'에서 처음 답한 백엔드 하나만 쓰므로, Eglot(clangd)이 아무것도
;; 찾지 못하면 M-./M-?가 그대로 끝남. 그래서 C/C++ 버퍼에는 두 백엔드를 묶은 `init-tags'
;; 백엔드를 맨 앞에 두고, Eglot 결과가 비었거나 Eglot이 없으면 citre(ctags tags 파일) 결과를 씀.
;; - tags 파일은 M-x citre-update-this-tags-file로 만듦. 없으면 citre 쪽은 빈 결과.
;; - citre-config는 쓰지 않음(citre-mode 자동 활성화 대신 이 백엔드가 citre를 부름).
;; - xref·Eglot·citre는 M-.를 처음 쓸 때 로드됨(시작할 때 로드하지 않음).

(require 'cl-lib)

(defgroup init-tags nil
  "C/C++ 정의 찾기를 Eglot에서 citre로 잇기."
  :group 'tools)

(defcustom init-tags-modes '(c-ts-mode c++-ts-mode c-mode c++-mode)
  "`init-tags' xref 백엔드를 쓰는 주 모드 목록."
  :type '(repeat symbol)
  :group 'init-tags)

(defvar citre-find-definition-backends)
(defvar citre-find-reference-backends)
(declare-function eglot-managed-p "eglot" ())
(declare-function xref-backend-identifier-at-point "xref" (backend))
(declare-function xref-backend-identifier-completion-table "xref" (backend))
(declare-function xref-backend-xref-kinds "xref" (backend))
(declare-function xref-backend-xrefs-by-kind "xref" (backend identifier kind))
(declare-function xref-backend-apropos "xref" (backend pattern))

;;; 백엔드 고르기

(defun init-tags-xref-backend ()
  "`init-tags-modes' 버퍼에서 xref 백엔드 `init-tags'를 반환한다."
  (and (derived-mode-p init-tags-modes) 'init-tags))

(defun init-tags--primary-backend ()
  "Eglot이 이 버퍼를 관리하면 `eglot'을, 아니면 nil을 반환한다."
  (and (fboundp 'eglot-managed-p) (eglot-managed-p) 'eglot))

(defun init-tags--fallback-backend ()
  "citre를 로드할 수 있으면 `citre'를, 아니면 nil을 반환한다."
  (and (require 'citre nil t) 'citre))

;;; 식별자

(defun init-tags--at-point-identifier (backend)
  "점에서 BACKEND의 식별자를 구한다. 오류가 나면 nil."
  (condition-case nil
      (xref-backend-identifier-at-point backend)
    (error nil)))

(defun init-tags--call-at-identifier-point (identifier function)
  "IDENTIFIER를 구한 버퍼·위치에서 FUNCTION을 부른다.
점에서 구한 식별자가 아니면 그대로 부름. FUNCTION은 점에서 구한
것인지(t/nil)를 인자로 받음."
  (let ((buffer (and (stringp identifier)
                     (get-text-property 0 'init-tags-buffer identifier)))
        (position (and (stringp identifier)
                       (get-text-property 0 'init-tags-position identifier))))
    (if (and (buffer-live-p buffer) position)
        (with-current-buffer buffer
          (save-excursion
            (goto-char position)
            (funcall function t)))
      (funcall function nil))))

(defun init-tags--primary-identifier (identifier)
  "IDENTIFIER에 담긴 Eglot 식별자를, 없으면 IDENTIFIER를 반환한다."
  (or (and (stringp identifier)
           (get-text-property 0 'init-tags-primary-identifier identifier))
      identifier))

(defun init-tags--fallback-identifier (backend identifier at-point)
  "citre BACKEND에 넘길 식별자를 반환한다.
AT-POINT이면 점에서 다시 구하고, 아니면 IDENTIFIER의 글자만 씀.
Eglot 식별자는 citre가 알아보지 못하므로 그대로 넘기지 않음."
  (or (and at-point (xref-backend-identifier-at-point backend))
      (and identifier (substring-no-properties (format "%s" identifier)))))

;;; 이어 찾기

(defun init-tags--fallback-find (method identifier at-point)
  "citre로 METHOD 결과를 구한다.
IDENTIFIER와 AT-POINT는 `init-tags--fallback-identifier'에 넘김.
citre 오류(tags 파일 없음 등)는 빈 결과로 봄."
  (let ((fallback (init-tags--fallback-backend)))
    (and fallback
         (condition-case nil
             (let ((fallback-identifier
                    (init-tags--fallback-identifier fallback identifier at-point)))
               (and fallback-identifier
                    (funcall method fallback fallback-identifier)))
           (error nil)))))

(defun init-tags--find (method identifier)
  "IDENTIFIER의 METHOD 결과를 Eglot에서 구하고, 비면 citre에서 구한다.
METHOD는 `xref-backend-definitions' 등. IDENTIFIER를 점에서 구했으면
그 위치에서 찾음. Eglot 오류는 citre도 비었을 때만 다시 알림."
  (init-tags--call-at-identifier-point
   identifier
   (lambda (at-point)
     (let* ((primary (init-tags--primary-backend))
            (primary-error nil)
            (primary-result
             (and primary
                  (condition-case err
                      (funcall method primary
                               (init-tags--primary-identifier identifier))
                    (error (setq primary-error err) nil)))))
       (or primary-result
           (init-tags--fallback-find method identifier at-point)
           (and primary-error (signal (car primary-error) (cdr primary-error))))))))

;; 메서드 정의에는 xref의 제네릭 함수가 필요하므로 xref가 로드된 뒤 정의함. 컴파일할 때
;; xref(ELPA 대체 내장 패키지)를 로드하지 않기 위함.
(with-eval-after-load 'xref
  (cl-defmethod xref-backend-identifier-at-point ((_backend (eql 'init-tags)))
    "점의 식별자를 반환한다. Eglot 식별자를 먼저 씀.
citre가 점에서 다시 구할 수 있도록 버퍼와 위치를 속성에 기록함."
    (let* ((primary (init-tags--primary-backend))
           (primary-identifier (and primary (init-tags--at-point-identifier primary)))
           (identifier
            (or primary-identifier
                (let ((fallback (init-tags--fallback-backend)))
                  (and fallback (init-tags--at-point-identifier fallback))))))
      (when identifier
        (propertize (format "%s" identifier)
                    'init-tags-primary-identifier primary-identifier
                    'init-tags-buffer (current-buffer)
                    'init-tags-position (point)))))

  (cl-defmethod xref-backend-definitions ((_backend (eql 'init-tags)) identifier)
    "Eglot 정의가 없으면 citre 정의를 찾는다."
    (init-tags--find #'xref-backend-definitions identifier))

  (cl-defmethod xref-backend-references ((_backend (eql 'init-tags)) identifier)
    "Eglot 참조가 없으면 citre 참조를 찾는다."
    (init-tags--find #'xref-backend-references identifier))

  (cl-defmethod xref-backend-identifier-completion-table ((_backend (eql 'init-tags)))
    "Eglot이 있으면 Eglot의, 없으면 citre의 식별자 완성 표를 쓴다."
    (let ((backend (or (init-tags--primary-backend) (init-tags--fallback-backend))))
      (and backend
           (condition-case nil
               (xref-backend-identifier-completion-table backend)
             (error nil)))))

  ;; Eglot의 선언·구현 찾기와 apropos가 `init-tags' 때문에 막히지 않도록 그대로 넘김.
  (cl-defmethod xref-backend-xref-kinds ((_backend (eql 'init-tags)))
    "Eglot이 있으면 Eglot이 지원하는 xref 종류를 반환한다."
    (let ((primary (init-tags--primary-backend)))
      (if primary (xref-backend-xref-kinds primary) (cl-call-next-method))))

  (cl-defmethod xref-backend-xrefs-by-kind ((_backend (eql 'init-tags)) identifier kind)
    "Eglot이 있으면 Eglot에서 KIND 종류의 xref를 찾는다."
    (let ((primary (init-tags--primary-backend)))
      (and primary
           (xref-backend-xrefs-by-kind
            primary (init-tags--primary-identifier identifier) kind))))

  (cl-defmethod xref-backend-apropos ((_backend (eql 'init-tags)) pattern)
    "Eglot이 있으면 Eglot의 apropos를 쓴다."
    (let ((primary (init-tags--primary-backend)))
      (if primary (xref-backend-apropos primary pattern) (cl-call-next-method)))))

;;; 버퍼에 백엔드 걸기

(defun init-tags--setup-buffer ()
  "`init-tags-xref-backend'를 이 버퍼 `xref-backend-functions' 맨 앞에 둔다.
`init-tags-modes' 버퍼에서만 동작함. Eglot이 자기 백엔드를 맨 앞에
넣은 뒤에도 앞에 오도록, 이미 있으면 빼고 다시 넣음."
  (when (init-tags-xref-backend)
    (remove-hook 'xref-backend-functions #'init-tags-xref-backend t)
    (add-hook 'xref-backend-functions #'init-tags-xref-backend nil t)))

(dolist (mode init-tags-modes)
  (add-hook (intern (format "%s-hook" mode)) #'init-tags--setup-buffer))
(add-hook 'eglot-managed-mode-hook #'init-tags--setup-buffer)

;;; citre

;; use-package는 byte-compile 중이면 매크로를 펼칠 때 패키지를 설치함. Emacs 31은
;; init.el보다 먼저 user-lisp/를 컴파일하므로, 컴파일 때 펼치지 않고 로드할 때
;; 펼치도록 eval로 감쌈.
(eval
 '(use-package citre
    :ensure t
    :defer t
    :config
    ;; Eglot은 `init-tags'가 먼저 물어보므로 citre가 다시 묻지 않게 함(clangd에
    ;; 같은 요청이 두 번 가지 않음).
    (setq citre-find-definition-backends
          (remq 'eglot citre-find-definition-backends)
          citre-find-reference-backends
          (remq 'eglot citre-find-reference-backends)))
 t)

(provide 'init-tags)
;;; init-tags.el ends here
