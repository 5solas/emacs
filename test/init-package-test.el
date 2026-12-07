;;; -*- lexical-binding: t; coding: utf-8; -*-

(require 'ert)
(load (expand-file-name "test-helper.el"
                        (file-name-directory (or load-file-name buffer-file-name)))
      nil t)
(require 'init-package)
(require 'epg)

(ert-deftest init-package-test-msys-path ()
  (should (equal (init-package-msys-path "D:/work/emacs/main/elpa/gnupg")
                 "/d/work/emacs/main/elpa/gnupg"))
  (should (equal (init-package-msys-path "c:\\Users\\kim\\elpa")
                 "/c/Users/kim/elpa"))
  ;; 드라이브 문자가 없는 경로는 그대로 둠.
  (should (equal (init-package-msys-path "/home/kim/elpa") "/home/kim/elpa")))

(ert-deftest init-package-test-keyring-in-windows-path ()
  ;; package.el이 GNU ELPA 서명 확인에 쓰는 것과 같은 방식으로, 드라이브 문자가
  ;; 있는 keyring 폴더에 Emacs 내장 ELPA 공개키를 넣고 다시 읽을 수 있어야 함.
  ;; MSYS gpg에서는 이 경로를 상대 경로로 해석해 실패하던 부분임.
  (skip-unless (executable-find epg-gpg-program))
  (let* ((keyring-directory (make-temp-file "init-package-test-gnupg-" t))
         (package-gnupghome-dir keyring-directory))
    (unwind-protect
        (progn
          (package-import-keyring
           (expand-file-name "package-keyring.gpg" data-directory))
          (let ((context (epg-make-context 'OpenPGP)))
            (setf (epg-context-home-directory context) keyring-directory)
            (should (epg-list-keys context))))
      (delete-directory keyring-directory t))))

(ert-deftest init-package-test-signature-verified-in-windows-path ()
  ;; 서명 확인까지 실제로 되는지 확인함. 임시 keyring에 키를 만들고 서명한 뒤
  ;; package.el과 같은 epg 경로로 검증함.
  (skip-unless (executable-find epg-gpg-program))
  (let* ((keyring-directory (make-temp-file "init-package-test-gnupg-" t))
         (data-file (expand-file-name "data.txt" keyring-directory))
         (signature-file (concat data-file ".sig"))
         (context (epg-make-context 'OpenPGP)))
    (unwind-protect
        (progn
          (setf (epg-context-home-directory context) keyring-directory)
          (with-temp-file data-file (insert "init-package test\n"))
          (should (zerop (init-package-test--gpg
                          keyring-directory
                          "--batch" "--passphrase" "" "--quick-gen-key"
                          "init-package-test <test@example.invalid>"
                          "ed25519" "sign" "never")))
          (should (zerop (init-package-test--gpg
                          keyring-directory "--batch" "--yes" "--detach-sign"
                          "--output" (init-package-gpg-path signature-file)
                          (init-package-gpg-path data-file))))
          (epg-verify-file context signature-file data-file)
          (should (eq (epg-signature-status
                       (car (epg-context-result-for context 'verify)))
                      'good)))
      (delete-directory keyring-directory t))))

(defun init-package-test--gpg (keyring-directory &rest arguments)
  "KEYRING-DIRECTORY를 홈으로 gpg를 ARGUMENTS로 실행하고 종료 코드를 반환한다."
  (apply #'call-process epg-gpg-program nil nil nil
         "--homedir" (init-package-gpg-path keyring-directory) arguments))

(provide 'init-package-test)
