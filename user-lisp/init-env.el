;;; init-env.el --- 실행 환경 진단 -*- lexical-binding: t; coding: utf-8; -*-

;; 설정 기능 중 일부는 Emacs 빌드 기능(native-comp, dynamic module, tree-sitter,
;; SQLite)과 외부 도구에 의존하므로, 도입 전에 현재 환경에서 가능한지 점검함.

(defgroup init-env nil
  "Emacs 실행 환경 진단."
  :group 'environment)

(defcustom init-env-required-tools
  '("git" "rg" "fd" "gcc" "clangd" "rust-analyzer" "uv" "node" "pwsh" "ctags"
    "ty" "ruff" "typescript-language-server" "tsc" "lldb-dap"
    "bash-language-server" "shellcheck" "shfmt" "blinter")
  "설정이 사용하는 외부 도구 실행 파일 이름 목록.
gcc는 tree-sitter 문법 컴파일, ctags(universal-ctags)는 citre, ty·ruff는 Python,
lldb-dap은 C/Rust 디버깅, bash-language-server·shellcheck·shfmt는 Bash,
blinter는 Batch 린트에 필요함."
  :type '(repeat string)
  :group 'init-env)

(defun init-env-missing-tools ()
  "`init-env-required-tools' 중 `exec-path'에서 찾지 못한 도구 이름 목록을 반환한다."
  (seq-remove #'executable-find init-env-required-tools))

(defun init-env-report ()
  "Emacs 빌드 기능과 외부 도구 상태를 plist로 반환한다."
  (list :native-comp (and (fboundp 'native-comp-available-p)
                          (native-comp-available-p)
                          t)
        ;; (featurep 'modules)는 모듈 지원 빌드에서도 nil이므로 module-file-suffix로 판단함.
        :modules (and (boundp 'module-file-suffix) module-file-suffix t)
        :treesit (and (fboundp 'treesit-available-p) (treesit-available-p) t)
        :sqlite (and (fboundp 'sqlite-available-p) (sqlite-available-p) t)
        :missing-tools (init-env-missing-tools)))

(defun init-env-format-report (environment-report)
  "ENVIRONMENT-REPORT plist를 한 줄 요약 문자열로 변환한다."
  (let ((status-text (lambda (key) (if (plist-get environment-report key) "OK" "MISSING")))
        (missing-tools (plist-get environment-report :missing-tools)))
    (format "native-comp=%s | modules=%s | treesit=%s | sqlite=%s | missing tools: %s"
            (funcall status-text :native-comp)
            (funcall status-text :modules)
            (funcall status-text :treesit)
            (funcall status-text :sqlite)
            (if missing-tools (string-join missing-tools ", ") "none"))))

(defun init-env-check ()
  "실행 환경을 점검해 에코 영역에 요약하고 결과 plist를 반환한다."
  (interactive)
  (let ((environment-report (init-env-report)))
    (when (called-interactively-p 'interactive)
      (message "환경 점검: %s" (init-env-format-report environment-report)))
    environment-report))

(provide 'init-env)
