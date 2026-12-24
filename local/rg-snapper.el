;;; rg-snapper.el --- Snapper prose formatting commands -*- lexical-binding: t; -*-

(require 'cl-lib)
(require 'compile)
(require 'subr-x)

(eval-when-compile
  (require 'transient))

(defvar apheleia-formatters)
(defvar apheleia-mode-alist)

(defgroup rg-snapper nil
  "Local commands for the Snapper semantic line-break formatter."
  :group 'tools)

(defcustom rg/snapper-executable "snapper"
  "Primary executable used for Snapper commands."
  :type 'string)

(defcustom rg/snapper-fallback-executables '("snapper-fmt")
  "Fallback executables checked when `rg/snapper-executable' is unavailable.
Snapper installs both `snapper' and `snapper-fmt' so systems where openSUSE
Btrfs snapper owns `/usr/bin/snapper' can invoke `snapper-fmt' instead."
  :type '(repeat string))

(defcustom rg/snapper-max-width nil
  "Optional maximum line width passed via `--max-width'.
When nil or 0, sentences stay on one line with no column cap."
  :type '(choice (const :tag "Unlimited" nil) integer))

(defcustom rg/snapper-clause-breaks nil
  "When non-nil, pass `--clause-breaks' to prefer breaks after clauses."
  :type 'boolean)

(defcustom rg/snapper-lowercase-starts nil
  "When non-nil, pass `--lowercase-starts' to split before lowercase words."
  :type 'boolean)

(defcustom rg/snapper-format-code nil
  "When non-nil, pass `--format-code' to format configured code blocks."
  :type 'boolean)

(defcustom rg/snapper-strict-long nil
  "When non-nil, pass `--strict-long' during `--check' runs."
  :type 'boolean)

(defcustom rg/snapper-extension-format-alist
  '(("org" . "org")
    ("tex" . "latex")
    ("ltx" . "latex")
    ("latex" . "latex")
    ("md" . "markdown")
    ("markdown" . "markdown")
    ("rst" . "rst")
    ("typ" . "typst")
    ("adoc" . "asciidoc")
    ("asciidoc" . "asciidoc")
    ("txt" . "plaintext")
    ("text" . "plaintext"))
  "Mapping from file extensions to Snapper format names."
  :type '(alist :key-type string :value-type string))

(defcustom rg/snapper-mode-format-alist
  '((org-mode . "org")
    (latex-mode . "latex")
    (LaTeX-mode . "latex")
    (markdown-mode . "markdown")
    (gfm-mode . "markdown")
    (rst-mode . "rst")
    (typst-mode . "typst")
    (typst-ts-mode . "typst")
    (adoc-mode . "asciidoc")
    (asciidoc-mode . "asciidoc")
    (text-mode . "plaintext"))
  "Mapping from major modes to Snapper format names."
  :type '(alist :key-type symbol :value-type string))

(defun rg/snapper-find-executable ()
  "Return the first available Snapper executable path, or nil."
  (cl-some #'executable-find
           (cons rg/snapper-executable rg/snapper-fallback-executables)))

(defun rg/snapper--program ()
  "Return the Snapper executable path or signal a user error."
  (or (rg/snapper-find-executable)
      (user-error "Cannot find `%s' (or %s) in PATH"
                  rg/snapper-executable
                  (mapconcat #'identity rg/snapper-fallback-executables ", "))))

(defun rg/snapper-format-for-file (file)
  "Return the Snapper format for FILE."
  (cdr (assoc-string
        (or (file-name-extension file) "")
        rg/snapper-extension-format-alist
        t)))

(defun rg/snapper-format-for-buffer ()
  "Return the Snapper format for the current buffer."
  (or (and buffer-file-name
           (rg/snapper-format-for-file buffer-file-name))
      (cdr (assq major-mode rg/snapper-mode-format-alist))))

(defun rg/snapper--format-args (format)
  "Return Snapper FORMAT arguments."
  (unless format
    (user-error "Cannot infer Snapper format for this buffer"))
  (list "--native" "--format" format))

(defun rg/snapper--option-args (&rest options)
  "Return optional Snapper CLI flags derived from OPTIONS and defcustoms.

OPTIONS accepts :max-width, :clause-breaks, :lowercase-starts, :format-code,
and :strict-long."
  (let ((max-width (if (plist-member options :max-width)
                       (plist-get options :max-width)
                     rg/snapper-max-width))
        (clause-breaks (if (plist-member options :clause-breaks)
                           (plist-get options :clause-breaks)
                         rg/snapper-clause-breaks))
        (lowercase-starts (if (plist-member options :lowercase-starts)
                              (plist-get options :lowercase-starts)
                            rg/snapper-lowercase-starts))
        (format-code (if (plist-member options :format-code)
                         (plist-get options :format-code)
                       rg/snapper-format-code))
        (strict-long (if (plist-member options :strict-long)
                         (plist-get options :strict-long)
                       rg/snapper-strict-long)))
    (append
     (when (and (integerp max-width) (> max-width 0))
       (list "--max-width" (number-to-string max-width)))
     (when clause-breaks
       (list "--clause-breaks"))
     (when lowercase-starts
       (list "--lowercase-starts"))
     (when format-code
       (list "--format-code"))
     (when strict-long
       (list "--strict-long")))))

(defun rg/snapper-region-args (&optional file &rest options)
  "Return Snapper arguments for formatting region text from FILE with OPTIONS."
  (let ((format (or (and file (rg/snapper-format-for-file file))
                    (rg/snapper-format-for-buffer))))
    (append (when file
              (list "--stdin-filepath" file))
            (rg/snapper--format-args format)
            (apply #'rg/snapper--option-args options))))

(defun rg/snapper-file-args (file &rest options)
  "Return Snapper arguments for FILE using OPTIONS.

OPTIONS accepts :check, :diff, :in-place, :changed, :changed-from, and
formatting flags accepted by `rg/snapper--option-args'."
  (append (rg/snapper--format-args (rg/snapper-format-for-file file))
          (apply #'rg/snapper--option-args options)
          (when (plist-get options :check)
            (list "--check"))
          (when (plist-get options :diff)
            (list "--diff"))
          (when (plist-get options :in-place)
            (list "--in-place"))
          (when (plist-get options :changed)
            (list "--changed"))
          (when-let* ((ref (plist-get options :changed-from)))
            (list "--changed-from" ref))
          (list file)))

(defun rg/snapper-changed-args (&optional ref files)
  "Return Snapper arguments checking changed paragraphs since REF for FILES."
  (append (list "--native" "--check" "--diff" "--changed")
          (when (and ref (not (string-empty-p ref)))
            (list "--changed-from" ref))
          (rg/snapper--option-args)
          files))

(defun rg/snapper-git-diff-args (ref files)
  "Return Snapper git-diff arguments for REF and FILES."
  (append (list "git-diff" "--no-color" ref) files))

(defun rg/snapper-sdiff-args (old-file new-file &optional format)
  "Return Snapper sdiff arguments comparing OLD-FILE and NEW-FILE."
  (append (list "sdiff" "--no-color")
          (when format
            (list "--format" format))
          (list old-file new-file)))

(defun rg/snapper--shell-command (args)
  "Return a shell command for Snapper ARGS."
  (mapconcat #'shell-quote-argument
             (cons (rg/snapper--program) args)
             " "))

(defun rg/snapper--saved-file ()
  "Return the current file path after saving it."
  (unless buffer-file-name
    (user-error "This buffer is not visiting a file"))
  (when (buffer-modified-p)
    (save-buffer))
  buffer-file-name)

(defun rg/snapper-format-region (beg end)
  "Format BEG through END, replacing text only on a successful result."
  (interactive "r")
  (let* ((file (or buffer-file-name (buffer-name)))
         (args (rg/snapper-region-args file))
         (output (generate-new-buffer " *snapper-output*"))
         (errors (make-temp-file "snapper-stderr-")))
    (unwind-protect
        (let ((exit (apply #'call-process-region
                           beg end (rg/snapper--program) nil (list output errors) nil args)))
          (unless (and (integerp exit) (zerop exit))
            (let ((diagnostic (with-temp-buffer
                                (insert-file-contents errors)
                                (string-trim (buffer-string)))))
              (user-error "Snapper failed with exit status %S%s" exit
                          (if (string-empty-p diagnostic) "" (concat ": " diagnostic)))))
          (let ((formatted (with-current-buffer output (buffer-string))))
            (replace-region-contents beg end (lambda () formatted))))
      (when (buffer-live-p output) (kill-buffer output))
      (when (file-exists-p errors) (delete-file errors)))))

(defun rg/snapper-format-paragraph ()
  "Format the prose paragraph around point with Snapper."
  (interactive)
  (save-excursion
    (let (beg end)
      (if (looking-at-p "^[[:space:]]*$")
          (user-error "Point is not on a paragraph")
        (backward-paragraph)
        (skip-chars-forward " \t\n")
        (setq beg (point))
        (forward-paragraph)
        (setq end (point)))
      (when (< beg end)
        (rg/snapper-format-region beg end)))))

(defun rg/snapper-format-buffer ()
  "Format the current buffer with Snapper."
  (interactive)
  (rg/snapper-format-region (point-min) (point-max)))

(defun rg/snapper-check-buffer ()
  "Run Snapper check and diff for the current file."
  (interactive)
  (let ((default-directory (or (and buffer-file-name
                                    (file-name-directory buffer-file-name))
                               default-directory)))
    (compilation-start
     (rg/snapper--shell-command
      (rg/snapper-file-args (rg/snapper--saved-file) :check t :diff t))
     nil
     (lambda (_) "*snapper-check*"))))

(defun rg/snapper-check-changed (&optional ref)
  "Run Snapper `--check --changed --diff' against REF (default HEAD)."
  (interactive (list (read-string "Changed since git ref: " "HEAD")))
  (compilation-start
   (rg/snapper--shell-command
    (rg/snapper-changed-args (or ref "HEAD") nil))
   nil
   (lambda (_) "*snapper-check*")))

(defun rg/snapper-git-diff (ref)
  "Run Snapper sentence-level git diff against REF."
  (interactive (list (read-string "Git ref: " "HEAD")))
  (compilation-start
   (rg/snapper--shell-command (rg/snapper-git-diff-args ref nil))
   nil
   (lambda (_) "*snapper-git-diff*")))

(defun rg/snapper-sdiff (old-file new-file)
  "Run Snapper sentence-level diff between OLD-FILE and NEW-FILE."
  (interactive
   (list (read-file-name "Old file: " nil nil t)
         (read-file-name "New file: " nil (buffer-file-name) t)))
  (compilation-start
   (rg/snapper--shell-command
    (rg/snapper-sdiff-args (expand-file-name old-file)
                           (expand-file-name new-file)))
   nil
   (lambda (_) "*snapper-sdiff*")))

(defun rg/snapper-watch (patterns)
  "Watch PATTERNS with Snapper."
  (interactive
   (list (split-string-and-unquote
          (read-string "Snapper watch patterns: "
                       (or (and buffer-file-name
                                (shell-quote-argument buffer-file-name))
                           "*.org *.md *.tex *.rst *.typ *.adoc")))))
  (let ((cmd (rg/snapper--shell-command (cons "watch" patterns))))
    (if (fboundp 'rg/vterm-named)
        (rg/vterm-named "snapper-watch" cmd)
      (compilation-start cmd nil (lambda (_) "*snapper-watch*")))))

(defun rg/snapper-register-apheleia ()
  "Register Snapper formatters and prose modes with Apheleia when loaded."
  (when (and (boundp 'apheleia-formatters)
             (boundp 'apheleia-mode-alist))
    (let ((program (or (rg/snapper-find-executable) rg/snapper-executable)))
      (dolist (spec '((snapper-org . ("--native" "--format" "org"))
                      (snapper-markdown . ("--native" "--format" "markdown"))
                      (snapper-latex . ("--native" "--format" "latex"))
                      (snapper-rst . ("--native" "--format" "rst"))
                      (snapper-typst . ("--native" "--format" "typst"))
                      (snapper-asciidoc . ("--native" "--format" "asciidoc"))))
        (setf (alist-get (car spec) apheleia-formatters)
              (cons program (cdr spec))))
      (dolist (pair '((org-mode . snapper-org)
                      (markdown-mode . snapper-markdown)
                      (gfm-mode . snapper-markdown)
                      (latex-mode . snapper-latex)
                      (LaTeX-mode . snapper-latex)
                      (rst-mode . snapper-rst)
                      (typst-mode . snapper-typst)
                      (typst-ts-mode . snapper-typst)
                      (adoc-mode . snapper-asciidoc)))
        (setf (alist-get (car pair) apheleia-mode-alist) (cdr pair))))))

(with-eval-after-load 'transient
  (transient-define-prefix rg/snapper-menu ()
    "Snapper commands."
    [["Format"
      ("f" "buffer" rg/snapper-format-buffer)
      ("p" "paragraph" rg/snapper-format-paragraph)
      ("r" "region" rg/snapper-format-region)]
     ["Check"
      ("c" "check buffer" rg/snapper-check-buffer)
      ("C" "check changed" rg/snapper-check-changed)]
     ["Diff & Watch"
      ("d" "git diff" rg/snapper-git-diff)
      ("s" "sentence diff" rg/snapper-sdiff)
      ("w" "watch" rg/snapper-watch)]]))

(provide 'rg-snapper)
;;; rg-snapper.el ends here
