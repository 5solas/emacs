;;; -*- lexical-binding: t; coding: utf-8; -*-

;; Windows 기본 인코딩(cp949) 환경에서 Jira REST API의 UTF-8 응답이나
;; 로컬 .org 동기화 파일의 한글이 깨지는 현상을 방지하기 위해 UTF-8을 강제함.
(prefer-coding-system 'utf-8)
(set-default-coding-systems 'utf-8)
(set-terminal-coding-system 'utf-8)
(set-keyboard-coding-system 'utf-8)

(require 'package)
(require 'subr-x)
(require 'auth-source)

;; package.el이 패키지 설치 시 추적 중인 init.el에 custom-set-variables를 자동 기록하여
;; Git 작업 트리가 오염되는 것을 방지함.
(setq custom-file (expand-file-name "custom.el" user-emacs-directory))
(when (file-exists-p custom-file)
  (load custom-file 'noerror 'nomessage))

;; Windows에서 Emacs의 기본 HOME(~)이 %APPDATA%(AppData/Roaming)로 매핑되므로,
;; 현재 설정 디렉터리(user-emacs-directory)에 둔 인증 파일도 우선 탐색하도록 추가함.
(setq auth-sources
      (list (expand-file-name ".authinfo.gpg" user-emacs-directory)
            (expand-file-name ".authinfo" user-emacs-directory)
            "~/.authinfo.gpg"
            "~/.authinfo"
            "~/.netrc"))

(add-to-list 'package-archives '("melpa" . "https://melpa.org/packages/") t)
(package-initialize)

(unless (and (package-installed-p 'jira)
             (package-installed-p 'org-jira))
  (unless package-archive-contents
    (package-refresh-contents)))

(require 'use-package)

(defvar emacs-jira-server-url "https://jira.company.com"
  "Jira Data Center 인스턴스의 기본 URL (끝 슬래시 제외).")

(defun emacs-jira-authinfo-machine-name (server-url)
  "jira.el의 auth-source 조회 규칙에 맞추기 위해 URL에서 스킴과 끝 슬래시를 제거함."
  (replace-regexp-in-string
   "\\`https?://" ""
   (string-remove-suffix "/" server-url)))

(defun emacs-jira-build-bearer-token-header (server-url)
  "Jira Data Center의 Personal Access Token은 Basic 인증 대신 Bearer 헤더를 요구하므로
jiralib-token에 전달할 Authorization 헤더 쌍을 생성함."
  (let* ((machine-name (emacs-jira-authinfo-machine-name server-url))
         (personal-access-token
          (auth-source-pick-first-password :host machine-name)))
    (if (and personal-access-token
             (not (string-empty-p personal-access-token)))
        (cons "Authorization" (concat "Bearer " personal-access-token))
      (display-warning
       'org-jira
       (format "auth-source에서 '%s'의 Personal Access Token을 찾지 못했습니다. .authinfo.gpg 또는 .authinfo 설정을 확인하세요."
               machine-name)
       :warning)
      nil)))

(use-package jira
  :ensure t
  :defer t
  :config
  (setq jira-base-url (string-remove-suffix "/" emacs-jira-server-url)
        ;; Jira Data Center는 REST API v2와 Bearer 방식의 Personal Access Token을 사용함.
        jira-api-version 2
        jira-token-is-personal-access-token t))

(use-package org-jira
  :ensure t
  :defer t
  :init
  (setq jiralib-url (string-remove-suffix "/" emacs-jira-server-url)
        org-jira-working-dir (expand-file-name "org-jira" user-emacs-directory))
  :config
  (make-directory org-jira-working-dir t)
  (let ((authorization-header
         (emacs-jira-build-bearer-token-header emacs-jira-server-url)))
    (when authorization-header
      (setq jiralib-token authorization-header))))
