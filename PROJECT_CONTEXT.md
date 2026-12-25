# Omni — контекст проекта

## Расположение и запуск

- Исходники: `~/Omni`
- Установленное приложение: `~/Applications/Omni.app`
- Bundle ID: `com.omni.app`
- Режим: фоновое menu-bar приложение (`LSUIElement = true` + `NSApp.setActivationPolicy(.accessory)`), без иконки в Dock/Cmd+Tab; главное окно открывается по кнопке «Окно» в меню-баре.
- Сборка: `cd ~/Omni && swift build -c release`
- Установка: `cd ~/Omni && NO_OPEN=1 INSTALL=1 ./build.sh`
- Запуск: `open ~/Applications/Omni.app`
- Отключить онбординг при тестах: `defaults write com.omni.app omni.onboarding.v1 -bool true`

## Что уже реализовано

### Локализация и название
- `Services/Localization.swift`: `AppLanguage` (ru/en), `L10n.shared` (`@Published var language`, `UserDefaults` ключ `omni.language`, по умолчанию по языку системы), словарь `en` (ключи — русские строки), глобальные `L(...)`, `LF(...)`, `LDate(...)`; `LanguageStore` с NSLock делает `L`/`LF` безопасными из nonisolated-кода. Вью, которым нужна реактивная смена языка, объявляют `@ObservedObject private var l10n = L10n.shared`; AppKit-заголовки окон (`OnboardingWindowController`, `ScreenshotEditorWindowController`) подписаны на `L10n.shared.$language`.
- Переключатель языка: в левом нижнем углу мастера (segmented) и в настройках секция «Язык» → «Язык интерфейса». Из шапки мастера переключатель убран — в русском языке длинные подписи шагов + переключатель не влезали в 660 px и сдвигали/обрезали весь контент.
- Локализованы все пользовательские строки (онбординг, настройки, диктовка, словарь, буфер, пикер, скриншоты, редактор, палитра, меню-бар, ошибки, ModelCatalog, виджет `Sources/OmniWidget/WidgetL10n.swift`). `ModelCatalog.LocalModel` хранит `descriptionKey`/`tagKeys`, а `description`/`tags`/`roleTitle` локализуются при чтении. `ClipboardEntry.displayPreview` локализует «Изображение W×H» для старых записей.
- Бандл: `build/Omni.app`, executable `Omni`, виджет `OmniWidget.appex`, `CFBundleName/DisplayName = Omni`, `CFBundleLocalizations = [en, ru]`, `Resources/{en,ru}.lproj/InfoPlist.strings`. Bundle ID `com.omni.app`, widget `com.omni.app.widget`, App Group `group.com.omni.app`; ключи `omni.*`. Старые данные из `com.voxclip.app` переносятся `LegacyMigration` при первом запуске; TCC-разрешения для нового bundle id выдаются заново.
- Сертификат локальной подписи: `Omni Dev` в `~/Library/Keychains/omni-dev.keychain-db` (самоподписанный); `build.sh` разблокирует keychain паролем из `OMNI_KEYCHAIN_PASSWORD` (если задан), иначе падает на ad-hoc. Публичный релиз — `scripts/release.sh` с Developer ID + notarization.
- Публикация: `README.md` (EN) / `README.ru.md` (RU), `LICENSE` (MIT), `PRIVACY.md`, `NOTICE.md`, `CONTRIBUTING.md`, `SECURITY.md`, `docs/RELEASE_POST.md`, `docs/screenshots/`, `Tests/OmniTests`, `scripts/test.sh`, `.github/workflows/ci.yml`.
- Презентация: `scripts/make_slides.py` генерирует 7 SVG-слайдов 1600×900 для EN/RU в `docs/presentation/slides/{en,ru}/` и `docs/social-preview.svg` (PNG 1280×640 — `docs/social-preview.png`); `docs/presentation/index.html` — автономный просмотрщик (стрелки/Space, EN/RU, fullscreen), `docs/presentation/README.md`; слайды встроены в оба README.

### Обратная связь
- `.github/ISSUE_TEMPLATE/bug_report.yml` и `feature_request.yml` — формы GitHub Issues; `.github/ISSUE_TEMPLATE/` читается GitHub автоматически.
- `SettingsView.supportSection` — блок «Обратная связь»: кнопки «Сообщить об ошибке» (`issues/new?template=bug_report.yml`) и «Предложить идею» (`?template=feature_request.yml`), открываются через `NSWorkspace`.
- GitHub Discussions пока выключены в настройках репозитория (Settings → Features → Discussions); ссылки на них уже есть в README/CONTRIBUTING.

