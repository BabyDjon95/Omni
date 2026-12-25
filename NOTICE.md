# Third-party components / Сторонние компоненты

Omni includes or downloads the following third-party components. Their licenses apply in addition to Omni's MIT license.

## Frameworks and libraries

| Component | License | Source |
|---|---|---|
| Sparkle | MIT | https://github.com/sparkle-project/Sparkle |
| transcribe.cpp / CTranscribe.xcframework | MIT | https://github.com/handy-computer/transcribe.cpp |

## Speech models

Models are **not bundled** with the repository or the app; they are downloaded at runtime from Hugging Face (`handy-computer/*` repositories) with an optional `hf-mirror.com` fallback. License information as listed in `ModelCatalog`:

| Model | License | Repository |
|---|---|---|
| GigaAM-v4 E2E RNN-T | MIT | `handy-computer/gigaam-v4-e2e-rnnt-gguf` |
| GigaAM Multilingual-v2 | MIT | `handy-computer/gigaam-multilingual-v2-e2e-rnnt-gguf` |
| Parakeet Ultra | CC-BY-4.0 | `handy-computer/parakeet-ultra-gguf` |
| Whisper Large v3 Turbo | MIT | `handy-computer/whisper-large-v3-turbo-gguf` |
| Whisper Small | MIT | `handy-computer/whisper-small-gguf` |
| Qwen3-ASR 0.6B | Apache-2.0 | `handy-computer/Qwen3-ASR-0.6B-gguf` |
| Canary 1B v2 | CC-BY-4.0 | `handy-computer/canary-1b-v2-gguf` |

Always check the upstream repositories for the current license text and attribution requirements before redistributing models.

## Apple frameworks

Omni uses Apple system frameworks (SwiftUI, AppKit, AVFoundation, Speech, ScreenCaptureKit, Vision, CoreAudio, WidgetKit, Accessibility). They are subject to Apple's SDK agreements and are not distributed with this repository.
