;;; rg-publish-test.el --- Tests for dotdoom static site publisher -*- lexical-binding: t; -*-

(require 'ert)
(require 'rg-publish)

(ert-deftest rg-publish-extracts-and-renders-nested-toc ()
  (let* ((html (concat "<h2 id=\"org0000001\">Overview</h2>"
                       "<h3 id=\"org0000002\">Fonts &amp; UI</h3>"
                       "<h4 id=\"org0000003\">Daemon</h4>"
                       "<h2 id=\"org0000004\">Packages</h2>"))
         (headings (rg/publish--extract-headings html))
         (toc (rg/publish--render-toc-items headings)))
    (should (= (length headings) 4))
    (should (string-match-p "<ul class=\"toc-list\">" toc))
    (should (string-match-p "href=\"#org0000001\">Overview</a>" toc))
    (should (string-match-p "href=\"#org0000002\">Fonts &amp; UI</a>" toc))
    (should-not (string-match-p "&amp;amp;" toc))
    (should (string-match-p "href=\"#org0000003\">Daemon</a>" toc))
    (should (string-match-p "href=\"#org0000004\">Packages</a>" toc))))

(ert-deftest rg-publish-rewrites-repo-relative-links ()
  (let ((out (rg/publish--rewrite-links
              "<a href=\"README.html\">Home</a><a href=\"CONTRIBUTING.md\">C</a><a href=\"SECURITY.md\">S</a><a href=\"local/async-ox.el\">A</a>")))
    (should (string-match-p "href=\"index.html\"" out))
    (should (string-match-p "https://github.com/HaoZeke/dotdoom/blob/main/CONTRIBUTING.md" out))
    (should (string-match-p "https://github.com/HaoZeke/dotdoom/blob/main/SECURITY.md" out))
    (should (string-match-p "https://github.com/HaoZeke/dotdoom/blob/main/local/async-ox.el" out))))

(ert-deftest rg-publish-renders-sota-page-and-passes-verification ()
  (let* ((page (car rg/publish-pages))
         (body "<h2 id=\"org0000001\">Quickstart</h2><p>First sentence. Second sentence.</p><h3 id=\"org0000002\">Verify</h3><p>Run tests.</p>")
         (html (rg/publish--render-page page body)))
    (should (null (rg/publish-verify-html html page)))
    (should (string-match-p "application/ld\\+json" html))
    (should (string-match-p "SoftwareSourceCode" html))
    (should (string-match-p "data-errors=\"true\"" html))
    (should (string-match-p "data-sembr-engine=\"wasm\"" html))))

(ert-deftest rg-publish-detects-heading-jumps-and-multiple-h1 ()
  (let* ((page (car rg/publish-pages))
         (bad-body "<h1>Duplicate</h1><h3 id=\"skip\">Skipped H2</h3>")
         (html (rg/publish--render-page page bad-body))
         (errors (rg/publish-verify-html html page)))
    (should (cl-some (lambda (e) (string-match-p "expected exactly 1 <h1>" e)) errors))
    (should (cl-some (lambda (e) (string-match-p "heading level jump h1 -> h3" e)) errors))))

(ert-deftest rg-publish-generates-seo-and-geo-manifests ()
  (let ((robots (rg/publish--render-robots))
        (sitemap (rg/publish--render-sitemap (rg/publish--repo-root)))
        (index-txt (rg/publish--render-site-index-txt)))
    (should (string-match-p "User-agent: \\*" robots))
    (should (string-match-p "Content-Signal: search=yes, ai-input=yes, ai-train=yes" robots))
    (should (string-match-p "Sitemap: https://dotdoom.rgoswami.me/sitemap.xml" robots))
    (should (string-match-p "<loc>https://dotdoom.rgoswami.me/</loc>" sitemap))
    (should (string-match-p "<loc>https://dotdoom.rgoswami.me/config.html</loc>" sitemap))
    (should (string-match-p "<loc>https://dotdoom.rgoswami.me/packages.html</loc>" sitemap))
    (should (string-prefix-p "# dotDOOM\n" index-txt))))

(ert-deftest rg-publish-export-is-deterministic ()
  (let ((tmp1 (make-temp-file "rg-pub-1-" t))
        (tmp2 (make-temp-file "rg-pub-2-" t)))
    (unwind-protect
        (progn
          (rg/publish-site (rg/publish--repo-root) tmp1)
          (rg/publish-site (rg/publish--repo-root) tmp2)
          (dolist (rel '("index.html" "config.html" "packages.html" "robots.txt" "sitemap.xml" "llms.txt"))
            (let ((a (with-temp-buffer (insert-file-contents (expand-file-name rel tmp1)) (buffer-string)))
                  (b (with-temp-buffer (insert-file-contents (expand-file-name rel tmp2)) (buffer-string))))
              (should (equal a b)))))
      (when (file-directory-p tmp1) (delete-directory tmp1 t))
      (when (file-directory-p tmp2) (delete-directory tmp2 t)))))

(provide 'rg-publish-test)
;;; rg-publish-test.el ends here