### Донаты и поддержка
- `README.md` / `README.ru.md` — секции `## Support` / `## Поддержать автора` (USDT TRON TRC20 `TYxqG3D8a9diVj7omjuUaqahC6MgP3Pr6Q`), `.github/FUNDING.yml`.
- `SettingsView.supportSection` — адрес USDT TRC20, копирование в буфер (`NSPasteboard`), кнопка «Открыть GitHub»; строки в `Localization.swift` (блок «Поддержка»).

### Основное окно
- Вкладки: **Диктовка / Буфер / Скриншот** (именно в единственном числе).
- Дизайн: тёмный монохром, без цветных градиентных обводок; активные элементы через `Design.highlightFill` / `highlightFillSoft`.
- Фон: градиент развёрнут — сверху темнее, снизу светлее.
- В «Буфере» слева от записей — белые вертикальные линии, не квадраты.
- Настройка «Куда сохранять скриншоты» (`AppSettings.screenshotSaveDirectoryPath`, по умолчанию `~/Desktop`) доступна в настройках и в мастере настройки (`ScreenshotSaveLocationRow`). Редактор сохраняет PNG сразу в выбранную папку с уникальным именем; если папка недоступна — открывается `NSSavePanel`.
- Мастер настройки открывается одним постоянным окном `OnboardingWindowController`; `.sheet` из главного окна и Settings удалены. `OnboardingState.onPresent` показывает окно; повторные вызовы поднимают уже открытое окно, а не создают копии.
- Шаги мастера: Знакомство → Разрешения → Настройки (все горячие клавиши + папка скриншотов) → Проверка → Готово. На «Готово» вместо списка хоткеев — графическая композиция Omni с центральным логотипом, кольцами и бейджами «Диктовка / Буфер / Скриншот».
- В «Буфере» есть редактирование текста inline; для фото — кнопка «Редактировать», открывает редактор скриншотов с этим изображением.
- Автовставка (`autoPasteOnStop`, по умолчанию вкл.): после остановки диктовки текст копируется в буфер и вставляется в активное поле — сначала через `ActiveFieldService.insert` (AX), а для терминалов (`PasteHelper.terminalBundleIDs`: Tern, Terminal, iTerm2, Warp, kitty, Alacritty, Ghostty, WezTerm, Hyper, VS Code/Cursor) сразу синтезом ⌘V. Нужно разрешение «Универсальный доступ» (для `com.omni.app` выдано); без него текст остаётся в буфере, а UI показывает баннер/строку с кнопкой «Открыть доступ».
- Звуков старта/остановки диктовки нет. При включённом `muteOtherAudio` (тумблер «Заглушать звук системы на время диктовки», по умолчанию вкл.) `SystemAudioMuter` глушит вывод звука на время записи (CoreAudio `kAudioDevicePropertyMute` дефолтного вывода, fallback — громкость в 0) и разглушает в `_cleanup()`/`applicationWillTerminate`; музыка не ставится на паузу.
- Словарь (`GlossaryStore`): `defaults` — только пары с разными spoken/written; тождественные пары («пришёл»→«пришёл») в `FuzzyWordCorrector` пропускаются (`buildKeys`), иначе fuzzy-порог 0.4 переписывает похожие слова («прием» → «пришёл»). `baseVocabulary` по-прежнему идёт в `contextualStrings` для SFSpeech.
- OCR в редакторе: «Распознать текст» не копирует всё сразу; блоки подсвечиваются, клик копирует один блок, есть «Скопировать всё»; после копирования подсветка и панель исчезают.
- OCR-поиск в буфере: `ClipboardEntry.ocrText` заполняется асинхронно (`ScreenshotService.ocrText`) при добавлении фото и дозаполняется при загрузке для старых записей; поиск во вкладке «Буфер», пикере `⇧⌘V` и палитре ищет по тексту и по `ocrText`; в списке/предпросмотре фото показывается распознанный текст.
- OCR-поиск по сохранённым скриншотам: `ScreenshotIndexStore` (Application Support/Omni/screenshot-index.json) сканирует `screenshot-*.png` из папки сохранения при старте и при открытии вкладки «Скриншот»; панель поиска во вкладке «Скриншот» и командная палитра находят скриншоты по распознанному тексту и открывают их в редакторе.
- Шаг мастера «Модель» (после разрешений): три карточки (GigaAM-v4 — рекомендуемая 255 МБ, GigaAM Multilingual-v2 — точнее 828 МБ, Parakeet Ultra — быстрее 740 МБ) + «Показать все модели» (Whisper Large v3 Turbo, Whisper Small, Qwen3-ASR 0.6B, Canary 1B v2). Кнопка «Скачать» сразу запускает нативную загрузку в приложении: прогресс %, МБ/с, ETA, отмена, resume, SHA-256, файлы в `~/Library/Application Support/Omni/Models/<id>/`, при ошибке HF — зеркало hf-mirror.com. Выбор хранится в `AppSettings.selectedModelID`; в настройках есть секция «Модель диктовки».
- Рантайм локальных моделей: `TranscribeCpp` (Swift-обёртка transcribe.cpp v0.6.0, `Vendor/TranscribeCpp`, MIT) + бинарный `CTranscribe.xcframework` (SwiftPM binaryTarget, GitHub release). `build.sh` кладёт `CTranscribe.framework` в `Contents/Frameworks` и подписывает. `LocalTranscriptionService` (`AudioPCMBox` копит моно PCM с tap'а и ресэмплирует в 16 кГц; `LocalModelEngine` держит `Model`+`Session` и гоняет `session.run` на своей очереди) загружает выбранную установленную модель при старте диктовки и распознаёт накопленное аудио при остановке. `DictationEngine` при наличии скачанной выбранной модели идёт локальным путём (Speech-разрешение не нужно, только микрофон), иначе — `SFSpeechRecognizer`. Пока идёт локальная запись, раз в ~1.2 с накопленный PCM (`snapshot16k()`) прогоняется целиком и `editableText` обновляется вживую; на остановке — финальный прогон. При выходе `applicationWillTerminate` вызывает `shutdown()`: модель освобождается до статических деструкторов, иначе ggml/Metal падает с `GGML_ASSERT` на выходе.

### Меню-бар / popover
- Правый клик по статус-иконке — нативное `NSMenu` (`MenuBarController.showContextMenu`): диктовка, скриншоты области/экрана, буфер, палитра, окно, настройки, мастер, выход. `statusItem.button.sendAction(on: [.leftMouseUp, .rightMouseUp])`; в `togglePopover` тип текущего события `rightMouseUp/rightMouseDown` уводит в контекстное меню, левый клик открывает popover. Заголовки пунктов — через `L(...)`.


- Один постоянный `NSPopover` в `MenuBarController` (не создавать новый на каждый экран — иначе ломаются клики по иконке).
- `NSStatusItem.button.action` должен срабатывать по **`.leftMouseUp`**. С `.leftMouseDown` popover открывается до отпускания кнопки и тот же `mouseUp` может закрыть его как transient.
- В popover встроены:
  - главное меню;
  - буфер (`MenuBarClipboardView`);
  - настройки (`MenuBarSettingsView`);
  - у буфера и настроек есть кнопка «Назад».
- При смене контента нельзя просто менять `contentSize` у видимого popover: он временно теряет привязку к иконке и мелькает в левом углу. Текущий алгоритм в `presentPopover`:
  1. определять видимость по `window.isVisible` (не по `popover.isShown`: при неактивном приложении он бывает `false` у видимого popover);
  2. если видим — временно `animates = false`, `popover.close()`, вернуть `animates = true` и дополнительно `orderOut` окна;
  3. заменить `contentViewController` и `contentSize`;
  4. вызвать `popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)` через `DispatchQueue.main.async` (следующий тик) — AppKit проигрывает нативную popover-анимацию от иконки.
  Не делать `orderOut` и `show` в одном тике: внутреннее состояние не успевает сброситься.
- В fullscreen автопрячущийся menu bar: `show(relativeTo: button)` может поставить popover в `(0, -40)`. Для переходов создаётся прозрачный 1×1 `anchorWindow` в точке `(previousFrame.midX, previousFrame.maxY)` с `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]` и `orderFrontRegardless`; popover показывается относительно его `contentView` с `.minY`. AppKit сам анимирует появление сверху вниз из нужной точки. `anchorWindow` закрывается в `closePopover`.
- Не корректировать frame после `popover.show`: это ломает направление нативной анимации (плашка «появляется справа»).
- Закрытие по клику снаружи: при показе popover ставятся global + local мониторы `leftMouseDown/rightMouseDown`; клик вне окна popover и вне status item вызывает `closePopover()`. Мониторы снимаются в `closePopover`/`removeOutsideClickMonitors`.
- **Чужой fullscreen Space**: клик по кнопке внутри popover активирует Omni; если главное окно Omni на рабочем столе, macOS переключает Space туда, и плашка «уезжает» из fullscreen. Поэтому при открытии popover, если главное окно не на активном Space (`!main.isOnActiveSpace`), оно временно скрывается (`hideMainWindowIfNeeded`, `orderOut`). При закрытии на fullscreen вызывается `NSApp.deactivate()`, а главное окно возвращается после `didResignActive` (`restoreHiddenMainWindowIfNeeded`), чтобы не переключить Space обратно.
- Для полноэкранных приложений popover-окну задаются:
  - `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]`
  - `level = .popUpMenu`
- Не вызывать `NSApp.activate` при показе popover: иначе в fullscreen переключается Space / открывается главное окно.
- `NSPopover.isShown` бывает `false` при неактивном приложении — для проверки открытости использовать `window.isVisible && window.isOnActiveSpace`.

### Диктовка
- Плашка `DictationOverlayView`: `NSPanel` `.nonactivatingPanel`, `.floating`, `canJoinAllSpaces + fullScreenAuxiliary`.
- Таймер: `Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()` — без `.autoconnect()` таймер не идёт.
- Волна `WaveformCanvas`:
  - `smoothed` читается прямо в `body` (локальная `let currentLevel = smoothed`), иначе `Canvas` может не перерисовываться;
  - уровень микрофона приходит из `DictationEngine.micLevel` (RMS из `installTap`);
  - масштаб `sqrt(level) * 3`, минимум 6 px.
- При отмене/остановке запись завершается, плашка скрывается.
- Диктовка накапливает текст по chunk'ам (`committedText` + `currentChunkText`): пауза и сброс сегментов/таймкодов Speech не стирают уже сказанное. `AudioRequestBox` позволяет перезапускать recognition request после `isFinal` без перезапуска audio-tap; новый chunk добавляется к старому. Поздние колбэки отсекаются `sessionID` и `chunkID`.

### Горячие клавиши (по умолчанию)
- `⌥Space` — диктовка
- `⌥⇧4` — скриншот области → буфер (без редактора)
- `⌥⇧3` — скриншот области → редактор
- `⌥⇧6` — весь экран → буфер (без редактора)
- `⌥⇧5` — весь экран → редактор
- `⇧⌘V` — быстрый пикер буфера
- `⌥⌘K` — командная палитра

Старое сохранённое действие `screenshot` миграционно становится `screenshotRegionEditor`.

## Ключевые файлы

- `Sources/Omni/OmniApp.swift` — окно, вкладки, настройки/онбординг, wiring.
- `Sources/Omni/Design.swift` — цвета, фон, кнопки, `animateWindowIn`.
- `Sources/Omni/Services/MenuBarController.swift` — status item и popover.
- `Sources/Omni/Services/DictationEngine.swift` — AVAudioEngine + Speech, RMS, старт/стоп.
- `Sources/Omni/Views/DictationOverlay.swift` — плашка, волна, таймер.
- `Sources/Omni/Views/MenuBarPopoverView.swift` — меню, `MenuBarClipboardView`, `MenuBarSettingsView`.
- `Sources/Omni/Views/SettingsView.swift` — настройки; `onBack` опционален.
- `Sources/Omni/Views/ClipboardView.swift` — буфер, inline-редактор, фото → редактор.
- `Sources/Omni/Views/ClipboardPicker.swift` — быстрый пикер.
- `Sources/Omni/Views/ScreenshotEditorView.swift` — редактор, OCR-блоки, «Скопировать всё».
- `Sources/Omni/Views/ScreenshotEditorWindowController.swift` — окно редактора.
- `Sources/Omni/Views/CommandPalette.swift` — палитра.
- `Sources/Omni/Services/ScreenshotService.swift` — захват области/экрана.
- `Sources/Omni/Services/HotKeyManager.swift` — Carbon hotkeys для комбинаций и одиночных обычных клавиш (`modifiers == 0`); одиночные клавиши-модификаторы (правый/левый ⌘, ⌥, ⌃, ⇧, fn; `isModifierOnly`) идут через глобальный/локальный монитор `flagsChanged` (нужен «Универсальный доступ», иначе предупреждение в настройках/мастере). `HotKeyRecorderButton` слушает `keyDown` и `flagsChanged`: модификатор не фиксируется в момент нажатия — ждём либо обычную клавишу (тогда сочетание), либо отпускание ровно одного модификатора (тогда одиночная привязка); обычная клавиша пишется сразу с `modifiers = 0`. На время записи `HotKeyManager.isSuspended = true`, глобальные хоткеи не срабатывают.
- `Sources/Omni/Services/ClipboardManager.swift` — история буфера.
- `Sources/Omni/Services/ActiveFieldService.swift` — Accessibility-поле.

## Важные грабли

- **Не создавать новый `NSPopover` на каждый переход** меню → буфер/настройки: это ломает статус-иконку и даёт ложные transient-закрытия.
- **Не менять `contentSize` видимого popover без `close()`** — иначе окно мелькает в левом углу; не делать `orderOut` перед `show` в одном тике.
- Для переходов использовать `anchorWindow` в верхнем центре предыдущей плашки, а не `setFrame` после `show` — иначе ломается направление анимации и в fullscreen уезжает в `(0,-40)`.
- В fullscreen чужого приложения главное окно Omni временно скрывается на время popover; без этого активация Omni при клике по кнопке переключает Space на рабочий стол.
- **Не использовать `leftMouseDown` для status item** — тот же клик закрывает только что открытый transient-popover.
- **Не писать отладочные логи в `/tmp` из приложения** — macOS может показать TCC-диалог «доступ к данным других приложений» и заблокировать клики; для диагностики лучше временные `NSLog`/консоль или логировать в `~/Library/Logs` только если нужно.
- **Fullscreen-тесты**: если активное приложение в fullscreen (например Tern), menu bar скрыт, `AX`-позиция status item уходит в `y=-71`; для проверки кликов сначала активировать Finder/обычное окно.
- В `NSPopover` не анимировать `frame` окна при смене контента — это даёт рывки/«улёт»; анимировать слой контента (`opacity` + `transform` через `CATransaction`).
- Для полноэкранного режима popover/панели не активировать приложение; палитра и редактор используют `Design.animateWindowIn` (layer scale/fade).
- **Окно редактора скриншотов** — `NSPanel` с `.nonactivatingPanel`, `canJoinAllSpaces + fullScreenAuxiliary`, `level = .normal`, показывать с `activateApp: false`; иначе `NSApp.activate` перекидывает на рабочий стол, где живёт главное окно Omni.
- **Пипетка** должна сэмплить `composedImage`/`composedRep` (с аннотациями), а не `ScreenshotService.color(at:)` (исходный кадр); лупа — тоже по композиту.
- Инструмент «Шаг» хранит `radius`, `filled` и `fillColor` в аннотации; цвет = обводка + цифра, заливка берётся из отдельного `fillColor` с альфой `fillOpacity`.
- Контрол «Заливка» отображается только для `rect/ellipse/step`; цвет и плотность заливки настраиваются в поповере по кнопке со свотчем и процентом.
- **Не использовать SwiftUI `ColorPicker` в редакторе**: его `NSColorPanel` открывается в левом углу. Использовать `AnchoredColorButton` (`ColorPanelController`) — палитра позиционируется рядом со свотчем; закрывать её в `handleDrag`, при смене инструмента и в `onDisappear`.
- В `ColorSwatchNSView.mouseDown` замыкание обновления цвета должно захватывать `onColorChange` сильно (а не только `weak self`): поповер заливки закрывается при клике по `NSColorPanel`, но цвет должен дойти до `@State`.
- `ColorPanelController` ставит мониторы кликов вне палитры и закрывает её; окно редактора использует `FirstMouseHostingView` (`acceptsFirstMouse = true`), чтобы первый клик по холсту после палитры сразу рисовал и закрывал её.
