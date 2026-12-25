# Omni

[English](README.md) | **Русский**

[![Latest release](https://img.shields.io/github/v/release/BabyDjon95/Omni)](https://github.com/BabyDjon95/Omni/releases/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Platform: macOS 15+](https://img.shields.io/badge/Platform-macOS%2015%2B-black.svg)](#требования)
[![Downloads](https://img.shields.io/github/downloads/BabyDjon95/Omni/total)](https://github.com/BabyDjon95/Omni/releases)

[![Download for macOS](https://img.shields.io/badge/Скачать%20для%20macOS-DMG%20%C2%B7%20ZIP-brightgreen?style=for-the-badge)](https://github.com/BabyDjon95/Omni/releases/latest)

Omni — лёгкое menu-bar приложение для macOS, которое объединяет **диктовку голосом**, **историю буфера обмена** и **редактор скриншотов**. Распознавание речи работает локально, приватность — на первом месте.

![Презентация Omni](docs/presentation/slides/ru/01-title.svg)

![Мастер настройки Omni](docs/screenshots/onboarding-ru.png)

## Возможности

### Диктовка
- Глобальная горячая клавиша: режим «вкл/выкл» или рация (одна клавиша или сочетание, например `Правый ⌘`).
- Локальное распознавание через [transcribe.cpp](https://github.com/handy-computer/transcribe.cpp) (GGUF + Metal) — без облачных API-ключей.
- Встроенный каталог моделей (скачивание прямо в приложении с Hugging Face, при ошибке — зеркало `hf-mirror.com`):
  - **GigaAM-v4 E2E RNN-T** — 255 МБ, рекомендуется для русского + английского
  - **GigaAM Multilingual-v2** — 828 МБ, точнее пунктуация, 21 язык
  - **Parakeet Ultra** — 740 МБ, самая быстрая на Apple Silicon
  - Whisper Large v3 Turbo, Whisper Small, Qwen3-ASR 0.6B, Canary 1B v2
- Живой предпросмотр текста во время речи, автовставка в активное поле (Accessibility API или синтез `⌘V` в терминалах).
- Словарь брендов и терминов с fuzzy-коррекцией, авто-пунктуация, история диктовок.
- Опциональное глушение звука системы на время диктовки.

### История буфера
- Автоматический мониторинг буфера: пауза, закрепление, очистка, поиск.
- Редактирование текста и предпросмотр изображений; OCR-текст скопированных картинок индексируется и ищется.
- Быстрый пикер (`⌘⇧V` по умолчанию) и быстрая вставка.

### Скриншоты и редактор
- Захват области и всего экрана — в буфер или в редактор.
- Редактор: стрелка, линия, рамка, эллипс, текст, карандаш, маркер, блюр, скрытие, нумерованные шаги, обрезка, поворот на 90°, цвет/плотность заливки, пипетка, выделение текста OCR, копирование/сохранение, закрепление поверх окон.
- Настраиваемая папка сохранения и OCR-поиск по сохранённым скриншотам.

### Всё вместе
- Popover в строке меню и контекстное меню по правому клику.
- Командная палитра с поиском по действиям, буферу, диктовкам и скриншотам.
- Русский и английский интерфейс (переключается на лету в настройках и в мастере настройки).
- Мастер настройки: проверка разрешений, загрузка модели, горячие клавиши, тестовая диктовка.

![Настройки Omni](docs/screenshots/settings-ru.png)

## Презентация

[Открыть интерактивную презентацию](docs/presentation/index.html) (работает локально и на GitHub Pages; стрелки для переключения, переключатель EN/RU в панели). Слайды: [English](docs/presentation/slides/en/) · [Русский](docs/presentation/slides/ru/).

| | |
|---|---|
| ![Диктовка](docs/presentation/slides/ru/02-dictation.svg) | ![Буфер](docs/presentation/slides/ru/03-clipboard.svg) |
| ![Скриншоты](docs/presentation/slides/ru/04-screenshots.svg) | ![Меню-бар и палитра](docs/presentation/slides/ru/05-everywhere.svg) |
| ![Приватность](docs/presentation/slides/ru/06-privacy.svg) | ![Установка](docs/presentation/slides/ru/07-get-started.svg) |

## Требования

- **macOS 15.0 (Sequoia) или новее**
- **Apple Silicon (arm64)** — текущие сборки только arm64; фреймворк локального распознавания универсальный.
- Разрешения (запрашиваются в мастере):
  - **Микрофон** — запись голоса
  - **Универсальный доступ** — автовставка в активное поле и чтение контекста
  - **Запись экрана** — скриншоты
  - **Распознавание речи** — только для системного распознавателя Apple (если локальная модель не выбрана)
- Интернет нужен только для скачивания моделей и (если настроено) проверки обновлений.

## Установка

### GitHub Releases

1. Скачайте `Omni.zip` (или `Omni.dmg`) со страницы [Releases](../../releases) и перенесите `Omni.app` в `/Applications` (или `~/Applications`).
2. Первый запуск на другом Mac: сборки пока подписаны самоподписанным сертификатом (без Apple Developer ID и нотаризации), поэтому Gatekeeper покажет предупреждение. Разрешите запуск в **Системные настройки → Конфиденциальность и безопасность → «Всё равно открыть»** или снимите карантин:

   ```bash
   xattr -dr com.apple.quarantine /Applications/Omni.app
   ```

3. Пройдите мастер настройки: разрешения, загрузка модели речи, горячие клавиши и проверка диктовки.

> Подпись Developer ID и нотаризацию можно включить позже через `scripts/release.sh` (нужно членство в Apple Developer Program). Подробности — в [docs/RELEASE.md](docs/RELEASE.md).

### Сборка из исходников

Нужны Xcode Command Line Tools (Swift 6) и macOS 15+.

```bash
cd Omni
swift build -c release          # собрать бинарники
./build.sh                      # собрать build/Omni.app (+ виджет + фреймворки)
NO_OPEN=1 INSTALL=1 ./build.sh  # установить в ~/Applications/Omni.app
./scripts/test.sh               # запустить юнит-тесты
```

`build.sh` подписывает приложение локальным самоподписанным сертификатом `Omni Dev`, если он есть (`~/Library/Keychains/omni-dev.keychain-db`), иначе откатывается на ad-hoc подпись. Bundle ID — `com.omni.app`, виджет — `com.omni.app.widget`.

## Приватность

Всё работает локально: аудио, содержимое буфера и скриншоты не покидают ваш Mac. Подробнее — в [PRIVACY.md](PRIVACY.md).

## Сторонние компоненты

Sparkle, transcribe.cpp и модели распознавания распространяются по своим лицензиям. См. [NOTICE.md](NOTICE.md).

## Участие

Issues и pull requests приветствуются. Нашли ошибку или есть идея? [Создайте issue](https://github.com/BabyDjon95/Omni/issues/new/choose) или начните [обсуждение](https://github.com/BabyDjon95/Omni/discussions). См. [CONTRIBUTING.md](CONTRIBUTING.md) и [SECURITY.md](SECURITY.md).

## Поддержать автора

Если Omni вам пригодился, можно отблагодарить автора донатом в крипте:

**USDT — сеть TRON (TRC20)**

```
TYxqG3D8a9diVj7omjuUaqahC6MgP3Pr6Q
```

> [!IMPORTANT]
> Отправляйте только **USDT в сети TRON (TRC20)**. Донат добровольный и невозвратный. Спасибо!

## Лицензия

[MIT](LICENSE) © 2026 Omni contributors
