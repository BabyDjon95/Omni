#!/usr/bin/env python3
"""Generate Omni presentation slides (SVG, EN/RU) and social preview.

Usage: python3 scripts/make_slides.py
Outputs:
  docs/presentation/slides/en/*.svg
  docs/presentation/slides/ru/*.svg
  docs/social-preview.svg
"""
from __future__ import annotations

import html
import pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT_EN = ROOT / "docs/presentation/slides/en"
OUT_RU = ROOT / "docs/presentation/slides/ru"
W, H = 1600, 900

BG1, BG2 = "#0A0B0D", "#15171B"
PANEL, PANEL2 = "#121418", "#1A1D22"
BORDER, BORDER2 = "#2A2D33", "#353941"
TEXT, MUTED, FAINT = "#F4F4F5", "#A6AAB2", "#70757E"
ACCENT, INK = "#F4F4F5", "#0B0C0E"

FONT = "-apple-system, 'SF Pro Display', 'Helvetica Neue', Arial, sans-serif"
MONO = "'SF Mono', Menlo, Monaco, 'Courier New', monospace"


def esc(s: str) -> str:
    return html.escape(s, quote=True)


def defs() -> str:
    return f"""<defs>
  <linearGradient id="bg" x1="0" y1="0" x2="1" y2="1">
    <stop offset="0" stop-color="{BG1}"/>
    <stop offset="1" stop-color="{BG2}"/>
  </linearGradient>
  <radialGradient id="halo" cx="0.78" cy="0.12" r="0.8">
    <stop offset="0" stop-color="#FFFFFF" stop-opacity="0.07"/>
    <stop offset="1" stop-color="#FFFFFF" stop-opacity="0"/>
  </radialGradient>
  <linearGradient id="mark" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="#FFFFFF"/>
    <stop offset="1" stop-color="#9FA4AD"/>
  </linearGradient>
</defs>"""


def text(x: float, y: float, s: str, size: int = 22, weight: int = 400,
         fill: str = TEXT, anchor: str = "start", family: str = FONT,
         opacity: float = 1.0, spacing: float | None = None) -> str:
    extra = f' letter-spacing="{spacing}"' if spacing is not None else ""
    op = f' opacity="{opacity}"' if opacity != 1.0 else ""
    return (f'<text x="{x}" y="{y}" font-family="{family}" font-size="{size}" '
            f'font-weight="{weight}" fill="{fill}" text-anchor="{anchor}"{extra}{op}>'
            f'{esc(s)}</text>')


def rect(x: float, y: float, w: float, h: float, r: float = 16,
         fill: str = PANEL, stroke: str | None = BORDER, sw: float = 1.0) -> str:
    st = f' stroke="{stroke}" stroke-width="{sw}"' if stroke else ""
    return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="{fill}"{st}/>'


def line(x1: float, y1: float, x2: float, y2: float, color: str = BORDER, sw: float = 1.0) -> str:
    return f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="{color}" stroke-width="{sw}"/>'


def circle(cx: float, cy: float, r: float, fill: str = ACCENT, stroke: str | None = None,
           sw: float = 1.0) -> str:
    st = f' stroke="{stroke}" stroke-width="{sw}"' if stroke else ""
    return f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="{fill}"{st}/>'


def brand(x: float, y: float, w: float = 44, h: float = 74, sw: float = 5) -> str:
    return (f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{w/2}" '
            f'fill="none" stroke="url(#mark)" stroke-width="{sw}"/>')


def chip(x: float, y: float, label: str, filled: bool = False, size: int = 17) -> tuple[str, float]:
    # approximate width from character count
    w = max(70, 24 + len(label) * size * 0.56)
    fill = ACCENT if filled else PANEL2
    fg = INK if filled else MUTED
    st = "none" if filled else BORDER2
    s = rect(x, y, w, 38, 19, fill, st, 1) + text(x + w / 2, y + 25, label, size, 500, fg, "middle")
    return s, w


def frame(num: int, lang: str, title_note: str = "") -> str:
    return (
        line(110, 828, 1490, 828, BORDER, 1)
        + text(110, 862, "github.com/BabyDjon95/Omni", 16, 500, FAINT, family=MONO)
    )


def top_brand(lang: str) -> str:
    return brand(110, 74, 26, 44, 3) + text(150, 108, "Omni", 30, 600, TEXT)


