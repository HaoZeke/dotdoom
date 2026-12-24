# Changelog

All notable changes to `HaoZeke/dotdoom` are documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and
releases follow [Semantic Versioning](https://semver.org/spec/v2.0.0.html)
using annotated `vX.Y.Z` tags maintained with [Cocogitto](https://docs.cocogitto.io/).

- - -
## [v0.2.1](https://github.com/HaoZeke/dotdoom/compare/v0.2.0..v0.2.1) - 2026-12-24
#### Bug Fixes
- (**docs**) restore native Emacs font-lock syntax highlighting for published site - ([4ff04d5](https://github.com/HaoZeke/dotdoom/commit/4ff04d57eb081968bc62e7adf736796e98226730)) - [@HaoZeke](https://github.com/HaoZeke)

- - -

## [v0.2.0](https://github.com/HaoZeke/dotdoom/compare/v0.1.0..v0.2.0) - 2026-12-24
#### Features
- (**docs**) add deterministic HTML5 publisher with SEO, Antics, and Snapper - ([50fdbf0](https://github.com/HaoZeke/dotdoom/commit/50fdbf0862a325b3919abc1091de081050f47a84)) - [@HaoZeke](https://github.com/HaoZeke)
- (**site**) ship WCAG 2.2 AA design system, self-hosted fonts, badges, and rebuilt docs - ([5e15bc8](https://github.com/HaoZeke/dotdoom/commit/5e15bc8c75e1f6e51d4d6799b9265ee8d6057c8d)) - [@HaoZeke](https://github.com/HaoZeke)
- (**snapper**) support v0.14 formats, changed/sdiff checks, and repo config - ([a416677](https://github.com/HaoZeke/dotdoom/commit/a4166772e1f7fc2f92a513f5763699c42b075d43)) - [@HaoZeke](https://github.com/HaoZeke)
- (**ui**) add daemon-safe font selector and refresh site metadata - ([772bcce](https://github.com/HaoZeke/dotdoom/commit/772bccee5a21b888a7fa734f25fc0d29be204cbc)) - [@HaoZeke](https://github.com/HaoZeke)
#### Bug Fixes
- (**snapper**) dynamically bind apheleia vars in ERT test - ([8a05c60](https://github.com/HaoZeke/dotdoom/commit/8a05c60995bcf5dd3f2db7b3a78ee0bc8a9dd1f4)) - [@HaoZeke](https://github.com/HaoZeke)
#### Documentation
- (**readme**) align README with TurtleTech contract and enforce Snapper in CI - ([1b773bf](https://github.com/HaoZeke/dotdoom/commit/1b773bf01b01f5f07d62fd7857e0f31a7b886811)) - [@HaoZeke](https://github.com/HaoZeke)

- - -


## [v0.1.0] - 2026-12-24

### Features

- Establish the initial SemVer baseline for the literate Doom Emacs configuration (`config.org`), local Elisp modules (`local/`), and ERT test suite.
- Adopt repository standards configuration (`.editorconfig`, `cog.toml`, `SECURITY.md`, `CONTRIBUTING.md`, `CHANGELOG.md`, and `.github/pull_request_template.md`) with a `develop` to `main` SemVer release workflow.
- Add `ookcite` workspace, bibliography audit, and bracketed `org-cite` bindings across `org-mode`, LaTeX, and BibTeX modes.

### Bug Fixes

- Defer encrypted init files during headless Emacs daemon startup so non-interactive daemons start cleanly.
- Resolve the private implementation path in `local/rg-trace-feedback.el` relative to `load-file-name` instead of falling back to `user-emacs-directory`.

### CI & Automation

- Harden `.github/workflows/ci.yml` with explicit read-only permissions, SHA-pinned `actions/checkout`, and SHA-256-verified `snapper` installation across `main` and `develop`.
- Add `.github/workflows/commit-lint.yml` running Cocogitto Conventional Commits verification from the latest `vX.Y.Z` tag.
- Audit repository history for large files in `.github/workflows/large-files.yml`.

### Tests

- Assert the default Ridley library path in `local/rg-trawl-test.el` without requiring a host-local file on CI runners.
- Verify bracketed `[cite:@...]` formatting in `local/rg-cite-notes-test.el`.
