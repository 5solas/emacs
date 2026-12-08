;;; init-editing.el --- 한 손 붙여넣기·실행 취소 키 -*- lexical-binding: t; coding: utf-8; -*-

;; 정책: 기본 키(C-w, M-w, C-y, C-/, C-?, C-M-_, C-x u)는 그대로 두고 왼손 한 손 키를 더함.
;; - M-z: yank(붙여넣기). 원래 M-z(zap-to-char)는 M-Z로 옮김. 붙여넣은 직후 M-y로
;;   이전 kill로 바꿀 수 있음(yank 명령이므로 last-command가 yank가 됨).
;; - C-z: undo, C-S-z: undo-redo. 원래 C-z(suspend-frame)는 쓰지 않음.
;; - C-c u: vundo(실행 취소 기록 트리). 처음 쓸 때 로드함. C-x u는 undo 그대로.
;; - 기본 제공 키도 함께 쓸 수 있음: C-Insert(복사, kill-ring-save), S-Insert(붙여넣기, yank),
;;   S-Delete(잘라내기, kill-region). 이 모듈은 이 키들을 건드리지 않음.
;; 한글 입력기(korean-hangul390)가 켜져 있어도 M-z 같은 메타 키는 입력기를 거치지 않고
;; 전역 키맵으로 가므로 동작이 같음.

(declare-function vundo "vundo")

(keymap-global-set "M-z" #'yank)
(keymap-global-set "M-Z" #'zap-to-char)
(keymap-global-set "C-z" #'undo)
(keymap-global-set "C-S-z" #'undo-redo)

;; Emacs 31은 init.el보다 먼저(패키지 활성화 전) user-lisp/를 byte-compile함.
;; use-package는 byte-compile 중이면 :ensure를 컴파일 시점에 실행하고 .elc에서 빼므로,
;; eval로 감싸 매크로 전개와 :ensure를 모듈 로드 시점(init.el의 package-initialize 이후)으로 미룸.
(eval '(use-package vundo
         :ensure t
         :commands vundo
         :bind ("C-c u" . vundo))
      t)

(provide 'init-editing)
