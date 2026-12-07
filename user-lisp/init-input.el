;;; init-input.el --- 한글 3벌식 390 입력 -*- lexical-binding: t; coding: utf-8; -*-

;; 정책:
;; - 한글은 Emacs 내장 입력기 korean-hangul390(3벌식 390)으로 입력함.
;;   OS IME와 달리 키보드 매크로, 키 바인딩, 버퍼별 입력 상태가 Emacs 안에서 일관되게 동작함.
;; - 전환 키: C-\(기본), S-SPC, 한/영 키. Windows는 한/영 키(VK_HANGUL)를 <kana>로,
;;   한자 키(VK_HANJA)를 <kanji>로 보냄(실측). X11 이름 <Hangul>, <Hangul_Hanja>도 함께 둠.
;; - Emacs 입력기를 켤 때 OS IME가 한글 조합 상태면 두 입력기가 이중으로 조합하므로,
;;   w32-set-ime-open-status로 OS IME를 닫음. OS IME는 평소 영문 상태로 두는 것을 전제로 함.
;; 입력기 자체(quail/hangul)는 처음 켤 때 로드되므로 시작 시간에 영향이 없음.

(defvar hangul-im-keymap)
(defvar isearch-mode-map)

;; quail/hangul은 hangul-input-method-activate만 autoload하므로, 입력기를 켜기 전에도
;; 한자 키가 동작하도록 변환 명령을 직접 autoload함.
(autoload 'hangul-to-hanja-conversion "quail/hangul"
  "Convert the previous hangul character to the corresponding hanja character."
  t)

(defun init-input-close-os-ime ()
  "Windows 그래픽 프레임이면 OS IME를 닫고 t, 아니면 아무것도 하지 않고 nil을 반환한다.
Emacs 입력기와 OS IME가 동시에 한글을 조합하는 것을 막기 위해 입력기 활성화 시 호출함."
  (when (and (eq (framep (selected-frame)) 'w32)
             (fboundp 'w32-set-ime-open-status))
    ;; IME가 없는 자판 등으로 실패해도 입력기 활성화 자체는 계속되어야 함.
    (condition-case nil
        (progn
          (w32-set-ime-open-status nil)
          t)
      (error nil))))

(defun init-input-setup ()
  "3벌식 390 기본 입력기, 전환 키, 한자 키, OS IME 충돌 처리를 적용한다."
  (setq default-input-method "korean-hangul390")
  (dolist (key '("S-SPC" "<kana>" "<Hangul>"))
    (keymap-global-set key #'toggle-input-method))
  (dolist (key '("<kanji>" "<Hangul_Hanja>"))
    (keymap-global-set key #'hangul-to-hanja-conversion))
  ;; 조합 중 한자 키는 입력기 내부 키맵이 처리함. 내장 키맵에는 X11 이름만 있으므로
  ;; Windows 이름(<kanji>)을 추가하여 방금 조합한 음절이 변환되도록 함.
  (with-eval-after-load 'hangul
    (keymap-set hangul-im-keymap "<kanji>" #'hangul-to-hanja-conversion))
  ;; isearch 중에는 isearch-mode-map이 전역 키맵보다 먼저 쓰이고, 거기 없는 키는 검색을 끝낸 뒤
  ;; 버퍼에서 실행됨(S-SPC는 공백 입력으로 잡힘). 전환 키를 C-\처럼 검색 문자열의 입력기
  ;; 전환으로 둠. 한자 키는 조합 중이면 입력기 키맵이 처리하고, 그 밖에는 검색을 끝내고
  ;; 버퍼 글자를 바꾸지 않도록 무시함. isearch는 preload되지만 로드 순서에 기대지 않음.
  (with-eval-after-load 'isearch
    (dolist (key '("S-SPC" "<kana>" "<Hangul>"))
      (keymap-set isearch-mode-map key #'isearch-toggle-input-method))
    (dolist (key '("<kanji>" "<Hangul_Hanja>"))
      (keymap-set isearch-mode-map key #'ignore)))
  (add-hook 'input-method-activate-hook #'init-input-close-os-ime))

(init-input-setup)

(provide 'init-input)
