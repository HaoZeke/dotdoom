# Security Policy

## Reporting a vulnerability

Email the maintainer at [rgoswami@ieee.org](mailto:rgoswami@ieee.org) with a
description, a reproducer, the affected tag, and the expected impact. Do not
open a public issue for security matters.

There is no bug bounty.

## Supported versions

Security fixes land on `main` and ship in the next `vX.Y.Z` tag. Older tags
receive best-effort attention; upgrade to the latest one.

## Scope

In scope: Emacs Lisp helpers under `local/`, tangle and test scripts under
`scripts/`, GitHub Actions workflows under `.github/workflows/`, and the
configuration generated from `config.org` and `packages.org`.

Out of scope: upstream Doom Emacs, GNU Emacs, and third-party Emacs packages.
