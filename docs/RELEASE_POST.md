# Omni 1.0 — release post (EN / RU)

## English

**Omni 1.0 — local dictation, clipboard history & screenshot editor for macOS**

Omni is a lightweight menu-bar app for macOS 15+ that combines three everyday tools in one place:

- **Voice dictation** with on-device recognition (transcribe.cpp + GGUF models), global hotkey (toggle or push-to-talk), live preview, auto-paste, brand glossary, auto punctuation and optional system-audio muting.
- **Clipboard history** with search (including OCR text from copied images), quick picker, pinning, text editing and image previews.
- **Screenshot capture & editor** with annotations, blur/redact, crop, rotate, OCR text selection, pin-above-windows and OCR search across saved screenshots.
- Menu-bar popover + right-click context menu, command palette, Russian/English UI, and a setup wizard that checks permissions and downloads models in-app.

Everything runs locally — no telemetry, no cloud API keys. Models (GigaAM-v4, GigaAM Multilingual-v2, Parakeet Ultra, Whisper, Qwen3-ASR, Canary) are downloaded from Hugging Face when you choose them.

**Requirements:** macOS 15+, Apple Silicon (arm64).

**Install:** download `Omni.zip` / `Omni.dmg` from Releases, move `Omni.app` to Applications. Builds are currently self-signed, so on first launch allow the app in **System Settings → Privacy & Security → Open Anyway** or run:

```bash
xattr -dr com.apple.quarantine /Applications/Omni.app
```

**Privacy:** [PRIVACY.md](../PRIVACY.md) · **License:** MIT · **Third-party:** [NOTICE.md](../NOTICE.md)

---

## Русский

**Omni 1.0 — локальная диктовка, история буфера и редактор скриншотов для macOS**

Omni — лёгкое menu-bar приложение для macOS 15+, объединяющее три повседневных инструмента:

- **Диктовка голосом** с локальным распознаванием (transcribe.cpp + GGUF-модели), глобальной горячей клавишей (вкл/выкл или рация), живым предпросмотром, автовставкой, словарём брендов, авто-пунктуацией и опциональным глушением звука системы.
- **История буфера** с поиском (включая OCR-текст скопированных картинок), быстрым пикером, закреплением, редактированием текста и предпросмотром изображений.
- **Скриншоты и редактор** с аннотациями, блюром/скрытием, обрезкой, поворотом, выделением текста OCR, закреплением поверх окон и OCR-поиском по сохранённым скриншотам.
- Popover в строке меню и контекстное меню по правому клику, командная палитра, русский/английский интерфейс и мастер настройки с проверкой разрешений и загрузкой моделей прямо в приложении.

Всё работает локально — без телеметрии и облачных API-ключей. Модели (GigaAM-v4, GigaAM Multilingual-v2, Parakeet Ultra, Whisper, Qwen3-ASR, Canary) скачиваются с Hugging Face по вашему выбору.

**Требования:** macOS 15+, Apple Silicon (arm64).

**Установка:** скачайте `Omni.zip` / `Omni.dmg` в Releases и перенесите `Omni.app` в Applications. Сборки пока подписаны самоподписанным сертификатом, поэтому при первом запуске разрешите приложение в **Системные настройки → Конфиденциальность и безопасность → «Всё равно открыть»** или выполните:

```bash
xattr -dr com.apple.quarantine /Applications/Omni.app
```

**Приватность:** [PRIVACY.md](../PRIVACY.md) · **Лицензия:** MIT · **Сторонние компоненты:** [NOTICE.md](../NOTICE.md)
