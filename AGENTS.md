# AGENTS.md

Homebrew tap for sagmans apps. Users install with
`brew install --cask sagmans/tap/<cask>`. See `README.md`.

## Casks are published, not edited here

Each file in `Casks/` is the output of a release step in its app repository.
`Casks/sweetmx.rb` comes from `make cask` in `sagmans/sweetmx`, from the
template `packaging/homebrew/sweetmx.rb.template`. Change a cask in its app
repository; a change made only here is replaced by the next release.

A cask is code that Homebrew runs on a user's Mac. Every cask pins a SHA-256
checksum. A plain uninstall must not remove user data; only `zap` may.

## Git hooks

After cloning, run `scripts/setup-hooks` once. It sets
`core.hooksPath=.githooks` for this clone and its worktrees. The hooks run the
generic checks first (DCO sign-off, message structure, gitleaks secret scan,
signed commits on push), then this repo's checks in `.githooks/<hook>.d/`. They
replace pull-request CI.

All checks must pass before a push. Never bypass them with `--no-verify`. The
generic files in `.githooks/` and `scripts/setup-hooks` are copies of the dotf
template (`templates/githooks/`); change them there, not here.

- `pre-commit` and `pre-push` run `scripts/check-casks.sh` and
  `scripts/check-shell.sh`: every cask must pin a SHA-256 checksum and pass
  `brew style`, and repository shell scripts and hook drop-ins must pass
  `shellcheck` and `shfmt`. `pre-commit` checks the staged tree; `pre-push`
  checks each pushed tip.
- The checks need `brew`, `shellcheck`, and `shfmt`. A missing tool blocks the
  hook.
- `brew audit` reads a cask only from an installed tap, so it cannot run on a
  commit that is not pushed. Run it after a publish:
  `brew audit --cask --strict sagmans/tap/<cask>`.

Commit messages follow `.githooks/GIT_CONVENTION.md`, which `commit-msg` and
`pre-push` enforce. The generic checks need gitleaks, osv-scanner, semgrep,
lizard and markdownlint-cli2. A missing tool blocks the hook.