def wrap() -> str:
    return f'<rect width="{W}" height="{H}" fill="url(#bg)"/>' \
           f'<rect width="{W}" height="{H}" fill="url(#halo)"/>'


def slide_document(body: str) -> str:
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" '
            f'viewBox="0 0 {W} {H}" role="img">\n{defs()}\n{wrap()}\n{body}\n</svg>\n')


def wave(x: float, y: float, w: float, h: float, n: int = 42, active: bool = True) -> str:
    out = []
    step = w / n
    for i in range(n):
        t = i / max(1, n - 1)
        v = (0.25 + 0.75 * abs((t * 3.1) % 1 - 0.5) * 2) if active else 0.22
        bh = max(5, h * min(1.0, v))
        col = TEXT if active else BORDER2
        out.append(f'<rect x="{x + i * step:.1f}" y="{y + (h - bh) / 2:.1f}" '
                   f'width="{max(3, step * 0.45):.1f}" height="{bh:.1f}" rx="2" fill="{col}"/>')
    return "".join(out)


def bullet_list(x: float, y: float, items: list[tuple[str, str]], width: float = 560,
                gap: int = 86) -> str:
    out = []
    for i, (title, desc) in enumerate(items):
        yy = y + i * gap
        out.append(circle(x + 6, yy + 4, 4, ACCENT))
        out.append(text(x + 26, yy + 10, title, 25, 600, TEXT))
        out.append(text(x + 26, yy + 42, desc, 18, 400, MUTED))
        if i < len(items) - 1:
            out.append(line(x, yy + 62, x + width, yy + 62, BORDER, 1))
    return "".join(out)


