;;; -*- lexical-binding: t; coding: utf-8; -*-

;; Windows 기본 인코딩(cp949) 환경에서 Jira REST API의 UTF-8 응답이나
;; 로컬 .org 동기화 파일의 한글이 깨지는 현상을 방지하기 위해 UTF-8을 강제함.
(prefer-coding-system 'utf-8)
(set-default-coding-systems 'utf-8)
(set-terminal-coding-system 'utf-8)
(set-keyboard-coding-system 'utf-8)

(require 'package)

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

;; Emacs 31은 user-lisp/를 시작 시 자동으로 byte-compile하고 load-path에 추가함.
;; 30 이하 또는 user-lisp-auto-scrape를 끈 경우에도 로드되도록 직접 추가함(중복 추가는 무시됨).
(add-to-list 'load-path (expand-file-name "user-lisp" user-emacs-directory))
(add-to-list 'package-archives '("melpa" . "https://melpa.org/packages/") t)
(package-initialize)

(unless (and (package-installed-p 'jira)
             (package-installed-p 'org-jira))
  (unless package-archive-contents
    (package-refresh-contents)))

(require 'use-package)
(require 'init-env)
(require 'emacs-jira-bridge)

(use-package jira
  :ensure t
  :defer t
  :init
  ;; Jira Data Center는 REST API v2와 Bearer 방식의 Personal Access Token을 사용함.
  (setq jira-base-url (emacs-jira-normalize-server-url emacs-jira-server-url)
        jira-api-version 2
        jira-token-is-personal-access-token t)
  :config
  (emacs-jira-reload-credentials))

(use-package org-jira
  :ensure t
  :defer t
  :init
  (setq jiralib-url (emacs-jira-normalize-server-url emacs-jira-server-url)
        jiralib-target-api-version 2
        org-jira-working-dir (expand-file-name "org-jira" user-emacs-directory))
  :config
  (make-directory org-jira-working-dir t)
  (emacs-jira-reload-credentials))

(emacs-jira-setup-global-keybindings)
