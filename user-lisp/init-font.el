;;; init-font.el --- 기본 글꼴 Monoplex KR Nerd Font -*- lexical-binding: t; coding: utf-8; -*-

;; 정책:
;; - 영문, 한글, 고정폭(fixed-pitch) 글꼴을 모두 Monoplex KR Nerd Font로 맞춤.
;;   한글 범위는 fontset에도 지정해 Emacs가 다른 한글 글꼴로 대체하지 않도록 함.
;; - 글꼴이 설치되지 않은 PC나 터미널·batch에서는 경고 없이 아무것도 하지 않음.
;;   다른 PC에서 시작이 깨지거나 *Warnings*가 생기지 않게 하기 위함.
;; - 데몬에서 emacsclient -c로 만든 프레임에도 적용되도록 새 프레임 훅에 연결함.
;;   데몬은 시작할 때 그래픽 프레임이 없어서 로드 시점 적용만으로는 부족함.
;; - 적용은 처음 한 번만 하고 바로 훅에서 뺌. 전역 face 기본값과 fontset이 이후
;;   프레임에 그대로 이어지므로, 새 프레임이나 자식 프레임(팝업)이 생길 때마다 다시
;;   적용하면 사용자가 그 뒤에 바꾼 글꼴과 크기(C-x C-M-+ 등)를 되돌리게 됨.
;; - default-frame-alist의 font 항목은 쓰지 않음. 이 모듈은 첫 프레임이 만들어진 뒤에
;;   로드되어 시작 깜빡임을 줄이지 못하고, 새 프레임마다 처음 글꼴과 크기를 강제해
;;   사용자가 바꾼 설정을 되돌리기 때문임.
;; - 한자는 이 글꼴에 없어 Emacs 기본 대체 글꼴을 그대로 씀.
;; - M-x init-font-select로 init-font-presets 중 설치된 글꼴을 골라 바로 적용하고
;;   custom.el에 저장함. 프리셋은 영문·한글을 한 글꼴 안에서 맞춘 글꼴만 두어
;;   한글 2칸 정렬이 깨지지 않게 함(영문·한글 글꼴을 따로 고르는 조합은 제외).
;; 글꼴이나 크기를 바꾸려면 custom.el에서 init-font-family, init-font-height를
;; 설정하거나, 실행 중에 값을 바꾼 뒤 M-x init-font-apply를 실행함.

(defgroup init-font nil
  "기본 글꼴 설정."
  :group 'faces
  :prefix "init-font-")

(defcustom init-font-family "Monoplex KR Nerd Font"
  "영문, 한글, 고정폭 글꼴로 쓸 글꼴 family 이름."
  :type 'string
  :group 'init-font)

(defcustom init-font-height 110
  "기본 글꼴 크기. 1/10 포인트 단위이므로 110은 11pt임."
  :type 'integer
  :group 'init-font)

(defcustom init-font-presets
  '("Monoplex KR Nerd Font" "Jetendard" "Yeomil Mono" "Source Han Mono K")
  "`init-font-select'에서 고를 수 있는 글꼴 family 이름 목록."
  :type '(repeat string)
  :group 'init-font)

(defun init-font--unavailable-reason (frame)
  "FRAME에 글꼴을 적용할 수 없으면 그 이유를 문자열로, 적용할 수 있으면 nil을 반환한다."
  (cond ((not (display-graphic-p frame))
         "그래픽 프레임이 아니어서 글꼴을 적용하지 않음")
        ((not (find-font (font-spec :family init-font-family) frame))
         (format "글꼴 \"%s\"이(가) 설치되어 있지 않아 적용하지 않음" init-font-family))))

(defun init-font-apply (&optional frame report)
  "FRAME(기본값: 선택된 프레임)이 그래픽 프레임이고 글꼴이 있으면 기본 글꼴을 적용한다.
`default'와 `fixed-pitch' face, 한글 fontset을 `init-font-family'로 설정하고 t를
반환한다. 그래픽 프레임이 아니거나 글꼴이 설치되지 않았으면 아무것도 하지 않고
nil을 반환한다. REPORT가 non-nil이면(M-x로 실행하면) 적용하지 못한 이유를 알린다.
한 번 적용하면 새 프레임 훅에서 빠지므로, 이후에는 M-x로 실행할 때만 다시 적용한다."
  (interactive (list nil t))
  (let* ((target-frame (or frame (selected-frame)))
         (reason (init-font--unavailable-reason target-frame)))
    (if reason
        (progn
          (when report
            (message "init-font: %s" reason))
          nil)
      ;; 한글은 기본 fontset(t)에만 지정함. 프레임 fontset은 기본 fontset을 바탕으로
      ;; 하므로 프레임에도 그대로 반영됨.
      ;; 프레임 fontset(nil)을 직접 바꾸면 데몬의 emacsclient -c 프레임이 만들어지는
      ;; 도중(after-make-frame-functions)에 한글을 그릴 때 Emacs가 abort함.
      (set-fontset-font t 'hangul (font-spec :family init-font-family))
      ;; FRAME 인자에 nil을 주면 모든 프레임과 이후 새 프레임의 기본값이 함께 바뀜.
      (set-face-attribute 'default nil
                          :family init-font-family
                          :height init-font-height)
      (set-face-attribute 'fixed-pitch nil :family init-font-family)
      ;; 이후 프레임은 위 기본값을 이어받으므로 다시 적용하지 않도록 훅에서 뺌.
      (remove-hook 'after-make-frame-functions #'init-font-apply)
      t)))

;; 설치된 프리셋만 고를 수 있게 하는 목록과 선택 명령.
(defun init-font-available-presets (&optional frame)
  "`init-font-presets' 중 FRAME(기본값: 선택된 프레임)에 설치된 글꼴을 순서대로 반환한다."
  (let ((target-frame (or frame (selected-frame))))
    (seq-filter (lambda (family)
                  (find-font (font-spec :family family) target-frame))
                init-font-presets)))

(defun init-font-select (family)
  "설치된 프리셋 중 FAMILY를 골라 적용하고 `custom.el'에 저장한다.
적용하지 못하면 저장하지 않고 `init-font-family'를 원래 값으로 둔 채 이유를 알린다."
  (interactive
   (list (let ((candidates (init-font-available-presets)))
           (unless candidates
             (user-error "init-font: %s"
                         (or (init-font--unavailable-reason (selected-frame))
                             "설치된 글꼴 프리셋이 없음")))
           (completing-read "글꼴: " candidates nil t nil nil
                            (car (member init-font-family candidates))))))
  (let ((previous init-font-family))
    (setq init-font-family family)
    (if (init-font-apply)
        (customize-save-variable 'init-font-family family)
      (let ((reason (init-font--unavailable-reason (selected-frame))))
        (setq init-font-family previous)
        (user-error "init-font: %s" (or reason "글꼴을 적용하지 못함"))))))

;; 시작 시 이미 만들어진 그래픽 프레임에 바로 적용함. 데몬처럼 아직 그래픽 프레임이
;; 없으면 처음 생기는 그래픽 프레임에서 훅으로 한 번 적용함.
(unless (init-font-apply)
  (add-hook 'after-make-frame-functions #'init-font-apply))

(provide 'init-font)
