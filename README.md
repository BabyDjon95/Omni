# Omni

**English** | [Русский](README.ru.md)

[![Latest release](https://img.shields.io/github/v/release/BabyDjon95/Omni)](https://github.com/BabyDjon95/Omni/releases/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Platform: macOS 15+](https://img.shields.io/badge/Platform-macOS%2015%2B-black.svg)](#requirements)
[![Downloads](https://img.shields.io/github/downloads/BabyDjon95/Omni/total)](https://github.com/BabyDjon95/Omni/releases)

[![Download for macOS](https://img.shields.io/badge/Download%20for%20macOS-DMG%20%C2%B7%20ZIP-brightgreen?style=for-the-badge)](https://github.com/BabyDjon95/Omni/releases/latest)

Omni is a lightweight macOS menu-bar app that brings **voice dictation**, **clipboard history**, and a **screenshot editor** together — with on-device speech recognition and a privacy-first design.

![Omni presentation](docs/presentation/slides/en/01-title.svg)

![Omni setup wizard](docs/screenshots/onboarding-en.png)

## Features

### Voice dictation
- Global hotkey: toggle mode or push-to-talk (single key or key combination, e.g. `Right ⌘`).
- Local speech recognition via [transcribe.cpp](https://github.com/handy-computer/transcribe.cpp) (GGUF + Metal) — no cloud API keys.
- Built-in model catalog (download in-app from Hugging Face, with an `hf-mirror.com` fallback):
  - **GigaAM-v4 E2E RNN-T** — 255 MB, recommended for Russian + English
  - **GigaAM Multilingual-v2** — 828 MB, more accurate punctuation, 21 languages
  - **Parakeet Ultra** — 740 MB, fastest on Apple Silicon
  - Whisper Large v3 Turbo, Whisper Small, Qwen3-ASR 0.6B, Canary 1B v2
- Live partial transcript while speaking, auto-paste into the active field (Accessibility API or synthesized `⌘V` in terminals).
- Brand/term glossary with fuzzy correction, auto punctuation, dictation history.
- Optional mute of system audio while dictating.

### Clipboard history
- Automatic clipboard monitoring with pause, pin, clear, and search.
- Text editing and image previews; OCR text is extracted from copied images and is searchable.
- Quick picker overlay (`⌘⇧V` by default) and quick paste.

### Screenshots & editor
- Area capture and full-screen capture, to clipboard or to the editor.
- Editor with arrow, line, rectangle, ellipse, text, pencil, highlighter, blur, redact, numbered steps, crop, rotate 90°, fill color/opacity, eyedropper, OCR text selection, copy/save, and pin-above-windows.
- Configurable save folder and OCR search across saved screenshots.

### Everywhere
- Menu-bar popover and right-click context menu.
- Command palette with fuzzy search over actions, clipboard, dictations and screenshots.
- Russian and English UI (switchable live in Settings or in the setup wizard).
- Onboarding wizard with permission checks, model download, hotkey setup and dictation test.

![Omni settings](docs/screenshots/settings-en.png)

## Presentation

[Open the interactive slide deck](docs/presentation/index.html) (works locally or via GitHub Pages; arrow keys to navigate, EN/RU toggle in the toolbar). Slides: [English](docs/presentation/slides/en/) · [Русский](docs/presentation/slides/ru/).

| | |
|---|---|
| ![Dictation](docs/presentation/slides/en/02-dictation.svg) | ![Clipboard](docs/presentation/slides/en/03-clipboard.svg) |
| ![Screenshots](docs/presentation/slides/en/04-screenshots.svg) | ![Menu bar and palette](docs/presentation/slides/en/05-everywhere.svg) |
| ![Privacy](docs/presentation/slides/en/06-privacy.svg) | ![Get started](docs/presentation/slides/en/07-get-started.svg) |

## Requirements

- **macOS 15.0 (Sequoia) or later**
- **Apple Silicon (arm64)** — current builds are arm64-only; the local transcription framework is universal.
- Permissions (requested during onboarding):
  - **Microphone** — voice recording
  - **Accessibility** — auto-paste into the active field and context reading
  - **Screen Recording** — screenshots
  - **Speech Recognition** — only when using Apple's system recognizer (no local model selected)
- Internet access is used only for downloading models and (if configured) checking for app updates.

## Installation

### GitHub Releases

1. Download `Omni.zip` (or `Omni.dmg`) from the [Releases](../../releases) page and move `Omni.app` to `/Applications` (or `~/Applications`).
2. First launch on another Mac: builds are currently self-signed (no Apple Developer ID / notarization), so macOS Gatekeeper will warn you. Allow it in **System Settings → Privacy & Security → “Open Anyway”**, or remove the quarantine flag:

   ```bash
   xattr -dr com.apple.quarantine /Applications/Omni.app
   ```

3. Complete the setup wizard: grant permissions, download a speech model, set hotkeys and test dictation.

> Developer ID signing and notarization can be enabled later via `scripts/release.sh` (requires an Apple Developer Program membership). See [docs/RELEASE.md](docs/RELEASE.md).

### Build from source

Requires Xcode Command Line Tools (Swift 6) and macOS 15+.

```bash
cd Omni
swift build -c release          # build binaries
./build.sh                      # assemble build/Omni.app (+ widget + frameworks)
NO_OPEN=1 INSTALL=1 ./build.sh  # install to ~/Applications/Omni.app
./scripts/test.sh               # run unit tests
```

`build.sh` signs the app with a local self-signed `Omni Dev` certificate if present (`~/Library/Keychains/omni-dev.keychain-db`), otherwise falls back to ad-hoc signing. The bundle identifier is `com.omni.app`; the widget is `com.omni.app.widget`.

## Privacy

Everything runs locally: audio, clipboard contents and screenshots never leave your Mac. See [PRIVACY.md](PRIVACY.md) for details.

## Third-party components

Sparkle, transcribe.cpp, and the speech models are covered by their own licenses. See [NOTICE.md](NOTICE.md).

## Contributing

Issues and pull requests are welcome. Found a bug or have an idea? [Open an issue](https://github.com/BabyDjon95/Omni/issues/new/choose) or start a [discussion](https://github.com/BabyDjon95/Omni/discussions). See [CONTRIBUTING.md](CONTRIBUTING.md) and [SECURITY.md](SECURITY.md).

## Support

If Omni saves you time, you can thank the author with a crypto donation:

**USDT — TRON (TRC20)**

```
TYxqG3D8a9diVj7omjuUaqahC6MgP3Pr6Q
```

> [!IMPORTANT]
> Send only **USDT on the TRON (TRC20)** network. Donations are voluntary and non-refundable. Thank you!

## License

[MIT](LICENSE) © 2026 Omni contributors
