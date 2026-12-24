# Changelog

All notable changes to `HaoZeke/dotdoom` are documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and
releases follow [Semantic Versioning](https://semver.org/spec/v2.0.0.html)
using annotated `vX.Y.Z` tags maintained with [Cocogitto](https://docs.cocogitto.io/).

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
