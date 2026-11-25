# sagmans Homebrew tap

[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

Homebrew casks for sagmans apps.

## Casks

| Cask | App | Requires |
| --- | --- | --- |
| `sweetmx` | [SweetMX](https://github.com/sagmans/sweetmx), a launcher for app search and clipboard history | macOS 26 or later |

## Install

```bash
brew install --cask sagmans/tap/sweetmx
```

The full name `sagmans/tap/sweetmx` tells Homebrew to add this tap and to
trust this cask. You do not need `brew tap` first.

To update, run `brew upgrade --cask sweetmx`.

## Uninstall

```bash
brew uninstall --cask sweetmx
```

This removes the app and keeps its data (clips, recent apps, preferences).
To remove the data too, run `brew uninstall --zap --cask sweetmx`.

## How the casks are updated

Each app release publishes its cask to this tap from the app repository.
For SweetMX, the release step `make cask` writes `Casks/sweetmx.rb` with the
new version and the SHA-256 of the released disk image. The source of that
cask is `packaging/homebrew/sweetmx.rb.template` in the
[sweetmx repository](https://github.com/sagmans/sweetmx); a change made only
here is replaced by the next release.

## Contributing

Report a problem with a cask in the issue tracker of its app. Report a
security problem in private, as the security policy of the app says.

After cloning, run `scripts/setup-hooks` once. The hooks replace
pull-request CI; see [AGENTS.md](AGENTS.md).

## License

MIT. See [LICENSE](LICENSE). The apps have their own licenses.