CONTENT = {
    "en": {
        "tagline": ["Voice, clipboard and screenshots", "in one place."],
        "subtitle": ["A local-first macOS menu-bar app for dictation,", "clipboard history and screenshot annotation."],
        "chips": ["macOS 15+", "Apple Silicon", "RU / EN", "Local-first", "MIT"],
        "mock_tabs": ["Dictation", "Clipboard", "Screenshot"],
        "mock_hotkey": "Right ⌘",
        "mock_ondevice": "On-device",
        "mock_autopaste": "Auto-paste",
        "dictation_title": "Speak. It types.",
        "dictation_sub": "On-device dictation with a global hotkey and live preview.",
        "hotkey": "Right ⌘",
        "hotkey_caption": "Press to start, press again to stop",
        "mode_chips": ["Toggle", "Push-to-talk"],
        "dictation_bullets": [
            ("Local recognition", "transcribe.cpp + Metal, no cloud API keys"),
            ("Live preview", "Text appears while you speak"),
            ("Auto-paste", "Inserts into the active field, including terminals"),
            ("Glossary and punctuation", "Brand terms, auto punctuation, fuzzy correction"),
        ],
        "models_line": "Models: GigaAM-v4 · GigaAM Multilingual-v2 · Parakeet Ultra · Whisper · Qwen3-ASR · Canary",
        "clipboard_title": "Everything you copied, searchable.",
        "clipboard_sub": "History, OCR search and a quick picker.",
        "clip_search": "Search clipboard and image text",
        "clip_rows": [
            ("Ship Omni 1.0 on Friday", "14:32"),
            ("github.com/BabyDjon95/Omni", "14:18"),
            ("Image 1440×900 · OCR: Quarterly report", "13:54"),
            ("remind me to call Alex", "13:20"),
        ],
        "clipboard_bullets": [
            ("Clipboard history", "Pause, pin, clear and search"),
            ("OCR search", "Find text inside copied images"),
            ("Quick picker", "⌘⇧V to pick and paste"),
            ("Edit and preview", "Edit text inline, preview images"),
        ],
        "shot_title": "Capture. Mark up. Extract text.",
        "shot_sub": "Area and full-screen capture with a full annotation editor.",
        "shot_tools": ["Arrow", "Line", "Rect", "Text", "Blur", "Step", "Crop", "OCR"],
        "shot_status": "1440 × 900 · 3 annotations",
        "shot_bullets": [
            ("Annotations", "Arrow, line, rectangle, ellipse, text, pencil, highlighter"),
            ("Blur and redact", "Pixelate or black out sensitive areas"),
            ("Crop and rotate", "Crop, rotate 90°, eyedropper"),
            ("OCR and pin", "Copy text blocks, pin above windows"),
            ("Search saved shots", "Index OCR text in your save folder"),
        ],
        "everywhere_title": "One hotkey away.",
        "everywhere_sub": "Menu bar popover, right-click menu and command palette.",
        "popover_start": "Start dictation",
        "popover_sub": "Voice to text in any app",
        "popover_quick": ["Area", "Full screen", "Clipboard", "Palette"],
        "popover_footer": ["Window", "Settings", "Setup"],
        "everywhere_bullets": [
            ("Menu bar popover", "Dictation, screenshots, clipboard and palette"),
            ("Right-click menu", "Quick actions from the menu bar icon"),
            ("Command palette", "Search actions, clipboard, dictations and screenshots"),
            ("Flexible hotkeys", "Single key or combination, toggle or push-to-talk"),
        ],
        "privacy_title": "Local by design.",
        "privacy_sub": "Your voice, clipboard and screenshots stay on this Mac.",
        "diagram": [
            ("Microphone", "only while recording"),
            ("Local model", "transcribe.cpp + Metal"),
            ("Text in active field", "via Accessibility"),
            ("Clipboard and screenshots", "stored on this Mac"),
        ],
        "privacy_note": "No cloud API keys · no telemetry",
        "local_only": "Local only",
        "privacy_bullets": [
            ("No telemetry", "No analytics, ads or crash reporting"),
            ("Network only when needed", "Model downloads from Hugging Face, optional updates"),
            ("Open models", "GigaAM, Whisper, Parakeet, Qwen3-ASR, Canary"),
            ("Open source", "MIT license, audit the code"),
        ],
        "start_title": "Install in a minute.",
        "start_sub": "Download a release or build from source.",
        "steps": [
            "Download Omni.zip or Omni.dmg from Releases",
            "Move Omni.app to Applications",
            "Allow the app in Privacy & Security if Gatekeeper warns",
            "Grant permissions, pick a model, dictate",
        ],
        "terminal_title": "Build from source",
        "terminal_lines": [
            "git clone git@github.com:BabyDjon95/Omni.git",
            "cd Omni",
            "./build.sh",
            "NO_OPEN=1 INSTALL=1 ./build.sh",
        ],
        "start_links": "README.md · PRIVACY.md · NOTICE.md",
    },
    "ru": {
        "tagline": ["Голос, буфер и скриншоты", "в одном месте."],
        "subtitle": ["Локальное menu-bar приложение для macOS: диктовка,", "история буфера и редактор скриншотов."],
        "chips": ["macOS 15+", "Apple Silicon", "RU / EN", "Локально", "MIT"],
        "mock_tabs": ["Диктовка", "Буфер", "Скриншот"],
        "mock_hotkey": "Правый ⌘",
        "mock_ondevice": "На устройстве",
        "mock_autopaste": "Автовставка",
        "dictation_title": "Говорите. Omni печатает.",
        "dictation_sub": "Локальная диктовка по горячей клавише с живым предпросмотром.",
        "hotkey": "Правый ⌘",
        "hotkey_caption": "Нажмите для старта, ещё раз — стоп",
        "mode_chips": ["Вкл/выкл", "Рация"],
        "dictation_bullets": [
            ("Локальное распознавание", "transcribe.cpp + Metal, без облачных API-ключей"),
            ("Живой предпросмотр", "Текст появляется прямо во время речи"),
            ("Автовставка", "Вставляет в активное поле, включая терминалы"),
            ("Словарь и пунктуация", "Бренды и термины, авто-пунктуация, fuzzy-коррекция"),
        ],
        "models_line": "Модели: GigaAM-v4 · GigaAM Multilingual-v2 · Parakeet Ultra · Whisper · Qwen3-ASR · Canary",
        "clipboard_title": "Всё скопированное под рукой.",
        "clipboard_sub": "История, OCR-поиск и быстрый пикер.",
        "clip_search": "Поиск по буферу и тексту фото",
        "clip_rows": [
            ("Выпустить Omni 1.0 в пятницу", "14:32"),
            ("github.com/BabyDjon95/Omni", "14:18"),
            ("Фото 1440×900 · OCR: Квартальный отчёт", "13:54"),
            ("напомнить позвонить Алексу", "13:20"),
        ],
        "clipboard_bullets": [
            ("История буфера", "Пауза, закрепление, очистка и поиск"),
            ("OCR-поиск", "Поиск текста внутри скопированных картинок"),
            ("Быстрый пикер", "⌘⇧V — выбрать и вставить"),
            ("Редактирование и предпросмотр", "Редактируйте текст, смотрите изображения"),
        ],
        "shot_title": "Снимите. Разметьте. Извлеките текст.",
        "shot_sub": "Захват области и экрана с полноценным редактором.",
        "shot_tools": ["Стрелка", "Линия", "Рамка", "Текст", "Блюр", "Шаг", "Обрезка", "OCR"],
        "shot_status": "1440 × 900 · 3 аннотации",
        "shot_bullets": [
            ("Аннотации", "Стрелка, линия, рамка, эллипс, текст, карандаш, маркер"),
            ("Блюр и скрытие", "Пикселизация или чёрная заливка"),
            ("Обрезка и поворот", "Обрезка, поворот на 90°, пипетка"),
            ("OCR и закрепление", "Копирование текстовых блоков, закрепление поверх окон"),
            ("Поиск по сохранённым", "Индексация OCR-текста в папке сохранения"),
        ],
        "everywhere_title": "Всё под одной горячей клавишей.",
        "everywhere_sub": "Popover в меню-баре, контекстное меню и командная палитра.",
        "popover_start": "Начать диктовку",
        "popover_sub": "Голос в текст в любом приложении",
        "popover_quick": ["Область", "Весь экран", "Буфер", "Палитра"],
        "popover_footer": ["Окно", "Настройки", "Мастер"],
        "everywhere_bullets": [
            ("Popover в меню-баре", "Диктовка, скриншоты, буфер и палитра"),
            ("Контекстное меню", "Быстрые действия по правому клику"),
            ("Командная палитра", "Поиск действий, буфера, диктовок и скриншотов"),
            ("Гибкие горячие клавиши", "Одна клавиша или сочетание, вкл/выкл или рация"),
        ],
        "privacy_title": "Локально по умолчанию.",
        "privacy_sub": "Ваш голос, буфер и скриншоты остаются на этом Mac.",
        "diagram": [
            ("Микрофон", "только во время записи"),
            ("Локальная модель", "transcribe.cpp + Metal"),
            ("Текст в активном поле", "через Accessibility"),
            ("Буфер и скриншоты", "хранятся на этом Mac"),
        ],
        "privacy_note": "Без облачных API-ключей · без телеметрии",
        "local_only": "Локально",
        "privacy_bullets": [
            ("Без телеметрии", "Без аналитики, рекламы и crash-отчётов"),
            ("Сеть только по необходимости", "Загрузка моделей с Hugging Face, опциональные обновления"),
            ("Открытые модели", "GigaAM, Whisper, Parakeet, Qwen3-ASR, Canary"),
            ("Открытый код", "Лицензия MIT, код можно проверить"),
        ],
        "start_title": "Установка за минуту.",
        "start_sub": "Скачайте релиз или соберите из исходников.",
        "steps": [
            "Скачайте Omni.zip или Omni.dmg из Releases",
            "Перенесите Omni.app в Applications",
            "Разрешите приложение в «Конфиденциальность и безопасность», если Gatekeeper предупредит",
            "Выдайте разрешения, выберите модель, диктуйте",
        ],
        "terminal_title": "Сборка из исходников",
        "terminal_lines": [
            "git clone git@github.com:BabyDjon95/Omni.git",
            "cd Omni",
            "./build.sh",
            "NO_OPEN=1 INSTALL=1 ./build.sh",
        ],
        "start_links": "README.md · PRIVACY.md · NOTICE.md",
    },
}


