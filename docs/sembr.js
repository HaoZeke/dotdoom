// Snapper semantic line breaks reader toggle
// Canonical drop-in script hosted at https://snapper.turtletech.us/sembr.js
// Usage:
//   <script defer src="https://snapper.turtletech.us/sembr.js"></script>
//   <button type="button" class="sembr-toggle" aria-pressed="false">
//     semantic line breaks: <span class="sembr-state">off</span>
//   </button>
(function () {
  if (typeof document === "undefined" || window.toggleSembr) return;
  var root = document.documentElement;
  var options = document.currentScript || root;
  var defaultOn = (options.dataset.sembrDefault || root.dataset.sembrDefault) !== "off";
  var useWasm = (options.dataset.sembrEngine || root.dataset.sembrEngine) === "wasm";
  var formatter;
  var loading;
  var STORAGE_KEY = "sembr";
  var STYLE_ID = "snapper-sembr-style";
  var ABBREV = /^(?:dr|prof|mr|mrs|ms|st|fig|figs|eq|eqs|sec|ch|no|vol|rev|gen|col|lt|sr|jr|vs|etc|al|e\.g|i\.e|cf|ca|ehf|inc|ltd|co|corp|dept|univ|jan|feb|mar|apr|aug|sept|oct|nov|dec|pp|ed|eds|ref|refs|est|approx|viz)$/i;
  var SKIP_TAGS = { CODE: 1, PRE: 1, KBD: 1, SAMP: 1, SCRIPT: 1, STYLE: 1, SVG: 1, MATH: 1, BUTTON: 1 };
  var observer = null;
  // The page keeps its own text node in front of the sentences, emptied, because
  // the script that made it may still write to it, move it or take it out. Scripts
  // that go through the text of a page, such as translators, find the sentences.
  // Some of them touch every text node, and normalize() removes the empty ones.
  // That happens to the twin too, so a change to the node alone is the page's own.
  var splits = new WeakMap();
  // The emptied node answers with this in place of its text. `node.data += more`
  // then says where the old text belongs. trim() drops it, so that a script which
  // looks for text passes over the node.
  var OLD_TEXT = "\ufeff\ufeff";
  var ANSWERS = ["data", "nodeValue", "textContent", "length", "appendData", "insertData", "deleteData", "replaceData"];

  function injectStyle() {
    if (document.getElementById(STYLE_ID)) return;
    var s = document.createElement("style");
    s.id = STYLE_ID;
    s.textContent =
      '[data-sembr="on"] [data-snapper-preline="1"]{white-space:pre-line;}' +
      '[data-sembr="on"] .snapper-br{display:block;height:0;overflow:hidden;}' +
      '[data-sembr="on"] .snapper-br>span{display:none;}' +
      'button.sembr-toggle,.sembr-toggle{display:inline;width:auto;min-width:0;margin:0;padding:0 2px;border:0;border-bottom:1px dashed currentColor;border-radius:0;background:transparent;box-shadow:none;font:inherit;font-weight:inherit;line-height:inherit;color:inherit;vertical-align:baseline;appearance:none;cursor:pointer;opacity:1;}' +
      'button.sembr-toggle:hover,.sembr-toggle:hover,[data-sembr="on"] .sembr-toggle{opacity:1;}';
    document.head.appendChild(s);
  }

  function isSkippedNode(node) {
    var el = node.parentElement;
    while (el) {
      if (SKIP_TAGS[el.tagName]) return true;
      if (el.classList && (el.classList.contains("katex") || el.classList.contains("MathJax") || el.classList.contains("no-sembr") || el.classList.contains("snapper-br"))) {
        return true;
      }
      if (el.tagName === "P") break;
      el = el.parentElement;
    }
    return false;
  }

  function isAbbreviation(before) {
    var m = before.match(/([A-Za-z.]+)$/);
    if (!m) return false;
    var word = m[1];
    if (ABBREV.test(word)) return true;
    if (/^[A-Za-z]$/.test(word)) return true;
    if (/^(?:[A-Za-z]\.){1,3}[A-Za-z]$/.test(word)) return true;
    return false;
  }

  // Match a paragraph as a whole: a question mark and the following space
  // often belong to different text nodes, e.g. <strong>Why?</strong> Here.
  function simpleBreaks(text) {
    var re = /([.!?。！？؟]["')\]}»›”’]*)(\s+)(?=\S)/g;
    var breaks = [];
    var match;
    while ((match = re.exec(text))) {
      if (match[1][0] === ".") {
        var before = text.slice(0, match.index);
        if (/\d$/.test(before) && /^\d/.test(text[re.lastIndex])) continue;
        if (isAbbreviation(before) || before.endsWith(".")) continue;
      }
      breaks.push(match.index + match[1].length);
    }
    return breaks;
  }

  // The formatter works in plaintext. Only accept its whitespace decisions.
  // Never write formatted HTML or replace a link with its label.
  function sentenceBreaks(text) {
    if (formatter) {
      try {
        var source = text.trim().replace(/\s+/g, " ");
        var output = formatter(source).trim();
        if (output.replace(/\s+/g, " ") === source) {
          var spaces = output.match(/\s+/g) || [];
          var gaps = /\s+(?=\S)/g;
          gaps.lastIndex = text.search(/\S/);
          var breaks = [];
          for (var i = 0; i < spaces.length; i++) {
            var gap = gaps.exec(text);
            if (spaces[i].includes("\n")) breaks.push(gap.index);
          }
          return breaks;
        }
      } catch (_) {
        // Keep the reader usable if a formatter cannot handle this paragraph.
      }
    }
    return simpleBreaks(text);
  }

  function ownText(node) {
    return Object.getOwnPropertyDescriptor(CharacterData.prototype, "data").get.call(node);
  }

  // Until the page writes to the node, reads and edits count from its old text.
  function answerForText(node, text) {
    ANSWERS.slice(0, 3).forEach(function (name) {
      Object.defineProperty(node, name, {
        configurable: true,
        get: function () { return OLD_TEXT; },
        set: function (value) {
          if (value === OLD_TEXT) return;
          release(node);
          node[name] = typeof value === "string" ? value.split(OLD_TEXT).join(text) : value;
        }
      });
    });
    Object.defineProperty(node, "length", { configurable: true, get: function () { return text.length; } });
    ANSWERS.slice(4).forEach(function (name) {
      Object.defineProperty(node, name, {
        configurable: true,
        value: function () {
          release(node);
          node.data = text;
          return node[name].apply(node, arguments);
        }
      });
    });
  }

  function release(node) {
    ANSWERS.forEach(function (name) { delete node[name]; });
  }

  function showSentences(node, sentences) {
    var split = {
      text: node.data,
      twin: document.createTextNode(""),
      start: document.createComment("sembr"),
      end: document.createComment("/sembr")
    };
    splits.set(node, split);
    node.data = "";
    node.after(split.twin, split.start, sentences, split.end);
    answerForText(node, split.text);
    if (!observer) return;
    // Observed one by one, they are followed outside the document as well.
    observer.observe(node, { characterData: true });
    observer.observe(split.twin, { characterData: true });
  }

  function removeSentences(split) {
    split.twin.remove();
    if (!split.start.parentNode || !split.end.parentNode) return;
    var range = document.createRange();
    range.setStartBefore(split.start);
    range.setEndAfter(split.end);
    range.deleteContents();
  }

  function splitAgain(node) {
    var p = node.parentElement && node.parentElement.closest("p");
    if (!p) return;
    delete p.dataset.snapperDone;
    delete p.dataset.snapperPreline;
  }

  // Old sentences go when the page updates, moves or removes their text node.
  function followPage(records) {
    var changed = new Set();
    var written = new Set();
    records.forEach(function (record) {
      record.addedNodes.forEach(changed.add, changed);
      record.removedNodes.forEach(changed.add, changed);
      // Nodes that the page puts behind its text belong behind the sentences.
      changed.add(record.previousSibling);
      if (record.type === "characterData") {
        changed.add(record.target);
        written.add(record.target);
      }
    });
    changed.forEach(function (node) {
      var split = splits.get(node);
      if (!split) return;
      var twin = split.twin;
      if (changed.has(twin) && ownText(node) === ownText(twin) && !node.parentNode === !twin.parentNode) {
        if (!node.parentNode && split.start.parentNode) split.start.before(node, twin);
        return;
      }
      splits.delete(node);
      release(node);
      if (!written.has(node)) node.data = split.text;
      splitAgain(node);
      splitAgain(split.end);
      removeSentences(split);
    });
  }

  function splitParagraph(p) {
    if (p.dataset.snapperDone === "1") return;
    var walker = document.createTreeWalker(p, NodeFilter.SHOW_TEXT);
    var nodes = [];
    var text = "";
    var node;
    while ((node = walker.nextNode())) {
      if (isSkippedNode(node)) {
        text += "\ufffc";
      } else {
        nodes.push({ node: node, start: text.length });
        text += node.data;
      }
    }
    if (!text.trim()) return;
    p.dataset.snapperDone = "1";
    var lines = text.trim().split("\n");
    var preline = lines.length > 1 && lines.slice(0, -1).every(function (line) {
      return !line.trim() || /[.!?:。！？؟]["')\]}»›”’]*\s*$/.test(line);
    });
    if (preline) p.dataset.snapperPreline = "1";
    var breaks = sentenceBreaks(text);
    var index = 0;
    for (var i = 0; i < nodes.length && index < breaks.length; i++) {
      var part = nodes[i];
      var value = part.node.data;
      var last = 0;
      var fragment = document.createDocumentFragment();
      while (index < breaks.length && breaks[index] < part.start + value.length) {
        var offset = breaks[index++] - part.start;
        var space = value.slice(offset).match(/^\s+/)[0];
        if (preline && space.includes("\n")) continue;
        fragment.appendChild(document.createTextNode(value.slice(last, offset)));
        var br = document.createElement("span");
        br.className = "snapper-br";
        br.setAttribute("aria-hidden", "true");
        // Preserve the exact separator in flowing text, including nonbreaking spaces.
        var separator = document.createElement("span");
        separator.textContent = space;
        br.appendChild(separator);
        fragment.appendChild(br);
        last = offset + space.length;
      }
      if (last) {
        fragment.appendChild(document.createTextNode(value.slice(last)));
        showSentences(part.node, fragment);
      }
    }
  }

  function applyParagraphs() {
    var paras = document.querySelectorAll("main p, article p, section p, .post-content p, .content p, .yue p");
    for (var i = 0; i < paras.length; i++) {
      var p = paras[i];
      if (p.closest("header, footer, nav, pre, table, figure, .no-sembr")) continue;
      splitParagraph(p);
    }
  }

  function syncButtons(on) {
    var buttons = document.querySelectorAll(".sembr-toggle");
    for (var i = 0; i < buttons.length; i++) {
      buttons[i].setAttribute("aria-pressed", on ? "true" : "false");
      var state = buttons[i].querySelector(".sembr-state");
      if (state && state.textContent !== (on ? "on" : "off")) state.textContent = on ? "on" : "off";
    }
  }

  async function loadFormatter() {
    var api = await import("https://app.snapper.turtletech.us/snapper_fmt.js");
    await api.default();
    var config = new api.WasmConfig();
    config.set_format(api.WasmFormat.Plaintext);
    return function (text) { return api.formatText(text, config); };
  }

  function update() {
    if (observer) followPage(observer.takeRecords());
    var on = root.dataset.sembr === "on";
    syncButtons(on);
    if (!on) return;
    if (useWasm && !loading) {
      loading = Promise.race([
        loadFormatter(),
        new Promise(function (resolve) { setTimeout(resolve, 3000); })
      ]).catch(function () { return null; }).then(function (format) {
        formatter = format;
        useWasm = false;
        update();
      });
    }
    if (!useWasm) {
      root.dataset.sembrActiveEngine = formatter ? "wasm" : "js";
      applyParagraphs();
      // The records so far are the splits made here, not changes by the page.
      if (observer) observer.takeRecords();
    }
  }

  function setSembr(on, persist) {
    root.dataset.sembr = on ? "on" : "off";
    if (persist) {
      try { window.localStorage.setItem(STORAGE_KEY, root.dataset.sembr); } catch (_) {}
    }
    update();
  }

  window.toggleSembr = function () {
    setSembr(root.dataset.sembr !== "on", true);
  };

  function init() {
    injectStyle();
    // Client-side routing can replace the footer even while the setting is off.
    if (typeof MutationObserver !== "undefined") {
      observer = new MutationObserver(function (records) {
        followPage(records);
        update();
      });
      observer.observe(document.body, { childList: true, subtree: true });
    }
    var saved;
    try { saved = window.localStorage.getItem(STORAGE_KEY); } catch (_) {}
    setSembr(saved === "on" || (saved !== "off" && defaultOn), false);
    document.addEventListener("click", function (event) {
      if (event.target.closest(".sembr-toggle")) window.toggleSembr();
    });
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", init);
  } else {
    init();
  }
})();
