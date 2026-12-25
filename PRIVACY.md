# Privacy Policy / Политика конфиденциальности

**English** · [Русский](#русский)

## English

Omni is designed to work entirely on your Mac. It does not include analytics, telemetry, advertising SDKs, or crash reporting.

### What Omni processes
- **Microphone audio** — recorded only while you are dictating. With a local model selected, audio is transcribed on-device via `transcribe.cpp` and is not uploaded anywhere. If no local model is selected, Apple's `SFSpeechRecognizer` may be used according to Apple's own privacy terms.
- **Clipboard history** — stored locally in `UserDefaults` (`com.omni.app`). Text and images are kept on your Mac; copied images are OCR-processed locally using Apple Vision.
- **Dictation history and glossary** — stored locally in `UserDefaults` (`com.omni.app`).
- **Screenshots** — saved only to the folder you choose (default: `~/Desktop`). OCR text from saved screenshots is indexed locally in `~/Library/Application Support/Omni/screenshot-index.json`.
- **Accessibility** — used only to read the focused text field context and to paste dictated text into the active field.
- **Speech recognition** — permission is requested only when the Apple recognizer is used.

### Network access
- Downloading speech models from Hugging Face (`huggingface.co`) or its mirror (`hf-mirror.com`), only when you start a download in the app.
- Checking for app updates via Sparkle, only if a release build is configured with an update feed (`SUFeedURL`).

No audio, clipboard data, screenshots, or transcripts are sent to the developer or any third party.

### Removing your data
Delete the app and, optionally:
- `~/Library/Application Support/Omni` — downloaded models and screenshot OCR index
- `defaults delete com.omni.app` — settings, clipboard history, dictation history, glossary
- screenshots saved in your chosen folder

## Русский

Omni работает полностью на вашем Mac. В приложении нет аналитики, телеметрии, рекламных SDK и отправки crash-отчётов.

### Какие данные обрабатывает Omni
- **Аудио с микрофона** — записывается только во время диктовки. Если выбрана локальная модель, распознавание идёт на устройстве через `transcribe.cpp`, аудио никуда не отправляется. Если локальная модель не выбрана, может использоваться системный `SFSpeechRecognizer` Apple — по условиям Apple.
- **История буфера** — хранится локально в `UserDefaults` (`com.omni.app`). Текст и изображения остаются на вашем Mac; OCR скопированных картинок выполняется локально через Apple Vision.
- **История диктовок и словарь** — хранятся локально в `UserDefaults` (`com.omni.app`).
- **Скриншоты** — сохраняются только в выбранную вами папку (по умолчанию `~/Desktop`). OCR-текст сохранённых скриншотов индексируется локально в `~/Library/Application Support/Omni/screenshot-index.json`.
- **Универсальный доступ** — используется только для чтения контекста активного поля и вставки текста в активное поле.
- **Распознавание речи** — разрешение запрашивается только при использовании системного распознавателя Apple.

### Сетевые запросы
- Скачивание моделей речи с Hugging Face (`huggingface.co`) или зеркала (`hf-mirror.com`) — только когда вы запускаете загрузку в приложении.
- Проверка обновлений через Sparkle — только если release-сборка настроена на feed обновлений (`SUFeedURL`).

Аудио, данные буфера, скриншоты и расшифровки не отправляются разработчику и третьим лицам.

### Как удалить данные
Удалите приложение и при желании:
- `~/Library/Application Support/Omni` — скачанные модели и индекс OCR скриншотов
- `defaults delete com.omni.app` — настройки, история буфера, история диктовок, словарь
- скриншоты в выбранной вами папке
