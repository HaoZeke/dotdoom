;;; rg-health.el --- Local Doom health checks -*- lexical-binding: t; -*-

(require 'subr-x)
(require 'rg-bibtex nil t)
(require 'rg-snapper nil t)
(require 'rg-vale nil t)

(declare-function parsebib-parse-bib-buffer "parsebib")

(defun rg/health-item (name ok detail)
  "Return a health item named NAME with OK state and DETAIL."
  (list :name name
        :status (if ok 'ok 'warn)
        :detail detail))

(defun rg/health-executable (name executable)
  "Return a health item for EXECUTABLE named NAME."
  (if-let ((program (executable-find executable)))
      (rg/health-item name t (format "found %s" program))
    (rg/health-item name nil (format "missing %s" executable))))

(defun rg/health-readable-file (name file)
  "Return a health item for readable FILE named NAME."
  (if (and (stringp file) (file-readable-p file))
      (rg/health-item name t (format "readable %s" file))
    (rg/health-item name nil (format "not readable %s" file))))

(defun rg/health-bibtex-parse-cache (file)
  "Return nil when parsebib accepts FILE, or a diagnostic string."
  (if (not (require 'parsebib nil t))
      "parsebib is not available"
    (with-temp-buffer
      (insert-file-contents file)
      (condition-case err
          (progn
            (parsebib-parse-bib-buffer :replace-TeX t)
            nil)
        (parsebib-error (error-message-string err))))))

(defun rg/health-bibtex-cache ()
  "Return a health item for the active BibTeX cache."
  (when (fboundp 'rg/bibtex-configure-paths)
    (rg/bibtex-configure-paths))
  (cond
   ((and (boundp 'zot_bib_clean_cache) (file-readable-p zot_bib_clean_cache))
    (if-let ((parse-error (rg/health-bibtex-parse-cache zot_bib_clean_cache)))
        (rg/health-item "BibTeX cache" nil (format "clean cache parse failed: %s" parse-error))
      (rg/health-item "BibTeX cache" t (format "clean cache readable %s" zot_bib_clean_cache))))
   ((and (boundp 'zot_bib_cache) (file-readable-p zot_bib_cache))
    (rg/health-item "BibTeX cache" nil (format "cache readable %s; clean cache missing" zot_bib_cache)))
   ((and (boundp 'zot_bib_source) (file-readable-p zot_bib_source))
    (rg/health-item "BibTeX cache" nil (format "using source %s" zot_bib_source)))
   (t
    (rg/health-item "BibTeX cache" nil "no readable bibliography"))))

(defun rg/health-literate-after-save ()
  "Return a health item for Doom's literate after-save hook."
  (rg/health-item
   "Literate after-save"
   (not (memq '+literate-recompile-maybe-h after-save-hook))
   (if (memq '+literate-recompile-maybe-h after-save-hook)
       "automatic retangle hook present"
     "automatic retangle hook absent")))

(defun rg/health-org-lint ()
  "Return a health item for org-lint Flycheck status."
  (if (boundp 'flycheck-disabled-checkers)
      (rg/health-item
       "org-lint"
       (memq 'org-lint flycheck-disabled-checkers)
       (if (memq 'org-lint flycheck-disabled-checkers)
           "disabled in flycheck"
         "enabled in flycheck"))
    (rg/health-item "org-lint" t "flycheck not loaded")))

(defconst rg/health-local-module-features
  '(rg-bibtex
    rg-cite-notes
    rg-trawl
    rg-doom-runtime
    rg-org-capture
    rg-trace-feedback
    rg-compat
    rg-prose
    rg-publish
    rg-snapper
    rg-ui
    rg-vale
    rg-org-visual)
  "Local helper features that config.el load!s, excluding rg-health itself.")

(defun rg/health-local-modules ()
  "Return health items for local helper modules."
  (mapcar
   (lambda (feature)
     (rg/health-item
      (format "module %s" feature)
      (featurep feature)
      (if (featurep feature) "loaded" "not loaded")))
   rg/health-local-module-features))

(defun rg/health-colemak ()
  "Return a health item for Colemak movement being live."
  (cond
   ((not (featurep 'evil-colemak-basics))
    (rg/health-item "Colemak" nil "evil-colemak-basics not loaded"))
   ((not (bound-and-true-p global-evil-colemak-basics-mode))
    (rg/health-item "Colemak" nil "package loaded; global mode off"))
   ((eq (key-binding "E") 'evil-lookup)
    (rg/health-item "Colemak" nil "E is evil-lookup, not page-up"))
   (t
    (rg/health-item "Colemak" t "global-evil-colemak-basics-mode on"))))

(defun rg/health-snapper ()
  "Return a health item for Snapper (`snapper' or `snapper-fmt')."
  (if-let ((program (if (fboundp 'rg/snapper-find-executable)
                        (rg/snapper-find-executable)
                      (executable-find "snapper"))))
      (rg/health-item "Snapper" t (format "found %s" program))
    (rg/health-item "Snapper" nil "missing snapper / snapper-fmt")))

(defun rg/doom-health-items ()
  "Return local Doom health-check items."
  (append
   (list
    (rg/health-executable "Vale" (or (and (boundp 'rg/vale-executable)
                                          rg/vale-executable)
                                     "vale"))
    (rg/health-snapper)
    (rg/health-executable "Trawl" (or (and (boundp 'rg/trawl-command)
                                           rg/trawl-command)
                                      "trawl"))
    (rg/health-bibtex-cache)
    (rg/health-literate-after-save)
    (rg/health-org-lint)
    (rg/health-colemak))
   (rg/health-local-modules)))

(defun rg/health-render (items)
  "Render health ITEMS as a plain-text report."
  (concat
   "Status  Check                  Detail\n"
   "------  ---------------------  ------\n"
   (mapconcat
    (lambda (item)
      (format "%-6s  %-21s  %s"
              (upcase (symbol-name (plist-get item :status)))
              (plist-get item :name)
              (plist-get item :detail)))
    items
    "\n")
   "\n"))

(defun rg/doom-health-check ()
  "Display local Doom health checks."
  (interactive)
  (let ((buffer (get-buffer-create "*doom-health*")))
    (with-current-buffer buffer
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert (rg/health-render (rg/doom-health-items)))
        (goto-char (point-min))
        (special-mode)))
    (pop-to-buffer buffer)))

(provide 'rg-health)
;;; rg-health.el ends here