def slide_title(lang: str) -> str:
    c = CONTENT[lang]
    b = [top_brand(lang), text(1490, 108, "01 / 07", 16, 500, FAINT, "end", MONO)]
    b.append(brand(110, 186, 58, 96, 6))
    b.append(text(196, 270, "Omni", 96, 300, TEXT))
    b.append(text(110, 366, c["tagline"][0], 46, 600, TEXT))
    b.append(text(110, 424, c["tagline"][1], 46, 600, TEXT))
    b.append(text(110, 492, c["subtitle"][0], 22, 400, MUTED))
    b.append(text(110, 526, c["subtitle"][1], 22, 400, MUTED))
    cx = 110
    for i, label in enumerate(c["chips"]):
        s, w = chip(cx, 588, label, filled=(i == 0), size=16)
        b.append(s)
        cx += w + 10
    # mockup window
    b.append(rect(860, 170, 630, 560, 28, PANEL, BORDER2, 1.2))
    b.append(line(860, 238, 1490, 238, BORDER, 1))
    tx = 890
    for i, tab in enumerate(c["mock_tabs"]):
        tw = 24 + len(tab) * 9
        if i == 0:
            b.append(rect(tx, 188, tw, 34, 17, ACCENT, None))
            b.append(text(tx + tw / 2, 211, tab, 15, 600, INK, "middle"))
        else:
            b.append(text(tx + tw / 2, 211, tab, 15, 500, MUTED, "middle"))
        tx += tw + 14
    b.append(rect(890, 266, 570, 300, 18, "#0D0F12", BORDER, 1))
    b.append(wave(930, 350, 490, 130, 46, True))
    b.append(rect(1090, 496, 170, 46, 23, PANEL2, BORDER2, 1))
    b.append(text(1175, 524, c["mock_hotkey"], 20, 600, TEXT, "middle", MONO))
    b.append(chip(890, 606, c["mock_ondevice"], False, 16)[0])
    b.append(chip(1060, 606, c["mock_autopaste"], False, 16)[0])
    b.append(chip(1210, 606, "RU / EN", False, 16)[0])
    b.append(frame(1, lang))
    return slide_document("".join(b))


