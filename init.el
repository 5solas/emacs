;;; -*- lexical-binding: t; coding: utf-8; -*-

;; Emacs 31은 user-lisp/를 시작 시 자동으로 byte-compile하고 load-path에 추가함.
;; 30 이하 또는 user-lisp-auto-scrape를 끈 경우에도 로드되도록 직접 추가함(중복 추가는 무시됨).
(add-to-list 'load-path (expand-file-name "user-lisp" user-emacs-directory))

;; UTF-8 기본 정책과 한글(cp949) 자동 판별. 파일을 읽기 전에 적용해야 하므로 가장 먼저 둠.
(require 'init-coding)
(init-coding-setup)

(require 'package)

;; Git for Windows의 MSYS gpg에서도 GNU ELPA 서명 확인이 되도록 함(init-package.el).
;; epg 로드에 35ms가 걸리므로 시작 시가 아니라 gpg를 처음 쓸 때 함께 로드함.
(with-eval-after-load 'epg (require 'init-package))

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
;; quickstart 파일 갱신은 package-initialize를 다시 부르므로, 시작 중 설치로 인한 갱신은
;; 시작이 끝난 뒤 한 번만 하고, 파일이 없으면 그때 만듦(init-quickstart.el).
(require 'init-quickstart)
(init-quickstart-setup)
;; 미뤄 둔 갱신이 사라져 quickstart 파일에 빠진 패키지가 있으면 지금 활성화하고 다시 만듦.
(init-quickstart-activate-missing)

(unless (and (package-installed-p 'jira)
             (package-installed-p 'org-jira))
  (unless package-archive-contents
    (package-refresh-contents)))

(require 'use-package)
(require 'init-env)
(require 'init-modules)
(require 'emacs-jira-bridge)

;; org-jira를 처음 설치하며 byte-compile하면 내장 Org 9.8.7이 먼저 로드되어 ELPA Org로
;; 올릴 수 없게 됨. 그래서 Org 업그레이드(init-org)를 Jira 패키지보다 먼저 처리함.
;; 모듈 로더를 거치므로 init-org에 오류가 나도 경고만 남고 나머지 설정은 계속 로드됨.
(init-modules-load '(init-org))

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

;; 기능 모듈(글꼴, 한글 입력, 검색·자동완성, Git, 코딩, 셸, Org, LLM). 없거나 실패한 모듈은 경고만 남김.
(init-modules-load init-feature-modules)
