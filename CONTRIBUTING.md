# Contributing to dotdoom

## Branching and Commit Conventions

1. Branch from `develop` using a short-lived topic branch (`feat/<slug>`, `fix/<slug>`, `docs/<slug>`, `chore/<slug>`).
2. Write every commit message using Conventional Commits (`feat:`, `fix:`, `security:`, `perf:`, `refactor:`, `docs:`, `test:`, `build:`, `ci:`, `chore:`, `style:`, `revert:`).
3. Verify commits, scripts, and tests before opening a pull request:

```bash
cog check --from-latest-tag --ignore-merge-commits
bash -n scripts/tangle-doom-config scripts/test-local-elisp scripts/publish-docs
scripts/test-local-elisp
scripts/tangle-doom-config
scripts/publish-docs --check
```

4. Releases promote `develop` into `main` with `--no-ff` and cut an annotated SemVer tag (`vX.Y.Z`) via `cog bump --auto`.

## Pull Request Checklist

- Self-review the full `git diff` for complexity, clarity, risk, robustness, and test coverage.
- Verify Conventional Commits, shell syntax, local ERT tests, and Org tangling pass.
- Do not commit secrets, tokens, or unencrypted host-local credentials.