def slide_dictation(lang: str) -> str:
    c = CONTENT[lang]
    b = [top_brand(lang), text(1490, 108, "02 / 07", 16, 500, FAINT, "end", MONO)]
    b.append(text(110, 200, c["dictation_title"], 64, 600, TEXT))
    b.append(text(110, 252, c["dictation_sub"], 23, 400, MUTED))
    # left panel
    b.append(rect(110, 320, 620, 450, 24, PANEL, BORDER2, 1.2))
    b.append(rect(300, 392, 240, 76, 38, ACCENT, None))
    b.append(text(420, 441, c["hotkey"], 30, 600, INK, "middle", MONO))
    b.append(text(420, 510, c["hotkey_caption"], 18, 400, MUTED, "middle"))
    b.append(wave(170, 560, 500, 100, 40, True))
    bx = 290
    for label in c["mode_chips"]:
        s, w = chip(bx, 690, label, False, 16)
        b.append(s)
        bx += w + 12
    # right panel
    b.append(rect(780, 320, 710, 450, 24, PANEL, BORDER2, 1.2))
    b.append(bullet_list(824, 380, c["dictation_bullets"], 620, 86))
    b.append(text(110, 800, c["models_line"], 17, 400, FAINT))
    b.append(frame(2, lang))
    return slide_document("".join(b))


def slide_clipboard(lang: str) -> str:
    c = CONTENT[lang]
    b = [top_brand(lang), text(1490, 108, "03 / 07", 16, 500, FAINT, "end", MONO)]
    b.append(text(110, 200, c["clipboard_title"], 58, 600, TEXT))
    b.append(text(110, 252, c["clipboard_sub"], 23, 400, MUTED))
    # visual
    b.append(rect(110, 316, 760, 462, 24, PANEL, BORDER2, 1.2))
    b.append(rect(136, 342, 708, 52, 14, "#0D0F12", BORDER, 1))
    b.append(circle(162, 368, 6, "none", MUTED, 1.6))
    b.append(line(166, 372, 172, 378, MUTED, 1.6))
    b.append(text(188, 374, c["clip_search"], 17, 400, FAINT))
    y = 420
    for i, (row, tm) in enumerate(c["clip_rows"]):
        if i == 0:
            b.append(rect(136, y - 26, 708, 58, 12, PANEL2, BORDER, 1))
        b.append(rect(154, y - 10, 4, 30, 2, ACCENT, None))
        b.append(text(176, y + 8, row, 18, 500 if i == 0 else 400, TEXT if i == 0 else MUTED))
        b.append(text(824, y + 8, tm, 14, 400, FAINT, "end", MONO))
        if i < len(c["clip_rows"]) - 1:
            b.append(line(154, y + 30, 826, y + 30, BORDER, 1))
        y += 76
    # right bullets
    b.append(bullet_list(920, 380, c["clipboard_bullets"], 560, 92))
    b.append(frame(3, lang))
    return slide_document("".join(b))


