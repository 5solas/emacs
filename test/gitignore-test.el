;;; -*- lexical-binding: t; coding: utf-8; -*-

;; 공개 저장소이므로, Emacs와 모듈이 설정 폴더에 실행 중 만드는 파일 중 비밀값이나
;; 개인 경로가 들어 있는 것은 반드시 Git이 무시해야 함.

(require 'ert)

(defconst gitignore-test--root
  (file-name-directory
   (directory-file-name
    (file-name-directory (or load-file-name buffer-file-name)))))

(defconst gitignore-test--runtime-files
  '(".authinfo" ".authinfo.gpg" "custom.el"
    ;; request.el(jira.el, org-jira가 씀)의 쿠키 저장소: Jira 세션 쿠키가 들어 있음.
    "request/curl-cookie-jar"
    ;; emacsclient 인증 키(데몬 실행 중).
    "server/server"
    ;; Emacs 31의 프로젝트 목록(절대 경로 포함).
    "projects.eld" "projects"
    ;; HOME이 없을 때 Org가 설정 폴더에 만드는 캐시.
    "org-persist/index.eld" ".org-id-locations"
    "org-clock-save.el" "package-quickstart.el" "package-quickstart.elc"
    "tree-sitter/libtree-sitter-c.dll" ".cache/powershell/x"
    "dape-breakpoints" "debug-adapters/x"
    "elpa/x" "transient/history.el" "url/cookies" "recentf" "places"
    "eln-cache/x" "auto-save-list/x" "user-lisp/.user-lisp-autoloads.el"
    "user-lisp/init-env.elc"
    ;; citre(ctags)가 프로젝트 루트에 만드는 기본 tags 파일.
    "tags" ".tags" "src/tags")
  "Git이 무시해야 하는, 실행 중 생기는 파일 경로(설정 폴더 기준).")

(ert-deftest gitignore-test-runtime-files-are-ignored ()
  (skip-unless (and (executable-find "git")
                    (file-exists-p (expand-file-name ".git" gitignore-test--root))))
  (let ((default-directory gitignore-test--root)
        (not-ignored nil))
    (dolist (path gitignore-test--runtime-files)
      ;; --no-index: 이미 추적 중인지와 상관없이 규칙만 검사함.
      (unless (eq 0 (call-process "git" nil nil nil
                                  "check-ignore" "-q" "--no-index" path))
        (push path not-ignored)))
    (should (equal (nreverse not-ignored) nil))))

(ert-deftest gitignore-test-config-files-are-not-ignored ()
  ;; 무시 규칙이 너무 넓어 설정 코드까지 빠지지 않아야 함.
  (skip-unless (and (executable-find "git")
                    (file-exists-p (expand-file-name ".git" gitignore-test--root))))
  (let ((default-directory gitignore-test--root))
    (dolist (path '("init.el" "early-init.el" "user-lisp/init-prog.el" "user-lisp/init-tags.el"
                    "test/run-tests.el" "docs/usage.md" "README.md"))
      (should-not (eq 0 (call-process "git" nil nil nil
                                      "check-ignore" "-q" "--no-index" path))))))

(provide 'gitignore-test)
