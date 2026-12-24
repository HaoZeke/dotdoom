;;; rg-publish.el --- Deterministic HTML5 static site builder for dotdoom -*- lexical-binding: t; -*-

(require 'cl-lib)
(require 'font-lock)
(require 'json)
(require 'org)
(require 'org-src)
(require 'ox)
(require 'ox-html)
(require 'subr-x)

(defvar org-publish-project-alist)
(declare-function sh-set-shell "sh-script" (shell &optional no-query-flag insert-flag))

(defconst rg/publish-site-origin "https://dotdoom.rgoswami.me"
  "Canonical origin URL for the published dotdoom documentation site.")

(defconst rg/publish-repo-url "https://github.com/HaoZeke/dotdoom"
  "Canonical GitHub repository URL for dotdoom.")

(defconst rg/publish-antics-script "https://antics-api.turtletech.us/antics.js"
  "Antics analytics collector script URL.")

(defconst rg/publish-og-image (concat rg/publish-site-origin "/og-card.png")
  "Canonical raster Open Graph and Twitter card image URL.")

(defconst rg/publish-pages
  (list
   (list :source "README.org"
         :output "index.html"
         :slug "home"
         :nav-label "Overview"
         :eyebrow "Literate Doom Emacs"
         :title "dotDOOM - Literate Doom Emacs Configuration"
         :h1 "dotDOOM"
         :description "Literate Doom Emacs configuration by Rohit Goswami (HaoZeke) with tested Emacs Lisp modules, Snapper prose tools, and reproducible Org docs."
         :canonical (concat rg/publish-site-origin "/")
         :toc nil
         :home-cards t
         :schema-type "WebSite")
   (list :source "config.org"
         :output "config.html"
         :slug "config"
         :nav-label "Configuration"
         :eyebrow "config.org"
         :title "Configuration - dotDOOM Literate Doom Emacs"
         :h1 "Literate Configuration"
         :description "Literate config.org for dotDOOM covering daemon-safe fonts, Colemak navigation, scientific writing, BibTeX, Snapper, and Org publishing."
         :canonical (concat rg/publish-site-origin "/config.html")
         :toc t
         :home-cards nil
         :schema-type "TechArticle")
   (list :source "packages.org"
         :output "packages.html"
         :slug "packages"
         :nav-label "Packages"
         :eyebrow "packages.org"
         :title "Packages - dotDOOM Literate Doom Emacs"
         :h1 "Package Declarations"
         :description "Curated Doom Emacs package declarations for dotDOOM covering Org-Roam, scientific writing, citations, language tooling, and prose linting."
         :canonical (concat rg/publish-site-origin "/packages.html")
         :toc t
         :home-cards nil
         :schema-type "TechArticle"))
  "Page specifications published into the static site output directory.")

(defun rg/publish--repo-root ()
  "Return the dotdoom repository root directory."
  (let ((file (expand-file-name
               (or load-file-name buffer-file-name "local/rg-publish.el"))))
    (file-name-directory
     (directory-file-name
      (file-name-directory file)))))

(defun rg/publish--escape-html (text)
  "Return TEXT escaped for safe inclusion in HTML text and attributes."
  (let ((s (or text "")))
    (setq s (replace-regexp-in-string "&" "&amp;" s t t))
    (setq s (replace-regexp-in-string "<" "&lt;" s t t))
    (setq s (replace-regexp-in-string ">" "&gt;" s t t))
    (setq s (replace-regexp-in-string "\"" "&quot;" s t t))
    s))

(defun rg/publish--strip-tags (html)
  "Return decoded plain text stripped of HTML tags and collapsed whitespace."
  (let ((s (replace-regexp-in-string "<[^>]+>" "" (or html ""))))
    (setq s (replace-regexp-in-string "&amp;" "&" s t t))
    (setq s (replace-regexp-in-string "&lt;" "<" s t t))
    (setq s (replace-regexp-in-string "&gt;" ">" s t t))
    (setq s (replace-regexp-in-string "&quot;" "\"" s t t))
    (setq s (replace-regexp-in-string "&#39;" "'" s t t))
    (string-trim (replace-regexp-in-string "[ \t\r\n]+" " " s))))

(defun rg/publish--git-lastmod (root file)
  "Return ISO YYYY-MM-DD last-modified date for FILE under ROOT."
  (let ((default-directory root))
    (or (when (and (executable-find "git")
                   (file-exists-p (expand-file-name ".git" root)))
          (let ((out (string-trim
                      (with-output-to-string
                        (call-process "git" nil standard-output nil
                                      "log" "-1" "--format=%cs" "--" file)))))
            (when (string-match-p "\\`[0-9]\\{4\\}-[0-9]\\{2\\}-[0-9]\\{2\\}\\'" out)
              out)))
        "2026-12-24")))

(defun rg/publish--rewrite-links (html)
  "Rewrite repo-relative links in exported HTML so published pages avoid 404s."
  (let ((s html)
        (blob (concat rg/publish-repo-url "/blob/main/")))
    (setq s (replace-regexp-in-string "href=\"README\\.html\"" "href=\"index.html\"" s t t))
    (setq s (replace-regexp-in-string "href=\"CONTRIBUTING\\.md\"" (format "href=\"%sCONTRIBUTING.md\"" blob) s t t))
    (setq s (replace-regexp-in-string "href=\"SECURITY\\.md\"" (format "href=\"%sSECURITY.md\"" blob) s t t))
    (setq s (replace-regexp-in-string "href=\"local/async-ox\\.el\"" (format "href=\"%slocal/async-ox.el\"" blob) s t t))
    s))

(defconst rg/publish--face-class-alist
  '((font-lock-comment-delimiter-face . "org-comment-delimiter")
    (font-lock-comment-face . "org-comment")
    (font-lock-doc-face . "org-doc")
    (font-lock-doc-markup-face . "org-doc")
    (font-lock-string-face . "org-string")
    (font-lock-keyword-face . "org-keyword")
    (font-lock-builtin-face . "org-builtin")
    (font-lock-constant-face . "org-constant")
    (font-lock-function-name-face . "org-function-name")
    (font-lock-function-call-face . "org-function-name")
    (font-lock-variable-name-face . "org-variable-name")
    (font-lock-property-name-face . "org-variable-name")
    (font-lock-type-face . "org-type")
    (font-lock-preprocessor-face . "org-preprocessor")
    (font-lock-warning-face . "org-warning")
    (font-lock-negation-char-face . "org-negation-char")
    (font-lock-regexp-grouping-backslash . "org-regexp")
    (font-lock-regexp-grouping-construct . "org-regexp")
    (font-lock-escape-face . "org-constant")
    (font-lock-number-face . "org-constant")
    (sh-quoted-exec . "org-sh-quoted-exec")
    (sh-heredoc . "org-string")
    (sh-escaped-newline . "org-constant"))
  "Canonical mapping from Emacs font-lock faces to HTML CSS classes.")

(defconst rg/publish--doom-elisp-keywords
  (list
   (cons (concat "("
                 (regexp-opt
                  '("after!" "use-package!" "package!" "unpin!"
                    "disable-packages!" "load!" "map!" "add-hook!"
                    "remove-hook!" "setq-hook!" "letf!" "modulep!"
                    "cmd!" "cmd!!" "defadvice!" "doom!"
                    "set-file-template!" "set-eglot-client!" "set-formatter!"
                    "set-company-backend!" "set-popup-rule!"
                    "set-lookup-handlers!" "set-electric!"
                    "set-eval-handler!" "set-pretty-symbols!"
                    "nmap" "vmap" "imap" "general-define-key")
                  'symbols))
         '(1 'font-lock-keyword-face))
   '("(defadvice![ \t]+\\(\\(?:\\sw\\|\\s_\\)+\\)"
     (1 'font-lock-function-name-face))
   '("(\\(?:use-package!\\|package!\\|after!\\)[ \t]+\\(\\(?:\\sw\\|\\s_\\)+\\)"
     (1 'font-lock-type-face))
   (cons (regexp-opt '("t" "nil" "IS-MAC" "IS-LINUX" "IS-WINDOWS" "IS-BSD") 'symbols)
         ''font-lock-constant-face)
   '("#'\\(\\(?:\\sw\\|\\s_\\)+\\)"
     (1 'font-lock-function-name-face)))
  "Extra font-lock rules so Doom Emacs macros highlight like live Doom.")

(defconst rg/publish--sh-extra-keywords
  '(("\\(?:^\\|[ \t]\\)\\(--[a-zA-Z0-9][a-zA-Z0-9_-]*\\)"
     (1 'font-lock-builtin-face)))
  "Extra font-lock rules highlighting long CLI flags in shell code blocks.")

(defun rg/publish--face-to-class (face)
  "Resolve Emacs FACE specification to a canonical CSS class string, or nil."
  (cond
   ((null face) nil)
   ((symbolp face)
    (alist-get face rg/publish--face-class-alist))
   ((and (consp face) (keywordp (car face)))
    (rg/publish--face-to-class (plist-get face :inherit)))
   ((consp face)
    (cl-some #'rg/publish--face-to-class face))
   (t nil)))

(defun rg/publish--lang-mode (lang)
  "Return a callable Emacs major mode symbol for Org language LANG, or nil."
  (when (and lang (not (string-empty-p (string-trim lang))))
    (let* ((norm (downcase (string-trim lang)))
           (mode (pcase norm
                   ((or "emacs-lisp" "elisp") 'emacs-lisp-mode)
                   ((or "bash" "sh" "shell" "zsh") 'sh-mode)
                   ("org" 'org-mode)
                   ((or "latex" "tex") 'latex-mode)
                   ("bibtex" 'bibtex-mode)
                   ("python" 'python-mode)
                   ("toml" 'conf-toml-mode)
                   ("json" 'js-mode)
                   ("css" 'css-mode)
                   ("html" 'html-mode)
                   ("c" 'c-mode)
                   ((or "c++" "cpp") 'c++-mode)
                   (_ (org-src-get-lang-mode norm)))))
      (when (functionp mode)
        mode))))

(defun rg/publish--emit-styled-line (text cls out)
  "Push HTML for single-line TEXT with optional CSS class CLS onto OUT."
  (if (string-empty-p text)
      out
    (let ((escaped (org-html-encode-plain-text text)))
      (cons (if cls
                (format "<span class=\"%s\">%s</span>" cls escaped)
              escaped)
            out))))

(defun rg/publish--buffer-to-html ()
  "Convert the current font-locked buffer to deterministic HTML span markup."
  (let ((pos (point-min))
        (end (point-max))
        (out nil)
        (pending-cls nil)
        (pending-parts nil))
    (cl-labels
        ((flush ()
           (when pending-parts
             (setq out (rg/publish--emit-styled-line
                        (apply #'concat (nreverse pending-parts))
                        pending-cls
                        out))
             (setq pending-parts nil
                   pending-cls nil))))
      (while (< pos end)
        (let* ((next (next-single-property-change pos 'face nil end))
               (cls (rg/publish--face-to-class (get-text-property pos 'face)))
               (chunk (buffer-substring-no-properties pos next))
               (lines (split-string chunk "\n"))
               (first-line t))
          (dolist (segment lines)
            (unless first-line
              (flush)
              (push "\n" out))
            (setq first-line nil)
            (unless (string-empty-p segment)
              (when (and pending-parts (not (equal cls pending-cls)))
                (flush))
              (setq pending-cls cls)
              (push segment pending-parts)))
          (setq pos next)))
      (flush))
    (apply #'concat (nreverse out))))

(defun rg/publish--fontify-code (code lang)
  "Fontify source CODE in LANG using native Emacs font-lock and CSS classes."
  (when code
    (let ((mode (rg/publish--lang-mode lang)))
      (if (not mode)
          (org-html-encode-plain-text code)
        (condition-case nil
            (with-temp-buffer
              (let ((delay-mode-hooks t)
                    (inhibit-message t)
                    (font-lock-maximum-decoration t)
                    (font-lock-verbose nil))
                (insert code)
                (funcall mode)
                (when (eq mode 'sh-mode)
                  (let ((shell (downcase (string-trim lang))))
                    (sh-set-shell (if (member shell '("bash" "zsh")) shell "sh")
                                  t nil)))
                (font-lock-set-defaults)
                (when (eq mode 'emacs-lisp-mode)
                  (font-lock-add-keywords nil rg/publish--doom-elisp-keywords 'append))
                (when (eq mode 'sh-mode)
                  (font-lock-add-keywords nil rg/publish--sh-extra-keywords 'append))
                (font-lock-fontify-region (point-min) (point-max))
                (rg/publish--buffer-to-html)))
          (error (org-html-encode-plain-text code)))))))

(defun rg/publish--export-org-body (source-file)
  "Export SOURCE-FILE to deterministic HTML5 body markup."
  (let ((org-export-with-toc nil)
        (org-export-with-section-numbers nil)
        (org-export-with-sub-superscripts '{})
        (org-export-with-broken-links t)
        (org-export-time-stamp-file nil)
        (org-export-use-babel nil)
        (org-confirm-babel-evaluate nil)
        (org-export-headline-levels 5)
        (org-html-doctype "html5")
        (org-html-html5-fancy t)
        (org-html-toplevel-hlevel 2)
        (org-html-htmlize-output-type 'css)
        (org-html-validation-link nil)
        (org-html-head-include-default-style nil)
        (org-html-head-include-scripts nil)
        (next-ref 1))
    (cl-letf (((symbol-function 'org-export-new-reference)
               (lambda (references)
                 (while (rassq next-ref references)
                   (setq next-ref (1+ next-ref)))
                 (prog1 next-ref
                   (setq next-ref (1+ next-ref)))))
              ((symbol-function 'org-html-fontify-code)
               #'rg/publish--fontify-code))
      (with-temp-buffer
        (insert-file-contents source-file)
        (setq buffer-file-name source-file)
        (let ((org-inhibit-startup t))
          (org-mode))
        (let ((body (org-export-as 'html nil nil t
                                   '(:with-toc nil
                                     :section-numbers nil
                                     :html-toplevel-hlevel 2
                                     :headline-levels 5))))
          (rg/publish--rewrite-links (string-trim body)))))))

(defun rg/publish--extract-headings (body-html)
  "Return list of (LEVEL ID TITLE) tuples for h2-h4 headings in BODY-HTML."
  (let ((pos 0)
        (headings nil)
        (re "<h\\([234]\\)\\b[^>]*\\bid=\"\\([^\"]+\\)\"[^>]*>\\(\\(?:.\\|\n\\)*?\\)</h\\1>"))
    (while (string-match re body-html pos)
      (let ((level (string-to-number (match-string 1 body-html)))
            (id (match-string 2 body-html))
            (title (rg/publish--strip-tags (match-string 3 body-html))))
        (when (not (string-empty-p title))
          (push (list level id title) headings)))
      (setq pos (match-end 0)))
    (nreverse headings)))

(defun rg/publish--render-toc-items (headings)
  "Render HEADINGS into nested semantic `<ul class=\"toc-list\">' HTML."
  (if (null headings)
      ""
    (let ((out (list "<ul class=\"toc-list\">\n"))
          (stack (list (caar headings)))
          (first t))
      (dolist (item headings)
        (let ((lvl (nth 0 item))
              (id (nth 1 item))
              (title (rg/publish--escape-html (nth 2 item))))
          (cond
           (first
            (setq first nil))
           ((> lvl (car stack))
            (while (> lvl (car stack))
              (push (1+ (car stack)) stack)
              (push "\n<ul>\n" out)))
           ((< lvl (car stack))
            (push "</li>\n" out)
            (while (and (cdr stack) (< lvl (car stack)))
              (pop stack)
              (push "</ul>\n</li>\n" out)))
           (t
            (push "</li>\n" out)))
          (push (format "<li><a href=\"#%s\">%s</a>" id title) out)))
      (push "</li>\n" out)
      (while (cdr stack)
        (pop stack)
        (push "</ul>\n</li>\n" out))
      (push "</ul>" out)
      (apply #'concat (nreverse out)))))

(defun rg/publish--json-ld (page)
  "Build JSON-LD structured data string for PAGE."
  (let* ((schema-type (plist-get page :schema-type))
         (author '((@type . "Person")
                   (name . "Rohit Goswami")
                   (alternateName . "HaoZeke")
                   (url . "https://rgoswami.me")
                   (sameAs . ["https://github.com/HaoZeke"
                              "https://orcid.org/0000-0002-2393-8056"])))
         (graph
          (if (equal schema-type "WebSite")
              (vector
               `((@type . "WebSite")
                 (name . "dotDOOM")
                 (url . ,(plist-get page :canonical))
                 (description . ,(plist-get page :description))
                 (inLanguage . "en")
                 (author . ,author))
               `((@type . "SoftwareSourceCode")
                 (name . "dotdoom")
                 (description . ,(plist-get page :description))
                 (url . ,(plist-get page :canonical))
                 (codeRepository . ,rg/publish-repo-url)
                 (programmingLanguage . ["Emacs Lisp" "Org"])
                 (license . "https://opensource.org/licenses/MIT")
                 (author . ,author)))
            (vector
             `((@type . "TechArticle")
               (headline . ,(plist-get page :title))
               (description . ,(plist-get page :description))
               (url . ,(plist-get page :canonical))
               (inLanguage . "en")
               (author . ,author)
               (isPartOf . ((@type . "WebSite")
                            (name . "dotDOOM")
                            (url . ,(concat rg/publish-site-origin "/"))))))))
         (payload `((@context . "https://schema.org")
                    (@graph . ,graph)))
         (raw (json-encode payload)))
    (replace-regexp-in-string "</" "<\\/" raw t t)))

(defun rg/publish--render-nav (active-slug)
  "Render primary navigation links highlighting ACTIVE-SLUG."
  (concat
   (mapconcat
    (lambda (p)
      (let* ((slug (plist-get p :slug))
             (href (if (equal slug "home") "index.html" (plist-get p :output)))
             (label (rg/publish--escape-html (plist-get p :nav-label)))
             (current (if (equal slug active-slug) " aria-current=\"page\"" "")))
        (format "<a href=\"%s\"%s>%s</a>" href current label)))
    rg/publish-pages
    "\n        ")
   (format "\n        <a href=\"%s\">GitHub</a>" rg/publish-repo-url)))

(defun rg/publish--render-hero (page)
  "Render the single-H1 editorial hero block for PAGE."
  (let* ((source (plist-get page :source))
         (slug (plist-get page :slug))
         (eyebrow (rg/publish--escape-html (plist-get page :eyebrow)))
         (h1 (rg/publish--escape-html (plist-get page :h1)))
         (desc (rg/publish--escape-html (plist-get page :description)))
         (source-url (format "%s/blob/main/%s" rg/publish-repo-url source))
         (actions
          (if (equal slug "home")
              (concat
               "<a class=\"btn btn-primary\" href=\"config.html\">Read config.org</a>"
               "<a class=\"btn\" href=\"packages.html\">Browse packages.org</a>"
               (format "<a class=\"btn\" href=\"%s\">View repository</a>" rg/publish-repo-url))
            (concat
             (format "<a class=\"btn btn-primary\" href=\"%s\">View %s on GitHub</a>"
                     source-url (rg/publish--escape-html source))
             "<a class=\"btn\" href=\"index.html\">Back to overview</a>"))))
    (concat
     "<section class=\"page-hero\">\n"
     (format "  <p class=\"hero-eyebrow\">%s</p>\n" eyebrow)
     (format "  <h1>%s</h1>\n" h1)
     (format "  <p class=\"hero-lead\">%s</p>\n" desc)
     (format "  <div class=\"hero-actions\">%s</div>\n" actions)
     "</section>")))

(defun rg/publish--render-home-cards ()
  "Render quick navigation cards shown on the homepage."
  (concat
   "<section class=\"quick-grid\" aria-label=\"Quick links\">\n"
   "  <a class=\"quick-card\" href=\"config.html\">\n"
   "    <span class=\"quick-card-label\">config.org</span>\n"
   "    <span class=\"quick-card-title\">Literate Configuration</span>\n"
   "    <span class=\"quick-card-desc\">Daemon-safe fonts, Colemak ergonomics, Snapper formatting, BibTeX, and Org publishing.</span>\n"
   "  </a>\n"
   "  <a class=\"quick-card\" href=\"packages.html\">\n"
   "    <span class=\"quick-card-label\">packages.org</span>\n"
   "    <span class=\"quick-card-title\">Package Declarations</span>\n"
   "    <span class=\"quick-card-desc\">Pinned MELPA and Git packages for Org-Roam, scientific writing, and polyglot modes.</span>\n"
   "  </a>\n"
   (format "  <a class=\"quick-card\" href=\"%s/tree/main/local\">\n" rg/publish-repo-url)
   "    <span class=\"quick-card-label\">local/rg-*.el</span>\n"
   "    <span class=\"quick-card-title\">Tested Emacs Lisp Modules</span>\n"
   "    <span class=\"quick-card-desc\">Modular ERT-verified helpers for Snapper, UI fonts, citations, health checks, and publishing.</span>\n"
   "  </a>\n"
   "</section>"))

(defun rg/publish--render-page (page body-html)
  "Render complete HTML5 document string for PAGE wrapping BODY-HTML."
  (let* ((title (rg/publish--escape-html (plist-get page :title)))
         (desc (rg/publish--escape-html (plist-get page :description)))
         (canonical (rg/publish--escape-html (plist-get page :canonical)))
         (og-image (rg/publish--escape-html rg/publish-og-image))
         (slug (plist-get page :slug))
         (use-toc (plist-get page :toc))
         (headings (when use-toc (rg/publish--extract-headings body-html)))
         (toc-html (when headings (rg/publish--render-toc-items headings)))
         (has-toc (and use-toc toc-html (not (string-empty-p toc-html))))
         (json-ld (rg/publish--json-ld page)))
    (concat
     "<!DOCTYPE html>\n"
     "<html lang=\"en\">\n"
     "<head>\n"
     "  <meta charset=\"utf-8\">\n"
     "  <meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n"
     "  <meta name=\"referrer\" content=\"strict-origin-when-cross-origin\">\n"
     (format "  <title>%s</title>\n" title)
     (format "  <meta name=\"description\" content=\"%s\">\n" desc)
     (format "  <link rel=\"canonical\" href=\"%s\">\n" canonical)
     "  <meta name=\"robots\" content=\"index,follow\">\n"
     "  <meta name=\"author\" content=\"Rohit Goswami\">\n"
     "  <meta name=\"theme-color\" content=\"#004D40\" media=\"(prefers-color-scheme: light)\">\n"
     "  <meta name=\"theme-color\" content=\"#0a2e25\" media=\"(prefers-color-scheme: dark)\">\n"
     "  <meta property=\"og:type\" content=\"website\">\n"
     "  <meta property=\"og:site_name\" content=\"dotDOOM\">\n"
     (format "  <meta property=\"og:url\" content=\"%s\">\n" canonical)
     (format "  <meta property=\"og:title\" content=\"%s\">\n" title)
     (format "  <meta property=\"og:description\" content=\"%s\">\n" desc)
     (format "  <meta property=\"og:image\" content=\"%s\">\n" og-image)
     "  <meta property=\"og:image:width\" content=\"1200\">\n"
     "  <meta property=\"og:image:height\" content=\"630\">\n"
     "  <meta property=\"og:image:type\" content=\"image/png\">\n"
     "  <meta property=\"og:image:alt\" content=\"dotDOOM literate Doom Emacs configuration\">\n"
     "  <meta name=\"twitter:card\" content=\"summary_large_image\">\n"
     (format "  <meta name=\"twitter:title\" content=\"%s\">\n" title)
     (format "  <meta name=\"twitter:description\" content=\"%s\">\n" desc)
     (format "  <meta name=\"twitter:image\" content=\"%s\">\n" og-image)
     "  <meta name=\"twitter:image:alt\" content=\"dotDOOM literate Doom Emacs configuration\">\n"
     "  <link rel=\"icon\" href=\"favicon.svg\" type=\"image/svg+xml\">\n"
     "  <link rel=\"icon\" href=\"favicon.png\" type=\"image/png\" sizes=\"48x48\">\n"
     "  <link rel=\"apple-touch-icon\" href=\"apple-touch-icon.png\" sizes=\"180x180\">\n"
     "  <script>(function(){try{var t=localStorage.getItem('dotdoom-theme');if(t==='dark'||t==='light'){document.documentElement.dataset.theme=t;return;}}catch(_){}if(window.matchMedia&&window.matchMedia('(prefers-color-scheme: dark)').matches){document.documentElement.dataset.theme='dark';}})();</script>\n"
     "  <link rel=\"stylesheet\" href=\"style.css\">\n"
     (format "  <script type=\"application/ld+json\">%s</script>\n" json-ld)
     (format "  <script defer src=\"%s\" data-errors=\"true\"></script>\n" rg/publish-antics-script)
     "  <script defer src=\"sembr.js\" data-sembr-engine=\"wasm\"></script>\n"
     "  <script defer src=\"site.js\"></script>\n"
     "</head>\n"
     "<body>\n"
     "  <a class=\"tt-skip-link\" href=\"#main-content\">Skip to content</a>\n"
     "  <header class=\"site-header\">\n"
     "    <div class=\"shell header-inner\">\n"
     "      <a class=\"brand\" href=\"index.html\">\n"
     "        <svg class=\"brand-mark\" viewBox=\"0 0 64 64\" width=\"28\" height=\"28\" aria-hidden=\"true\">\n"
     "          <rect x=\"2\" y=\"2\" width=\"60\" height=\"60\" rx=\"14\" fill=\"#0a2e25\" stroke=\"#80CBC4\" stroke-width=\"3\"/>\n"
     "          <circle cx=\"17\" cy=\"44\" r=\"4.5\" fill=\"#F1DB4B\"/>\n"
     "          <path d=\"M27 17h11c9 0 15 6.3 15 15s-6 15-15 15H27V17Zm7 6.5v17h4c5 0 8-3.4 8-8.5s-3-8.5-8-8.5h-4Z\" fill=\"#F8F8F6\"/>\n"
     "        </svg>\n"
     "        <span>dotDOOM</span>\n"
     "      </a>\n"
     "      <nav class=\"primary-nav\" aria-label=\"Primary\">\n"
     (format "        %s\n" (rg/publish--render-nav slug))
     "      </nav>\n"
     "      <div class=\"header-controls\">\n"
     "        <button type=\"button\" class=\"theme-toggle\" data-theme-toggle aria-pressed=\"false\" aria-label=\"Switch color theme\">\n"
     "          <span data-theme-label>Dark theme</span>\n"
     "        </button>\n"
     "      </div>\n"
     "    </div>\n"
     "  </header>\n"
     "  <main id=\"main-content\" class=\"shell\">\n"
     (rg/publish--render-hero page) "\n"
     (if (plist-get page :home-cards)
         (concat (rg/publish--render-home-cards) "\n")
       "")
     (if has-toc
         (concat
          "    <details class=\"toc-drawer\">\n"
          "      <summary>On this page</summary>\n"
          "      <nav aria-label=\"Table of contents\">\n"
          toc-html "\n"
          "      </nav>\n"
          "    </details>\n")
       "")
     (format "    <div class=\"doc-grid%s\">\n" (if has-toc " has-toc" ""))
     (if has-toc
         (concat
          "      <aside class=\"doc-toc\" aria-label=\"Table of contents\">\n"
          "        <p class=\"toc-heading\">On this page</p>\n"
          "        <label class=\"sr-only\" for=\"toc-filter\">Filter sections</label>\n"
          "        <input id=\"toc-filter\" class=\"toc-search\" type=\"search\" placeholder=\"Filter sections...\" autocomplete=\"off\">\n"
          "        <p id=\"toc-filter-status\" class=\"toc-status\" role=\"status\" aria-live=\"polite\"></p>\n"
          "        <nav aria-label=\"Section navigation\">\n"
          toc-html "\n"
          "        </nav>\n"
          "      </aside>\n")
       "")
     "      <article class=\"doc-content\">\n"
     body-html "\n"
     "      </article>\n"
     "    </div>\n"
     "  </main>\n"
     "  <footer class=\"site-footer\">\n"
     "    <div class=\"shell footer-inner\">\n"
     "      <div class=\"footer-services\" role=\"group\" aria-label=\"Reading mode and site statistics\">\n"
     "        <button type=\"button\" class=\"sembr-toggle\" aria-pressed=\"false\" title=\"Toggle semantic line breaks (one sentence per line)\">\n"
     "          One sentence per line: <span class=\"sembr-state\">off</span>\n"
     "        </button>\n"
     "        <a class=\"badge-link\" href=\"https://snapper.turtletech.us/community/\">\n"
     "          <img src=\"snapper-badge.svg\" width=\"172\" height=\"36\" alt=\"Read with Snapper\" referrerpolicy=\"no-referrer\" loading=\"lazy\">\n"
     "        </a>\n"
     "        <a class=\"badge-link\" href=\"https://antics.turtletech.us/\">\n"
     "          <img src=\"antics-badge.svg\" width=\"172\" height=\"36\" alt=\"Stats by Antics\" referrerpolicy=\"no-referrer\" loading=\"lazy\">\n"
     "        </a>\n"
     "      </div>\n"
     "      <div class=\"footer-meta\">\n"
     "        <p>Maintained by <a href=\"https://rgoswami.me\" rel=\"author\">Rohit Goswami (HaoZeke)</a> &middot; MIT License</p>\n"
     "        <div class=\"footer-links\">\n"
     (format "          <a href=\"%s\">Source</a>\n" rg/publish-repo-url)
     "          <a href=\"llms.txt\">llms.txt</a>\n"
     "          <a href=\"sitemap.xml\">Sitemap</a>\n"
     "          <a href=\"robots.txt\">robots.txt</a>\n"
     "        </div>\n"
     "      </div>\n"
     "    </div>\n"
     "  </footer>\n"
     "</body>\n"
     "</html>\n")))

(defun rg/publish--render-robots ()
  "Render `robots.txt' with Content-Signal and Sitemap directives."
  (concat
   "User-agent: *\n"
   "Allow: /\n"
   "Content-Signal: search=yes, ai-input=yes, ai-train=yes\n"
   "\n"
   (format "Sitemap: %s/sitemap.xml\n" rg/publish-site-origin)))

(defun rg/publish--render-sitemap (root)
  "Render `sitemap.xml' for published pages under ROOT."
  (concat
   "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
   "<urlset xmlns=\"http://www.sitemaps.org/schemas/sitemap/0.9\">\n"
   (mapconcat
    (lambda (page)
      (format "  <url>\n    <loc>%s</loc>\n    <lastmod>%s</lastmod>\n  </url>"
              (rg/publish--escape-html (plist-get page :canonical))
              (rg/publish--git-lastmod root (plist-get page :source))))
    rg/publish-pages
    "\n")
   "\n</urlset>\n"))

(defun rg/publish--render-site-index-txt ()
  "Render `llms.txt' summarizing dotdoom pages and repository structure."
  (concat
   "# dotDOOM\n"
   "\n"
   "> Literate Doom Emacs configuration maintained by Rohit Goswami (HaoZeke), featuring modular ERT-tested Emacs Lisp helpers, Snapper semantic line breaks, and reproducible Org documentation.\n"
   "\n"
   "## Documentation Pages\n"
   "\n"
   (format "- [Overview](%s/): Architecture, quickstart, Snapper workflow, and release process.\n"
           rg/publish-site-origin)
   (format "- [Configuration](%s/config.html): Literate config.org covering daemon-safe fonts, Colemak navigation, scientific writing, BibTeX, Snapper, and Org publishing.\n"
           rg/publish-site-origin)
   (format "- [Packages](%s/packages.html): Curated Doom Emacs package declarations for Org-Roam, citations, and language tooling.\n"
           rg/publish-site-origin)
   "\n"
   "## Repository Sources\n"
   "\n"
   (format "- [GitHub Repository](%s)\n" rg/publish-repo-url)
   (format "- [init.el](%s/blob/main/init.el): Enabled Doom modules and startup flags.\n" rg/publish-repo-url)
   (format "- [config.org](%s/blob/main/config.org): Canonical literate configuration source.\n" rg/publish-repo-url)
   (format "- [packages.org](%s/blob/main/packages.org): Canonical literate package source.\n" rg/publish-repo-url)
   (format "- [local/](%s/tree/main/local): Standalone Emacs Lisp modules and ERT tests.\n" rg/publish-repo-url)
   "\n"
   "## Verification Commands\n"
   "\n"
   "- `scripts/test-local-elisp`: Run all local ERT test suites in batch Emacs.\n"
   "- `scripts/tangle-doom-config`: Tangle `config.org` and `packages.org`.\n"
   "- `scripts/publish-docs --check`: Rebuild and verify the static HTML5 site.\n"))

(defun rg/publish--write-file (path content)
  "Write UTF-8 CONTENT to PATH, creating parent directories if needed."
  (make-directory (file-name-directory path) t)
  (let ((coding-system-for-write 'utf-8-unix))
    (with-temp-file path
      (insert content))))

(defun rg/publish-site (&optional root output-dir)
  "Publish all Org docs and SEO/GEO manifests from ROOT into OUTPUT-DIR."
  (interactive)
  (let* ((base (file-name-as-directory
                (expand-file-name (or root (rg/publish--repo-root)))))
         (out (file-name-as-directory
               (expand-file-name (or output-dir (expand-file-name "docs" base)))))
         (written nil))
    (make-directory out t)
    (dolist (page rg/publish-pages)
      (let* ((src (expand-file-name (plist-get page :source) base))
             (dest (expand-file-name (plist-get page :output) out))
             (body (rg/publish--export-org-body src))
             (html (rg/publish--render-page page body)))
        (unless (file-readable-p src)
          (user-error "Cannot read source file %s" src))
        (rg/publish--write-file dest html)
        (push dest written)))
    (dolist (pair (list (cons "robots.txt" (rg/publish--render-robots))
                        (cons "sitemap.xml" (rg/publish--render-sitemap base))
                        (cons "llms.txt" (rg/publish--render-site-index-txt))))
      (let ((dest (expand-file-name (car pair) out)))
        (rg/publish--write-file dest (cdr pair))
        (push dest written)))
    (nreverse written)))

(defun rg/publish--check-headings (html file)
  "Return a list of heading hierarchy error strings for HTML in FILE."
  (let ((pos 0)
        (h1-count 0)
        (prev-level nil)
        (errors nil))
    (while (string-match "<h\\([1-6]\\)\\b" html pos)
      (let ((lvl (string-to-number (match-string 1 html))))
        (when (= lvl 1)
          (setq h1-count (1+ h1-count)))
        (when (and prev-level (> lvl (1+ prev-level)))
          (push (format "%s: heading level jump h%d -> h%d" file prev-level lvl) errors))
        (setq prev-level lvl))
      (setq pos (match-end 0)))
    (unless (= h1-count 1)
      (push (format "%s: expected exactly 1 <h1>, found %d" file h1-count) errors))
    (nreverse errors)))

(defun rg/publish-verify-html (html page)
  "Verify SEO, Antics, Snapper, and WCAG invariants on HTML for PAGE.
Returns a list of failure descriptions, or nil when all checks pass."
  (let ((errors nil)
        (file (plist-get page :output))
        (canonical (plist-get page :canonical)))
    (unless (string-prefix-p "<!DOCTYPE html>\n<html lang=\"en\">" html)
      (push (format "%s: missing HTML5 doctype or lang=\"en\"" file) errors))
    (unless (string-match "<meta name=\"description\" content=\"\\([^\"]+\\)\">" html)
      (push (format "%s: missing meta description" file) errors))
    (when (string-match "<meta name=\"description\" content=\"\\([^\"]+\\)\">" html)
      (let ((len (length (match-string 1 html))))
        (when (or (< len 50) (> len 160))
          (push (format "%s: meta description length %d outside 50..160" file len) errors))))
    (unless (string-match-p (regexp-quote (format "<link rel=\"canonical\" href=\"%s\">" canonical)) html)
      (push (format "%s: missing canonical %s" file canonical) errors))
    (when (and (equal file "index.html")
               (string-match-p "rel=\"canonical\" href=\"[^\"]*index\\.html\"" html))
      (push "index.html: canonical must not end with /index.html" errors))
    (dolist (marker (list "<meta name=\"referrer\" content=\"strict-origin-when-cross-origin\">"
                          "<meta property=\"og:title\""
                          "<meta property=\"og:description\""
                          (format "<meta property=\"og:image\" content=\"%s\">" rg/publish-og-image)
                          "<meta name=\"twitter:card\" content=\"summary_large_image\">"
                          (format "<meta name=\"twitter:image\" content=\"%s\">" rg/publish-og-image)
                          "<script type=\"application/ld+json\">"
                          (format "<script defer src=\"%s\" data-errors=\"true\"></script>" rg/publish-antics-script)
                          "<script defer src=\"sembr.js\" data-sembr-engine=\"wasm\"></script>"
                          "class=\"tt-skip-link\""
                          "<main id=\"main-content\""
                          "class=\"sembr-toggle\""
                          "src=\"snapper-badge.svg\""
                          "src=\"antics-badge.svg\""
                          "referrerpolicy=\"no-referrer\""))
      (unless (string-match-p (regexp-quote marker) html)
        (push (format "%s: missing required marker %s" file marker) errors)))
    (dolist (banned '("solarized-css" "org-info.min.js" "rohit.goswami@aol.com"))
      (when (string-match-p (regexp-quote banned) html)
        (push (format "%s: contains banned legacy reference %s" file banned) errors)))
    (when (and (string-match-p "<pre class=\"src src-" html)
               (not (string-match-p "<span class=\"org-" html)))
      (push (format "%s: source blocks lack font-lock markup" file) errors))
    (setq errors (append errors (rg/publish--check-headings html file)))
    errors))

(defun rg/publish-verify-site (&optional root output-dir)
  "Verify all static site files under OUTPUT-DIR and check build reproducibility.
Signals an error if any invariant fails."
  (let* ((base (file-name-as-directory
                (expand-file-name (or root (rg/publish--repo-root)))))
         (out (file-name-as-directory
               (expand-file-name (or output-dir (expand-file-name "docs" base)))))
         (errors nil)
         (required-files '("index.html" "config.html" "packages.html"
                           "style.css" "site.js" "sembr.js"
                           "snapper-badge.svg" "antics-badge.svg"
                           "favicon.svg" "favicon.png" "apple-touch-icon.png" "og-card.png"
                           "robots.txt" "sitemap.xml" "llms.txt"
                           "CNAME" "keybase.txt")))
    (dolist (rel required-files)
      (let ((path (expand-file-name rel out)))
        (unless (and (file-readable-p path) (> (file-attribute-size (file-attributes path)) 0))
          (push (format "missing or empty site file: %s" rel) errors))))
    (let ((css-path (expand-file-name "style.css" out)))
      (when (file-readable-p css-path)
        (let ((css (with-temp-buffer (insert-file-contents css-path) (buffer-string))))
          (when (string-match-p "outline[[:space:]]*:[[:space:]]*\\(none\\|0\\)\\b" css)
            (push "style.css: contains forbidden outline: none / outline: 0" errors))
          (dolist (syn '("--syn-keyword" ".org-keyword" ".org-comment"))
            (unless (string-match-p (regexp-quote syn) css)
              (push (format "style.css: missing syntax token rule %s" syn) errors))))))
    (dolist (page rg/publish-pages)
      (let ((path (expand-file-name (plist-get page :output) out)))
        (when (file-readable-p path)
          (let ((html (with-temp-buffer (insert-file-contents path) (buffer-string))))
            (setq errors (append errors (rg/publish-verify-html html page)))))))
    (let ((robots-path (expand-file-name "robots.txt" out)))
      (when (file-readable-p robots-path)
        (let ((robots (with-temp-buffer (insert-file-contents robots-path) (buffer-string))))
          (dolist (needle (list "User-agent: *" "Content-Signal:"
                                (format "Sitemap: %s/sitemap.xml" rg/publish-site-origin)))
            (unless (string-match-p (regexp-quote needle) robots)
              (push (format "robots.txt: missing %s" needle) errors))))))
    (let ((sitemap-path (expand-file-name "sitemap.xml" out)))
      (when (file-readable-p sitemap-path)
        (let ((sitemap (with-temp-buffer (insert-file-contents sitemap-path) (buffer-string))))
          (dolist (page rg/publish-pages)
            (let ((loc (format "<loc>%s</loc>" (plist-get page :canonical))))
              (unless (string-match-p (regexp-quote loc) sitemap)
                (push (format "sitemap.xml: missing %s" loc) errors)))))))
    (let ((index-txt-path (expand-file-name "llms.txt" out)))
      (when (file-readable-p index-txt-path)
        (let ((index-txt (with-temp-buffer (insert-file-contents index-txt-path) (buffer-string))))
          (unless (string-prefix-p "# dotDOOM\n" index-txt)
            (push "llms.txt: must start with '# dotDOOM'" errors)))))
    (let ((tmp (make-temp-file "dotdoom-publish-check-" t)))
      (unwind-protect
          (progn
            (rg/publish-site base tmp)
            (dolist (rel '("index.html" "config.html" "packages.html"
                           "robots.txt" "sitemap.xml" "llms.txt"))
              (let ((live (expand-file-name rel out))
                    (fresh (expand-file-name rel tmp)))
                (when (and (file-readable-p live) (file-readable-p fresh))
                  (let ((a (with-temp-buffer (insert-file-contents live) (buffer-string)))
                        (b (with-temp-buffer (insert-file-contents fresh) (buffer-string))))
                    (unless (equal a b)
                      (push (format "%s: out of date; run scripts/publish-docs" rel) errors)))))))
        (when (file-directory-p tmp)
          (delete-directory tmp t))))
    (when errors
      (error "dotdoom publish verification failed:\n- %s"
             (mapconcat #'identity errors "\n- ")))
    t))

(defun rg/publish-register-org-project (&optional root)
  "Register the `dotdoom' Org publish entry delegating to `rg/publish-site'."
  (let* ((base (file-name-as-directory
                (expand-file-name (or root (rg/publish--repo-root)))))
         (out (expand-file-name "docs" base)))
    (unless (boundp 'org-publish-project-alist)
      (setq org-publish-project-alist nil))
    (setf (alist-get "dotdoom" org-publish-project-alist nil nil #'equal)
          (list :base-directory base
                :publishing-directory out
                :base-extension "org"
                :exclude ".*"
                :include '("README.org" "config.org" "packages.org")
                :publishing-function
                (lambda (_plist _filename _pub-dir)
                  (rg/publish-site base out))))))

(defun rg/publish-batch-build ()
  "Batch entrypoint for building static docs into `docs/'."
  (let ((written (rg/publish-site)))
    (princ (format "Published %d files.\n" (length written)))))

(defun rg/publish-batch-check ()
  "Batch entrypoint for verifying static docs under `docs/'."
  (rg/publish-verify-site)
  (princ "dotdoom site verification passed.\n"))

(provide 'rg-publish)
;;; rg-publish.el ends here