def slide_screenshots(lang: str) -> str:
    c = CONTENT[lang]
    b = [top_brand(lang), text(1490, 108, "04 / 07", 16, 500, FAINT, "end", MONO)]
    b.append(text(110, 200, c["shot_title"], 58, 600, TEXT))
    b.append(text(110, 252, c["shot_sub"], 23, 400, MUTED))
    # editor mock
    b.append(rect(110, 316, 760, 462, 24, PANEL, BORDER2, 1.2))
    tx = 134
    for i, tool in enumerate(c["shot_tools"]):
        tw = 18 + len(tool) * 8.2
        if i == 0:
            b.append(rect(tx, 336, tw, 34, 10, ACCENT, None))
            b.append(text(tx + tw / 2, 359, tool, 14, 600, INK, "middle"))
        else:
            b.append(text(tx + tw / 2, 359, tool, 14, 500, MUTED, "middle"))
        tx += tw + 12
    b.append(line(110, 390, 870, 390, BORDER, 1))
    # fake screenshot
    b.append(rect(150, 420, 680, 290, 12, "#0D0F12", BORDER, 1))
    b.append(rect(170, 440, 640, 40, 8, PANEL2, BORDER, 1))
    b.append(text(190, 466, "Omni — Screenshot", 15, 600, MUTED))
    b.append(rect(190, 506, 280, 18, 5, BORDER2, None))
    b.append(rect(190, 538, 420, 18, 5, BORDER2, None))
    b.append(rect(190, 570, 360, 18, 5, BORDER2, None))
    b.append(rect(500, 602, 240, 44, 8, "#1A1D22", "#555A63", 1))
    b.append(rect(520, 612, 180, 24, 4, "#333740", None))
    # annotation arrow
    b.append(f'<path d="M300 654 L470 616" stroke="{ACCENT}" stroke-width="4" stroke-linecap="round"/>')
    b.append(f'<path d="M470 616 L446 608 M470 616 L458 636" stroke="{ACCENT}" stroke-width="4" stroke-linecap="round"/>')
    b.append(circle(640, 500, 20, ACCENT))
    b.append(text(640, 507, "1", 18, 700, INK, "middle"))
    # blur box
    b.append(rect(676, 548, 130, 70, 6, "none", "#FFFFFF", 1.4))
    b.append(text(741, 590, "Blur", 15, 500, TEXT, "middle"))
    b.append(text(134, 756, c["shot_status"], 15, 400, FAINT, family=MONO))
    # right bullets
    b.append(bullet_list(920, 360, c["shot_bullets"], 560, 84))
    b.append(frame(4, lang))
    return slide_document("".join(b))


