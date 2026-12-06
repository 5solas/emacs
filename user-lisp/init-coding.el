;;; init-coding.el --- 한글 인코딩 정책과 자동 판별 -*- lexical-binding: t; coding: utf-8; -*-

;; 정책:
;; - 새 파일과 저장은 UTF-8. 기존 파일은 원래 인코딩을 유지한 채 저장함.
;; - 읽을 때는 "UTF-8로 유효하면 UTF-8, 아니면 cp949"로 자동 판별함.
;;   cp949가 우선순위에 없으면 Emacs가 레거시 한글을 iso-latin-1로 오판해 깨뜨림.
;; - 외부 프로그램 출력도 같은 규칙으로 판별함. 한국어 Windows에서는 cmd 메시지와
;;   pwsh -NoProfile 출력은 cp949, python/git/rustc 출력은 UTF-8로 섞여 나오기 때문.
;;   언어 서버(Eglot)와 vc-git은 인코딩을 직접 지정하므로 영향을 받지 않음.
;; 판별이 틀린 버퍼는 C-x RET r (revert-buffer-with-coding-system)로 다시 읽을 수 있음.

(defun init-coding-setup ()
  "UTF-8 기본 인코딩 정책과 한글(cp949) 자동 판별을 적용한다."
  ;; Windows 기본 인코딩(cp949) 환경에서 Jira REST API의 UTF-8 응답이나
  ;; 로컬 .org 동기화 파일의 한글이 깨지는 현상을 방지하기 위해 UTF-8을 강제함.
  (prefer-coding-system 'utf-8)
  (set-default-coding-systems 'utf-8)
  (set-terminal-coding-system 'utf-8)
  (set-keyboard-coding-system 'utf-8)
  (set-coding-system-priority 'utf-8 'cp949)
  ;; 출력 디코딩만 자동 판별로 바꾸고, 줄바꿈 방식과 입력 인코딩(UTF-8)은 유지함.
  (setq default-process-coding-system
        (cons (coding-system-change-text-conversion
               (car default-process-coding-system) 'undecided)
              (cdr default-process-coding-system))))

(provide 'init-coding)
