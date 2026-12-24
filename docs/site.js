(function () {
  "use strict";

  var THEME_KEY = "dotdoom-theme";
  var root = document.documentElement;

  function track(name, props) {
    if (window.antics && typeof window.antics.event === "function") {
      try {
        window.antics.event(name, props || {});
      } catch (_) {
        // Ignore telemetry errors when blocked or offline.
      }
    }
  }

  function currentTheme() {
    var attr = root.dataset.theme;
    if (attr === "dark" || attr === "light") return attr;
    return window.matchMedia && window.matchMedia("(prefers-color-scheme: dark)").matches
      ? "dark"
      : "light";
  }

  function syncThemeButtons(theme) {
    var buttons = document.querySelectorAll("[data-theme-toggle]");
    var nextLabel = theme === "dark" ? "Light" : "Dark";
    buttons.forEach(function (btn) {
      btn.setAttribute("aria-pressed", theme === "dark" ? "true" : "false");
      btn.setAttribute("aria-label", "Switch to " + nextLabel.toLowerCase() + " theme");
      var label = btn.querySelector("[data-theme-label]");
      if (label) label.textContent = nextLabel + " theme";
    });
  }

  function applyTheme(theme, persist) {
    root.dataset.theme = theme;
    syncThemeButtons(theme);
    if (persist) {
      try {
        localStorage.setItem(THEME_KEY, theme);
      } catch (_) {
        // Ignore storage failures in private contexts.
      }
    }
  }

  function initThemeToggle() {
    syncThemeButtons(currentTheme());
    document.querySelectorAll("[data-theme-toggle]").forEach(function (btn) {
      btn.addEventListener("click", function () {
        var next = currentTheme() === "dark" ? "light" : "dark";
        applyTheme(next, true);
        track("Theme Toggle", { theme: next });
      });
    });

    if (window.matchMedia) {
      var mq = window.matchMedia("(prefers-color-scheme: dark)");
      var onChange = function (ev) {
        try {
          if (localStorage.getItem(THEME_KEY)) return;
        } catch (_) {
          // Proceed with system theme.
        }
        applyTheme(ev.matches ? "dark" : "light", false);
      };
      if (typeof mq.addEventListener === "function") {
        mq.addEventListener("change", onChange);
      }
    }
  }

  function ensureLiveRegion() {
    var region = document.getElementById("dotdoom-live-status");
    if (region) return region;
    region = document.createElement("div");
    region.id = "dotdoom-live-status";
    region.className = "sr-only";
    region.setAttribute("role", "status");
    region.setAttribute("aria-live", "polite");
    document.body.appendChild(region);
    return region;
  }

  function announce(msg) {
    var region = ensureLiveRegion();
    region.textContent = "";
    window.setTimeout(function () {
      region.textContent = msg;
    }, 20);
  }

  function detectLanguage(pre) {
    var cls = pre.className || "";
    var match = cls.match(/\bsrc-([A-Za-z0-9_+-]+)\b/);
    if (!match) return "code";
    var raw = match[1];
    var map = {
      "emacs-lisp": "Emacs Lisp",
      elisp: "Emacs Lisp",
      bash: "Bash",
      sh: "Shell",
      shell: "Shell",
      org: "Org",
      python: "Python",
      latex: "LaTeX",
      json: "JSON",
      yaml: "YAML",
      toml: "TOML",
      nix: "Nix"
    };
    return map[raw.toLowerCase()] || raw;
  }

  function initCodeBlocks() {
    var containers = document.querySelectorAll(".org-src-container");
    containers.forEach(function (container) {
      var pre = container.querySelector("pre");
      if (!pre || container.querySelector(".code-toolbar")) return;
      var lang = detectLanguage(pre);
      var toolbar = document.createElement("div");
      toolbar.className = "code-toolbar";

      var badge = document.createElement("span");
      badge.className = "code-lang";
      badge.textContent = lang;

      var button = document.createElement("button");
      button.type = "button";
      button.className = "copy-btn";
      button.textContent = "Copy";
      button.setAttribute("aria-label", "Copy " + lang + " code block");

      button.addEventListener("click", function () {
        var text = pre.textContent || "";
        var finish = function () {
          button.textContent = "Copied";
          announce("Copied " + lang + " code block to clipboard.");
          track("Copy Code", { language: lang });
          window.setTimeout(function () {
            button.textContent = "Copy";
          }, 1600);
        };
        if (navigator.clipboard && typeof navigator.clipboard.writeText === "function") {
          navigator.clipboard.writeText(text).then(finish, function () {
            announce("Clipboard copy is unavailable in this browser.");
          });
        } else {
          announce("Clipboard copy is unavailable in this browser.");
        }
      });

      toolbar.appendChild(badge);
      toolbar.appendChild(button);
      container.insertBefore(toolbar, pre);
      container.classList.add("has-toolbar");
    });
  }

  function initHeadingAnchors() {
    var headings = document.querySelectorAll(".doc-content h2[id], .doc-content h3[id]");
    headings.forEach(function (heading) {
      if (heading.querySelector(".heading-anchor")) return;
      var link = document.createElement("a");
      link.className = "heading-anchor";
      link.href = "#" + heading.id;
      link.textContent = "#";
      link.setAttribute("aria-label", "Permalink to " + (heading.textContent || "section").trim());
      heading.appendChild(link);
    });
  }

  function initTables() {
    document.querySelectorAll(".doc-content table").forEach(function (table) {
      if (table.parentElement && table.parentElement.classList.contains("table-wrap")) return;
      var wrap = document.createElement("div");
      wrap.className = "table-wrap";
      table.parentNode.insertBefore(wrap, table);
      wrap.appendChild(table);
    });
  }

  function initTocFilter() {
    var input = document.getElementById("toc-filter");
    var list = document.querySelector(".doc-toc .toc-list");
    var status = document.getElementById("toc-filter-status");
    if (!input || !list) return;

    var items = Array.prototype.slice.call(list.querySelectorAll("li"));
    input.addEventListener("input", function () {
      var q = input.value.trim().toLowerCase();
      var matches = 0;
      items.forEach(function (li) {
        var link = li.querySelector(":scope > a");
        var text = link ? link.textContent.toLowerCase() : "";
        var hit = !q || text.indexOf(q) !== -1;
        li.dataset.tocDirectHit = hit ? "1" : "0";
        if (hit && q) matches += 1;
      });
      items.forEach(function (li) {
        var show = !q || li.dataset.tocDirectHit === "1" || li.querySelector('li[data-toc-direct-hit="1"]');
        li.classList.toggle("toc-hidden", !show);
      });
      if (status) {
        status.textContent = q
          ? matches + (matches === 1 ? " matching section" : " matching sections")
          : "";
      }
    });
  }

  function initScrollSpy() {
    if (!("IntersectionObserver" in window)) return;
    var tocLinks = Array.prototype.slice.call(document.querySelectorAll(".doc-toc .toc-list a[href^='#']"));
    if (!tocLinks.length) return;

    var byId = {};
    var targets = [];
    tocLinks.forEach(function (link) {
      var id = link.getAttribute("href").slice(1);
      var target = document.getElementById(id);
      if (target) {
        byId[id] = link;
        targets.push(target);
      }
    });
    if (!targets.length) return;

    var active = null;
    var observer = new IntersectionObserver(
      function (entries) {
        entries.forEach(function (entry) {
          if (entry.isIntersecting) {
            var next = byId[entry.target.id];
            if (next && next !== active) {
              if (active) active.removeAttribute("aria-current");
              next.setAttribute("aria-current", "location");
              active = next;
            }
          }
        });
      },
      { rootMargin: "-15% 0px -75% 0px", threshold: 0 }
    );
    targets.forEach(function (el) {
      observer.observe(el);
    });
  }

  function initAnalyticsClicks() {
    document.addEventListener("click", function (ev) {
      var target = ev.target;
      if (!target || typeof target.closest !== "function") return;
      var link = target.closest("a[href]");
      if (link && link.hostname && link.hostname !== window.location.hostname) {
        track("Outbound Link", { url: link.href });
        return;
      }
      var sembrBtn = target.closest(".sembr-toggle");
      if (sembrBtn) {
        window.setTimeout(function () {
          track("Sembr Toggle", { state: root.dataset.sembr || "off" });
        }, 0);
      }
    });
  }

  function boot() {
    initThemeToggle();
    initCodeBlocks();
    initHeadingAnchors();
    initTables();
    initTocFilter();
    initScrollSpy();
    initAnalyticsClicks();
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", boot);
  } else {
    boot();
  }
})();