def slide_everywhere(lang: str) -> str:
    c = CONTENT[lang]
    b = [top_brand(lang), text(1490, 108, "05 / 07", 16, 500, FAINT, "end", MONO)]
    b.append(text(110, 200, c["everywhere_title"], 60, 600, TEXT))
    b.append(text(110, 252, c["everywhere_sub"], 23, 400, MUTED))
    # popover mock
    b.append(rect(110, 316, 640, 462, 24, PANEL, BORDER2, 1.2))
    # menu bar strip
    b.append(rect(110, 316, 640, 46, 24, PANEL2, BORDER, 1))
    b.append(brand(130, 327, 14, 24, 2))
    b.append(text(154, 343, "Omni", 15, 600, TEXT))
    b.append(text(726, 343, "15:42", 14, 400, FAINT, "end", MONO))
    # primary button
    b.append(rect(136, 390, 588, 86, 16, ACCENT, None))
    b.append(text(160, 428, c["popover_start"], 21, 600, INK))
    b.append(text(160, 456, c["popover_sub"], 15, 400, "#3B3E45"))
    b.append(rect(606, 416, 96, 34, 10, "#0F1114", None))
    b.append(text(654, 439, c["hotkey"] if "hotkey" in c else "Right ⌘", 14, 600, TEXT, "middle", MONO))
    # quick grid
    qy = 500
    for i, label in enumerate(c["popover_quick"]):
        qx = 136 + (i % 2) * 300
        qyy = qy + (i // 2) * 70
        b.append(rect(qx, qyy, 288, 56, 12, PANEL2, BORDER, 1))
        b.append(circle(qx + 28, qyy + 28, 10, "none", MUTED, 1.6))
        b.append(text(qx + 52, qyy + 34, label, 17, 500, TEXT))
    b.append(line(136, 650, 724, 650, BORDER, 1))
    fx = 136
    for label in c["popover_footer"]:
        tw = 22 + len(label) * 9
        b.append(rect(fx, 670, tw, 38, 10, PANEL2, BORDER, 1))
        b.append(text(fx + tw / 2, 694, label, 15, 500, MUTED, "middle"))
        fx += tw + 12
    # right bullets
    b.append(bullet_list(820, 380, c["everywhere_bullets"], 660, 94))
    b.append(frame(5, lang))
    return slide_document("".join(b))


def slide_privacy(lang: str) -> str:
    c = CONTENT[lang]
    b = [top_brand(lang), text(1490, 108, "06 / 07", 16, 500, FAINT, "end", MONO)]
    b.append(text(110, 200, c["privacy_title"], 64, 600, TEXT))
    b.append(text(110, 252, c["privacy_sub"], 23, 400, MUTED))
    # diagram
    b.append(rect(110, 316, 760, 462, 24, PANEL, BORDER2, 1.2))
    boxes = [(150, 380, 250, 104), (440, 380, 250, 104), (690, 380, 150, 104)]
    # row 1: mic -> model -> text
    labels = c["diagram"]
    # mic
    b.append(rect(150, 380, 220, 104, 16, PANEL2, BORDER, 1))
    b.append(text(170, 424, labels[0][0], 20, 600, TEXT))
    b.append(text(170, 454, labels[0][1], 14, 400, MUTED))
    # arrow
    b.append(line(370, 432, 420, 432, MUTED, 2))
    b.append(f'<path d="M420 432 L408 424 M420 432 L408 440" stroke="{MUTED}" stroke-width="2" stroke-linecap="round"/>')
    # model
    b.append(rect(420, 380, 240, 104, 16, PANEL2, BORDER, 1))
    b.append(text(440, 424, labels[1][0], 20, 600, TEXT))
    b.append(text(440, 454, labels[1][1], 14, 400, MUTED))
    # arrow
    b.append(line(660, 432, 684, 432, MUTED, 2))
    b.append(f'<path d="M684 432 L672 424 M684 432 L672 440" stroke="{MUTED}" stroke-width="2" stroke-linecap="round"/>')
    # text field (two-line title so it never overflows the box)
    b.append(rect(690, 380, 160, 104, 16, PANEL2, BORDER, 1))
    words = labels[2][0].split()
    half = max(1, len(words) // 2)
    b.append(text(706, 414, " ".join(words[:half]), 15, 600, TEXT))
    b.append(text(706, 436, " ".join(words[half:]), 15, 600, TEXT))
    b.append(text(706, 464, labels[2][1], 12, 400, MUTED))
    # local storage row
    b.append(line(150, 540, 840, 540, BORDER, 1))
    b.append(rect(150, 580, 380, 96, 16, PANEL2, BORDER, 1))
    b.append(text(170, 622, labels[3][0], 20, 600, TEXT))
    b.append(text(170, 652, labels[3][1], 14, 400, MUTED))
    b.append(rect(580, 580, 260, 96, 16, "#0F1114", BORDER, 1))
    note_parts = c["privacy_note"].split(" · ")
    if len(note_parts) == 2:
        b.append(text(710, 610, note_parts[0], 15, 500, TEXT, "middle"))
        b.append(text(710, 634, note_parts[1], 15, 500, TEXT, "middle"))
        b.append(text(710, 660, c["local_only"], 12, 400, FAINT, "middle"))
    else:
        b.append(text(710, 622, c["privacy_note"], 15, 500, TEXT, "middle"))
        b.append(text(710, 652, c["local_only"], 13, 400, FAINT, "middle"))
    # right bullets
    b.append(bullet_list(920, 380, c["privacy_bullets"], 560, 94))
    b.append(frame(6, lang))
    return slide_document("".join(b))


def slide_start(lang: str) -> str:
    c = CONTENT[lang]
    b = [top_brand(lang), text(1490, 108, "07 / 07", 16, 500, FAINT, "end", MONO)]
    b.append(text(110, 200, c["start_title"], 64, 600, TEXT))
    b.append(text(110, 252, c["start_sub"], 23, 400, MUTED))
    y = 340
    for i, step in enumerate(c["steps"]):
        b.append(circle(134, y + 4, 22, ACCENT))
        b.append(text(134, y + 11, str(i + 1), 18, 700, INK, "middle"))
        # wrap long lines manually
        if len(step) > 46 and lang == "ru":
            parts = [step[:42], step[42:]]
        elif len(step) > 58:
            parts = [step[:54], step[54:]]
        else:
            parts = [step]
        b.append(text(178, y + 10, parts[0], 22, 500, TEXT))
        if len(parts) > 1:
            b.append(text(178, y + 40, parts[1], 20, 400, MUTED))
            y += 84
        else:
            y += 62
    # terminal panel
    b.append(rect(840, 316, 650, 380, 24, PANEL, BORDER2, 1.2))
    b.append(text(880, 370, c["terminal_title"], 20, 600, TEXT))
    b.append(line(840, 396, 1490, 396, BORDER, 1))
    ty = 446
    for i, ln in enumerate(c["terminal_lines"]):
        prefix = "$ " if i != 0 else "$ "
        b.append(text(880, ty, prefix + ln, 16, 400, TEXT if i in (0, 3) else MUTED, family=MONO))
        ty += 44
    b.append(line(840, 620, 1490, 620, BORDER, 1))
    b.append(text(880, 664, c["start_links"], 16, 400, FAINT, family=MONO))
    b.append(text(880, 724, "github.com/BabyDjon95/Omni", 18, 500, TEXT, family=MONO))
    b.append(frame(7, lang))
    return slide_document("".join(b))


def social_preview() -> str:
    w, h = 1280, 640
    b = [f'<rect width="{w}" height="{h}" fill="url(#bg)"/>',
         f'<rect width="{w}" height="{h}" fill="url(#halo)"/>']
    b.append(brand(80, 126, 50, 84, 5))
    b.append(text(156, 196, "Omni", 82, 300, TEXT))
    b.append(text(80, 300, "Voice, clipboard and screenshots", 38, 600, TEXT))
    b.append(text(80, 348, "in one place.", 38, 600, TEXT))
    b.append(text(80, 410, "Local-first macOS menu-bar app for dictation,", 20, 400, MUTED))
    b.append(text(80, 438, "clipboard history and screenshot annotation.", 20, 400, MUTED))
    cx = 80
    for i, label in enumerate(["macOS 15+", "Apple Silicon", "RU / EN", "MIT"]):
        s, cw = chip(cx, 486, label, filled=(i == 0), size=15)
        b.append(s)
        cx += cw + 9
    b.append(rect(760, 90, 440, 460, 24, PANEL, BORDER2, 1.2))
    b.append(line(760, 150, 1200, 150, BORDER, 1))
    b.append(text(790, 128, "Omni", 18, 600, TEXT))
    b.append(wave(800, 210, 360, 120, 34, True))
    b.append(rect(870, 380, 220, 56, 28, ACCENT, None))
    b.append(text(980, 415, "Right ⌘", 22, 600, INK, "middle", MONO))
    b.append(text(80, 586, "github.com/BabyDjon95/Omni", 16, 500, FAINT, family=MONO))
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" '
            f'viewBox="0 0 {w} {h}" role="img">\n{defs()}\n' + "\n".join(b) + "\n</svg>\n")


def main() -> None:
    OUT_EN.mkdir(parents=True, exist_ok=True)
    OUT_RU.mkdir(parents=True, exist_ok=True)
    builders = [
        ("01-title", slide_title),
        ("02-dictation", slide_dictation),
        ("03-clipboard", slide_clipboard),
        ("04-screenshots", slide_screenshots),
        ("05-everywhere", slide_everywhere),
        ("06-privacy", slide_privacy),
        ("07-get-started", slide_start),
    ]
    for lang, out in (("en", OUT_EN), ("ru", OUT_RU)):
        for name, fn in builders:
            (out / f"{name}.svg").write_text(fn(lang), encoding="utf-8")
    (ROOT / "docs/social-preview.svg").write_text(social_preview(), encoding="utf-8")
    print("slides written:", len(builders) * 2, "+ social-preview.svg")


if __name__ == "__main__":
    main()
