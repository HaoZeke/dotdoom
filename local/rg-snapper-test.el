;;; rg-snapper-test.el --- Tests for Snapper integration -*- lexical-binding: t; -*-

(require 'ert)
(require 'rg-snapper)

(ert-deftest rg-snapper-format-for-file ()
  (should (equal (rg/snapper-format-for-file "/tmp/example.org") "org"))
  (should (equal (rg/snapper-format-for-file "/tmp/example.tex") "latex"))
  (should (equal (rg/snapper-format-for-file "/tmp/example.md") "markdown"))
  (should (equal (rg/snapper-format-for-file "/tmp/example.rst") "rst"))
  (should (equal (rg/snapper-format-for-file "/tmp/example.typ") "typst"))
  (should (equal (rg/snapper-format-for-file "/tmp/example.adoc") "asciidoc"))
  (should (equal (rg/snapper-format-for-file "/tmp/example.asciidoc") "asciidoc"))
  (should (equal (rg/snapper-format-for-file "/tmp/example.txt") "plaintext")))

(ert-deftest rg-snapper-format-for-mode ()
  (with-temp-buffer
    (org-mode)
    (should (equal (rg/snapper-format-for-buffer) "org")))
  (with-temp-buffer
    (let ((major-mode 'typst-ts-mode))
      (should (equal (rg/snapper-format-for-buffer) "typst"))))
  (with-temp-buffer
    (let ((major-mode 'adoc-mode))
      (should (equal (rg/snapper-format-for-buffer) "asciidoc")))))

(ert-deftest rg-snapper-falls-back-to-snapper-fmt ()
  (cl-letf (((symbol-function 'executable-find)
             (lambda (name)
               (and (equal name "snapper-fmt") "/usr/local/bin/snapper-fmt"))))
    (should (equal (rg/snapper-find-executable) "/usr/local/bin/snapper-fmt"))
    (should (equal (rg/snapper--program) "/usr/local/bin/snapper-fmt"))))

(ert-deftest rg-snapper-region-args ()
  (should
   (equal (rg/snapper-region-args "/tmp/example.org")
          '("--stdin-filepath" "/tmp/example.org" "--native" "--format" "org")))
  (should
   (equal (rg/snapper-region-args "/tmp/example.org"
                                  :max-width 80
                                  :clause-breaks t
                                  :lowercase-starts t
                                  :format-code t)
          '("--stdin-filepath" "/tmp/example.org"
            "--native" "--format" "org"
            "--max-width" "80"
            "--clause-breaks"
            "--lowercase-starts"
            "--format-code"))))

(ert-deftest rg-snapper-file-args ()
  (should
   (equal (rg/snapper-file-args "/tmp/example.org" :check t :diff t)
          '("--native" "--format" "org" "--check" "--diff" "/tmp/example.org")))
  (should
   (equal (rg/snapper-file-args "/tmp/example.org"
                                :check t :diff t :changed t
                                :changed-from "origin/main"
                                :strict-long t)
          '("--native" "--format" "org"
            "--strict-long" "--check" "--diff"
            "--changed" "--changed-from" "origin/main"
            "/tmp/example.org"))))

(ert-deftest rg-snapper-changed-args ()
  (should
   (equal (rg/snapper-changed-args "origin/main" '("README.org"))
          '("--native" "--check" "--diff" "--changed"
            "--changed-from" "origin/main" "README.org"))))

(ert-deftest rg-snapper-git-diff-args ()
  (should
   (equal (rg/snapper-git-diff-args "HEAD~1" '("/tmp/example.org"))
          '("git-diff" "--no-color" "HEAD~1" "/tmp/example.org"))))

(ert-deftest rg-snapper-sdiff-args ()
  (should
   (equal (rg/snapper-sdiff-args "/tmp/old.org" "/tmp/new.org")
          '("sdiff" "--no-color" "/tmp/old.org" "/tmp/new.org")))
  (should
   (equal (rg/snapper-sdiff-args "/tmp/old.typ" "/tmp/new.typ" "typst")
          '("sdiff" "--no-color" "--format" "typst" "/tmp/old.typ" "/tmp/new.typ"))))

(ert-deftest rg-snapper-failed-process-keeps-the-region ()
  (with-temp-buffer
    (setq buffer-file-name "/tmp/snapper-failure.org")
    (insert "Prefix.\nDo not lose this region.\nSuffix.\n")
    (let ((before (buffer-string)))
      (cl-letf (((symbol-function 'rg/snapper--program) (lambda () "/usr/bin/false")))
        (should-error (rg/snapper-format-region 9 33) :type 'user-error))
      (should (equal (buffer-string) before)))))

(ert-deftest rg-snapper-failure-reports-stderr-without-inserting-it ()
  (with-temp-buffer
    (setq buffer-file-name "/tmp/snapper-failure.org")
    (insert "Keep the original text.\n")
    (let ((before (buffer-string)))
      (cl-letf (((symbol-function 'rg/snapper--program) (lambda () "/bin/sh"))
                ((symbol-function 'rg/snapper-region-args)
                 (lambda (&optional _ &rest _) '("-c" "printf 'formatter refused' >&2; exit 1"))))
        (let ((error-data (should-error (rg/snapper-format-buffer) :type 'user-error)))
          (should (string-match-p "formatter refused" (error-message-string error-data)))))
      (should (equal (buffer-string) before)))))

(ert-deftest rg-snapper-native-keeps-protected-text-and-comments ()
  (with-temp-buffer
    (setq buffer-file-name "/tmp/snapper-protected.org")
    (insert "First sentence. Second sentence.\n\n# snapper:off\nKeep  two spaces. Same line.\n# snapper:on\n\nLast sentence. Final sentence.\n")
    (rg/snapper-format-buffer)
    (should (string-match-p (regexp-quote "First sentence.\nSecond sentence.") (buffer-string)))
    (should (string-match-p (regexp-quote "# snapper:off\nKeep  two spaces. Same line.\n# snapper:on") (buffer-string)))
    (should (string-match-p (regexp-quote "Last sentence.\nFinal sentence.") (buffer-string)))
    (let ((once (buffer-string)))
      (rg/snapper-format-buffer)
      (should (equal (buffer-string) once)))))

(ert-deftest rg-snapper-success-changes-only-selected-text ()
  (with-temp-buffer
    (setq buffer-file-name "/tmp/snapper-region.org")
    (insert "Prefix.\nFirst sentence. Second sentence.\nSuffix.\n")
    (let ((start (progn (goto-char (point-min)) (forward-line 1) (point)))
          (end (progn (forward-line 1) (point))))
      (rg/snapper-format-region start end))
    (should (equal (buffer-string) "Prefix.\nFirst sentence.\nSecond sentence.\nSuffix.\n"))))

(ert-deftest rg-snapper-format-paragraph-touches-only-current-paragraph ()
  (with-temp-buffer
    (setq buffer-file-name "/tmp/snapper-paragraph.org")
    (insert "First para one. First para two.\n\nSecond para one. Second para two.\n")
    (goto-char (point-min))
    (search-forward "Second para")
    (rg/snapper-format-paragraph)
    (should (equal (buffer-string)
                   "First para one. First para two.\n\nSecond para one.\nSecond para two.\n"))))

(ert-deftest rg-snapper-register-apheleia-wires-prose-modes ()
  (dlet ((apheleia-formatters nil)
         (apheleia-mode-alist nil))
    (cl-letf (((symbol-function 'rg/snapper-find-executable)
               (lambda () "/usr/local/bin/snapper-fmt")))
      (rg/snapper-register-apheleia)
      (should (equal (alist-get 'snapper-org apheleia-formatters)
                     '("/usr/local/bin/snapper-fmt" "--native" "--format" "org")))
      (should (equal (alist-get 'snapper-typst apheleia-formatters)
                     '("/usr/local/bin/snapper-fmt" "--native" "--format" "typst")))
      (should (eq (alist-get 'org-mode apheleia-mode-alist) 'snapper-org))
      (should (eq (alist-get 'typst-ts-mode apheleia-mode-alist) 'snapper-typst)))))

(provide 'rg-snapper-test)
;;; rg-snapper-test.el ends here
