# Contributing to Omni

Thanks for your interest! Issues and pull requests are welcome.

## Development setup

Requirements: macOS 15+, Swift 6 (Xcode or Xcode Command Line Tools).

```bash
swift build          # debug build
./scripts/test.sh    # unit tests (Swift Testing)
./build.sh           # release app bundle in build/Omni.app
```

## Guidelines

- Keep changes focused and describe the user-visible effect in the PR.
- Run `swift build` and `./scripts/test.sh` before opening a PR.
- **Localization:** UI strings use Russian text as keys via `L("...")` / `LF("...")` / `LDate(...)` (see `Sources/Omni/Services/Localization.swift`). When adding a string, wrap it and add the English translation to the `en` dictionary; avoid hard-coded Cyrillic UI strings.
- **Privacy:** do not add telemetry, analytics, or network calls that send user data. Network access is only for model downloads and optional Sparkle updates.
- **Secrets:** never commit certificates, keychain passwords, API keys, or personal paths. Local signing uses `Omni Dev`; release signing uses environment variables (`scripts/release.sh`).
- **Models:** model metadata lives in `Sources/Omni/Services/ModelCatalog.swift`; include license and checksum for any new model.

## Feedback, bugs and ideas

- **Bug reports** and **feature requests** — use the issue templates on [GitHub Issues](https://github.com/BabyDjon95/Omni/issues/new/choose) (or the “Report a bug” / “Suggest an idea” buttons in Omni → Settings → Support).
- **Questions and general discussion** — [GitHub Discussions](https://github.com/BabyDjon95/Omni/discussions).

Please include:
- macOS version and Mac model (Apple Silicon / Intel)
- steps to reproduce
- expected vs actual behavior
- relevant logs/screenshots if possible (avoid sharing private clipboard/screenshot content)
