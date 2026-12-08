;;; emacs-jira-bridge-menu.el --- Jira 통합 transient 메뉴 -*- lexical-binding: t; coding: utf-8; -*-

;; transient를 시작 때 로드하지 않도록 메뉴 정의를 emacs-jira-bridge.el에서 분리함.
;; `emacs-jira-menu'는 emacs-jira-bridge.el의 autoload로 처음 호출할 때 이 파일이 로드됨.

(require 'transient)
(require 'emacs-jira-bridge)

(transient-define-prefix emacs-jira-menu ()
  "Jira Data Center 통합 제어 메뉴."
  [["jira.el"
    ("i" "이슈 목록 열기 (jira-issues)" jira-issues)
    ("d" "단일 이슈 상세 보기 (jira.el)" emacs-jira-open-in-jira-el)]
   ["org-jira"
    ("g" "내 이슈 목록 동기화 (org-jira)" org-jira-get-issues)
    ("o" "단일 이슈 Org 동기화" emacs-jira-sync-to-org-jira)
    ("r" "현재 Org 이슈 새로고침" org-jira-refresh-issue)
    ("R" "현재 버퍼 전체 이슈 새로고침" org-jira-refresh-issues-in-buffer)
    ("D" "org-jira 디렉터리 열기" emacs-jira-open-org-directory)]
   ["Utilities / Config"
    ("w" "웹 브라우저에서 열기" emacs-jira-browse-issue-in-web)
    ("y" "이슈 키 복사" emacs-jira-copy-issue-key)
    ("u" "이슈 URL 복사" emacs-jira-copy-issue-url)
    ("c" "인증 정보 다시 불러오기" emacs-jira-reload-credentials)
    ("v" "연동 설정 점검" emacs-jira-verify-configuration)]])

(provide 'emacs-jira-bridge-menu)
;;; emacs-jira-bridge-menu.el ends here
