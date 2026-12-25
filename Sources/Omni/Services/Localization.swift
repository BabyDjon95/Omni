import Combine
import Foundation

/// Язык интерфейса приложения. Выбирается в мастере настройки и в настройках.
enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case ru
    case en

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .ru: return "Русский"
        case .en: return "English"
        }
    }
}

/// Потокобезопасное хранилище текущего языка: `L(...)` вызывается и из
/// @MainActor-кода, и из nonisolated-хелперов (фоновые очереди, ошибки).
private final class LanguageStore: @unchecked Sendable {
    private let lock = NSLock()
    private var value: AppLanguage = .ru

    func set(_ language: AppLanguage) {
        lock.lock()
        value = language
        lock.unlock()
    }

    func get() -> AppLanguage {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
}

/// Локализация Omni (русский + английский). Ключи — русские строки,
/// для английского используется словарь `en`; отсутствующий ключ
/// возвращается как есть. Смена языка перерисовывает SwiftUI-вью,
/// которые наблюдают `L10n.shared`.
@MainActor
final class L10n: ObservableObject {
    static let shared = L10n()
    nonisolated private static let store = LanguageStore()
    nonisolated private static let defaultsKey = "omni.language"

    @Published var language: AppLanguage {
        didSet {
            Self.store.set(language)
            UserDefaults.standard.set(language.rawValue, forKey: Self.defaultsKey)
        }
    }

    private init() {
        LegacyMigration.runIfNeeded()
        let saved = UserDefaults.standard.string(forKey: Self.defaultsKey)
            .flatMap(AppLanguage.init(rawValue:))
        let initial = saved ?? Self.systemLanguage()
        language = initial
        Self.store.set(initial)
    }

    /// Язык системы по умолчанию: русский для ru-локали, иначе английский.
    static func systemLanguage() -> AppLanguage {
        let preferred = Locale.preferredLanguages.first ?? "en"
        return preferred.hasPrefix("ru") ? .ru : .en
    }

    nonisolated static func text(_ key: String) -> String {
        guard store.get() == .en else { return key }
        return en[key] ?? key
    }

    /// Для тестов и проверки покрытия словаря.
    nonisolated static func englishTranslation(for key: String) -> String? {
        en[key]
    }

    nonisolated static func format(_ key: String, _ args: [CVarArg]) -> String {
        String(format: text(key), locale: currentLocale, arguments: args)
    }

    nonisolated static var currentLocale: Locale {
        Locale(identifier: store.get() == .en ? "en_US" : "ru_RU")
    }

    /// Русская строка → английский перевод.
    nonisolated private static let en: [String: String] = [
        // MARK: Общее / действия
        "Диктовка": "Dictation",
        "Буфер": "Clipboard",
        "Скриншот": "Screenshot",
        "Настройки": "Settings",
        "Назад": "Back",
        "Вернуться в меню": "Back to menu",
        "Готово": "Done",
        "Отмена": "Cancel",
        "Сохранить": "Save",
        "Копировать": "Copy",
        "Вставить": "Paste",
        "Редактировать": "Edit",
        "Очистить": "Clear",
        "Открыть": "Open",
        "Выбрать": "Choose",
        "Выбрать…": "Choose…",
        "Проверить": "Test",
        "Изменить": "Change",
        "Открыть доступ": "Open Access",
        "По умолчанию": "Defaults",
        "Повторить": "Retry",
        "Добавить": "Add",
        "Выбрана": "Selected",
        "Установлена": "Installed",
        "Скрыть": "Hide",
        "Закрыть": "Close",
        "Цвет": "Color",
        "Поиск": "Search",
        "Ничего не найдено": "Nothing found",
        "выбор": "select",
        "выполнить": "run",
        "закрыть": "close",
        "вставить": "paste",

        // MARK: Горячие клавиши и режимы
        "Скриншот области — в буфер": "Screenshot area — to clipboard",
        "Скриншот области — в редактор": "Screenshot area — to editor",
        "Скриншот экрана — в буфер": "Screenshot screen — to clipboard",
        "Скриншот экрана — в редактор": "Screenshot screen — to editor",
        "Показать буфер": "Show clipboard",
        "Командная палитра": "Command palette",
        "Правый ⌘": "Right ⌘",
        "Левый ⌘": "Left ⌘",
        "Левый ⇧": "Left ⇧",
        "Правый ⇧": "Right ⇧",
        "Левый ⌥": "Left ⌥",
        "Правый ⌥": "Right ⌥",
        "Левый ⌃": "Left ⌃",
        "Правый ⌃": "Right ⌃",
        "Нажал — диктуешь, нажал ещё раз — стоп": "Tap to dictate, tap again to stop",
        "Рация: держишь клавишу — запись, отпустил — стоп": "Push-to-talk: hold to record, release to stop",
        "Удерживать или вкл/выкл": "Hold or toggle",
        "Одно нажатие запускает запись, следующее — останавливает.": "One press starts recording, the next stops it.",
        "Пока клавиша удерживается, идёт запись. Отпустили — текст вставляется.": "Recording runs while the key is held. Release to insert the text.",
        "Устаревший режим.": "Legacy mode.",
        "Нажмите клавишу…": "Press a key…",
        "Вкл/выкл": "Toggle",
        "Рация": "Push-to-talk",

        // MARK: Модели
        "Рекомендуемая": "Recommended",
        "Точнее": "More accurate",
        "Быстрее": "Faster",
        "%.2f ГБ": "%.2f GB",
        "%.0f МБ": "%.0f MB",
        "Лучший русский и английский в одном файле: пунктуация, заглавные, цифры и латинские термины (PostgreSQL, Docker).": "Best Russian and English in one file: punctuation, capitalization, digits and Latin terms (PostgreSQL, Docker).",
        "Самая точная пунктуация (F1 90.9 ru / 89.6 en) и 21 язык. Чуть тяжелее и медленнее базовой.": "Most accurate punctuation (F1 90.9 ru / 89.6 en) and 21 languages. Slightly heavier and slower than the base model.",
        "Быстрее всех на Apple Silicon, лучший английский. Пунктуация и регистр есть, числа пишет словами.": "Fastest on Apple Silicon, best English. Punctuation and casing included, numbers are written as words.",
        "99 языков и перевод на английский. Русский заметно слабее GigaAM, но покрытие языков максимальное.": "99 languages and translation to English. Russian is noticeably weaker than GigaAM, but language coverage is maximal.",
        "Лёгкая модель на 99 языков для слабых машин. Точность ниже, зато быстро и мало места.": "Lightweight 99-language model for slower Macs. Lower accuracy, but fast and small.",
        "30 языков, уверенный английский. На живой русской речи ошибается чаще GigaAM.": "30 languages, confident English. Makes more mistakes on live Russian speech than GigaAM.",
        "25 европейских языков, числа цифрами (ITN) и перевод на английский. Язык нужно задавать вручную.": "25 European languages, numeric ITN and translation to English. Language must be set manually.",
        "Пунктуация": "Punctuation",
        "Цифры": "Digits",
        "Латиница": "Latin",
        "Стриминг": "Streaming",
        "21 язык": "21 languages",
        "25 языков": "25 languages",
        "Быстро": "Fast",
        "99 языков": "99 languages",
        "Перевод": "Translation",
        "Лёгкая": "Lightweight",
        "30 языков": "30 languages",
        "Модель диктовки": "Dictation model",
        "Системное распознавание Apple": "Apple system recognition",
        "Модель не выбрана — диктовка работает на SFSpeechRecognizer.": "No model selected — dictation uses SFSpeechRecognizer.",
        "Установлена · %@ · диктовка идёт локально": "Installed · %@ · dictation runs locally",
        "Скачивается: %d%%": "Downloading: %d%%",
        "Проверяем файл…": "Verifying file…",
        "Не скачана · %@ — откройте мастер и скачайте модель": "Not downloaded · %@ — open the setup wizard and download the model",
        "Скачать %@": "Download %@",
        "Показать все модели (%d)": "Show all models (%d)",
        "Скрыть остальные": "Hide others",
        "Пунктуация %@": "Punctuation %@",
        "Если пропустить выбор, диктовка останется на системном распознавании Apple.": "If you skip the choice, dictation will use Apple system recognition.",
        "%d%% · %@ из %@": "%d%% · %@ of %@",
        "/с": "/s",
        " · осталось %d:%02d": " · %d:%02d left",

        // MARK: Ошибки и сервисы
        "Приложение": "Application",
        "Изображение %d×%d": "Image %d×%d",
        "Изображение %@": "Image %@",
        "Нет разрешения на распознавание речи. Разрешите его в Системных настройках → Конфиденциальность → Речь.": "No speech recognition permission. Allow it in System Settings → Privacy & Security → Speech Recognition.",
        "Нет доступа к микрофону. Разрешите его в Системных настройках → Конфиденциальность → Микрофон.": "No microphone access. Allow it in System Settings → Privacy & Security → Microphone.",
        "Ошибка распознавания: %@": "Recognition error: %@",
        "Распознавание речи недоступно. Проверьте сеть / скачайте языковую модель в Системных настройках → Речь.": "Speech recognition is unavailable. Check your network / download a language model in System Settings → Speech Recognition.",
        "Не удалось запустить микрофон: %@": "Could not start the microphone: %@",
        "Локальная модель: %@": "Local model: %@",
        "Недостаточно места на диске: нужно %@.": "Not enough disk space: need %@.",
        "Файл модели повреждён. Проверьте соединение и попробуйте ещё раз.": "The model file is corrupted. Check your connection and try again.",
        "Не удалось установить модель: %@": "Could not install the model: %@",
        "Не удалось скачать: %@": "Could not download: %@",
        "Не удалось сохранить файл модели.": "Could not save the model file.",
        "Нет доступа к записи экрана. Разрешите Omni в Системных настройках → Конфиденциальность → Запись экрана и перезапустите приложение. Если галочка уже стоит — нажмите «Сбросить разрешение»: после пересборки macOS привязал разрешение к старой сборке.": "No screen recording access. Allow Omni in System Settings → Privacy & Security → Screen Recording and restart the app. If the checkbox is already on, click “Reset permission”: after a rebuild macOS tied the permission to the old build.",
        "Нет доступных экранов": "No displays available",
        "Не удалось сделать скриншот: %@": "Could not take a screenshot: %@",
        "Пустой кадр": "Empty frame",
        "Канал обновлений не настроен": "Update channel is not configured",
        "Для автообновлений нужна release-сборка с SUFeedURL и SUPublicEDKey в Info.plist. Локальная сборка обновляется вручную через build.sh.": "Auto-updates require a release build with SUFeedURL and SUPublicEDKey in Info.plist. Local builds are updated manually via build.sh.",
        "Пока нет диктовок": "No dictations yet",

        // MARK: Настройки
        "Язык": "Language",
        "Язык интерфейса": "Interface language",
        "Горячие клавиши, диктовка и система.": "Hotkeys, dictation and system.",
        "Сбросить все настройки": "Reset all settings",
        "Горячие клавиши": "Hotkeys",
        "Одинаковые комбинации у нескольких действий — сработает только первое.": "Some actions share the same shortcut — only the first one will trigger.",
        "Одиночная клавиша (⌘/⌥/⌃/⇧/fn) работает глобально только с разрешением «Универсальный доступ»: Системные настройки → Конфиденциальность и безопасность → Универсальный доступ.": "A single key (⌘/⌥/⌃/⇧/fn) works globally only with Accessibility permission: System Settings → Privacy & Security → Accessibility.",
        "Сбросить привязки": "Reset shortcuts",
        "Режим диктовки": "Dictation mode",
        "Язык распознавания": "Recognition language",
        "Вставлять текст сразу после остановки": "Paste text automatically after stopping",
        "Нет разрешения «Универсальный доступ» — текст останется в буфере.": "No Accessibility permission — the text will stay in the clipboard.",
        "Заглушать звук системы на время диктовки": "Mute system audio while dictating",
        "Авто-пунктуация": "Auto punctuation",
        "Буфер обмена": "Clipboard",
        "Максимум записей": "Max entries",
        "Интервал проверки": "Poll interval",
        "%.1f с": "%.1f s",
        "Скриншоты": "Screenshots",
        "Система": "System",
        "Запускать Omni при входе в систему": "Launch Omni at login",
        "Онбординг и разрешения": "Setup wizard and permissions",
        "Повторить мастер настройки и тестовую диктовку": "Re-run the setup wizard and test dictation",
        "Не удалось изменить автозапуск: %@": "Could not change launch at login: %@",
        "Вкл/выкл запись по нажатию": "Toggle recording with a key press",
        "Выделить область и сразу скопировать без редактора": "Select an area and copy it without the editor",
        "Выделить область и открыть редактор": "Select an area and open the editor",
        "Снять весь экран и сразу скопировать без редактора": "Capture the full screen and copy it without the editor",
        "Снять весь экран и открыть редактор": "Capture the full screen and open the editor",
        "Открыть историю буфера": "Open clipboard history",
        "Поиск действий, буфера и истории": "Search actions, clipboard and history",

        // MARK: Мастер настройки
        "Старт": "Start",
        "Доступ": "Access",
        "Модель": "Model",
        "Клавиши": "Keys",
        "Проверка": "Test",
        "Пропустить": "Skip",
        "Модель скачивается в фоне — можно продолжить настройку.": "The model is downloading in the background — you can continue setup.",
        "Настроить разрешения": "Set up permissions",
        "К выбору модели": "Choose a model",
        "К настройкам": "Continue to settings",
        "К проверке диктовки": "Test dictation",
        "Продолжить": "Continue",
        "Голос, буфер и скриншоты — в одном месте.": "Voice, clipboard and screenshots — all in one place.",
        "Omni живёт в строке меню и работает из любого приложения: нажмите %@ для диктовки, снимите скриншот и разметьте его, а история буфера всегда под рукой.": "Omni lives in the menu bar and works from any app: press %@ to dictate, take and annotate a screenshot, and keep clipboard history always at hand.",
        "Диктовка в активное поле": "Dictation into the active field",
        "Распознавание на устройстве, словарь брендов, авто-пунктуация": "On-device recognition, brand glossary, auto punctuation",
        "История буфера": "Clipboard history",
        "Быстрый пикер по горячей клавише и поиск": "Quick picker via hotkey and search",
        "Скриншот и редактор": "Screenshots and editor",
        "Разметка, блюр, OCR и закрепление поверх окон": "Annotations, blur, OCR and pinning above windows",
        "Все действия и поиск по истории в одном окне": "All actions and history search in one window",
        "Дальше — разрешения, горячие клавиши и папка для скриншотов.": "Next: permissions, hotkeys and the screenshots folder.",
        "Разрешения": "Permissions",
        "macOS выдаёт доступы по одному. Можно настроить сейчас или вернуться позже.": "macOS grants permissions one at a time. You can set them up now or come back later.",
        "Распознавание речи": "Speech recognition",
        "Нужно, чтобы превращать голос в текст": "Needed to turn voice into text",
        "Разрешить": "Allow",
        "Микрофон": "Microphone",
        "Запись голоса для диктовки": "Voice recording for dictation",
        "Запись экрана": "Screen recording",
        "Скриншоты области и всего экрана": "Area and full-screen screenshots",
        "Универсальный доступ": "Accessibility",
        "Автовставка надиктованного текста в активное поле": "Auto-paste dictated text into the active field",
        "После выдачи разрешения на запись экрана macOS может попросить перезапустить Omni.": "After granting screen recording permission, macOS may ask you to restart Omni.",
        "Выберите, чем распознавать речь. Модель один раз скачается внутрь Omni и будет работать офлайн. Позже её можно сменить в настройках.": "Choose how to recognize speech. The model is downloaded once into Omni and works offline. You can change it later in Settings.",
        "Назначьте горячие клавиши и выберите папку для сохранения скриншотов. Всё это можно изменить позже в настройках.": "Assign hotkeys and choose a folder for screenshots. You can change all of this later in Settings.",
        "Одиночная клавиша (⌘/⌥/⌃/⇧/fn) работает глобально только с разрешением «Универсальный доступ» — включите его в разделе «Доступ».": "A single key (⌘/⌥/⌃/⇧/fn) works globally only with Accessibility permission — enable it in the Access section.",
        "Сохранение скриншотов": "Screenshot saving",
        "Выделить область и сразу скопировать": "Select an area and copy it right away",
        "Снять весь экран и сразу скопировать": "Capture the full screen and copy it right away",
        "Проверка диктовки": "Dictation test",
        "Нажмите кнопку, скажите пару фраз и остановите запись. Текст появится ниже.": "Press the button, say a few phrases and stop recording. The text will appear below.",
        "Остановить": "Stop",
        "Начать тест": "Start test",
        "или горячая клавиша": "or the hotkey",
        "Слушаю…": "Listening…",
        "Говорите — здесь появится текст…": "Speak — the text will appear here…",
        "Нажмите «Начать тест»": "Press “Start test”",
        "Распознано %d символов.": "Recognized %d characters.",
        "Всё готово": "All set",
        "Omni останется в строке меню. Закрытие главного окна не завершает приложение — вернуться можно по иконке в меню-баре.": "Omni stays in the menu bar. Closing the main window does not quit the app — click the menu bar icon to return.",
        "Горячие клавиши и папку скриншотов можно изменить в любой момент в настройках.": "Hotkeys and the screenshots folder can be changed anytime in Settings.",
        "Omni — Мастер настройки": "Omni — Setup",

        // MARK: Диктовка
        "Нужно разрешение на распознавание речи. Нажмите «Начать диктовку» или разрешите в Системных настройках → Конфиденциальность → Речь.": "Speech recognition permission is required. Press “Start dictation” or allow it in System Settings → Privacy & Security → Speech Recognition.",
        "Нет доступа к микрофону. Разрешите в Системных настройках → Конфиденциальность → Микрофон.": "No microphone access. Allow it in System Settings → Privacy & Security → Microphone.",
        "Для автовставки нужно разрешение «Универсальный доступ»: Системные настройки → Конфиденциальность и безопасность → Универсальный доступ → Omni.": "Auto-paste requires Accessibility permission: System Settings → Privacy & Security → Accessibility → Omni.",
        "Словарь брендов": "Brand glossary",
        "Идёт запись…": "Recording…",
        "Готов к диктовке": "Ready to dictate",
        "Говорите — текст появится ниже. Отпустите клавишу или нажмите ещё раз.": "Speak — the text will appear below. Release the key or press it again.",
        "Нажмите горячую клавишу в любом приложении — Omni вставит текст в активное поле.": "Press the hotkey in any app — Omni will paste the text into the active field.",
        "в любом приложении": "in any app",
        "Начать диктовку": "Start dictation",
        "Последняя расшифровка": "Last transcript",
        "Здесь появится распознанный текст…": "Recognized text will appear here…",
        "%d слов · %d символов · %d строк": "%d words · %d characters · %d lines",
        "Словарь брендов и терминов": "Brand and term glossary",
        "Как говорите → как пишется. Замена по целым словам.": "How you say it → how it is written. Whole-word replacement.",
        "Услышано": "Heard",
        "Пишется": "Written",
        "Словарь пуст": "Glossary is empty",
        "Слов в подсказке распознавателю: %d": "Words in recognizer hints: %d",
        "История": "History",
        "%d слов · %d с": "%d words · %d s",
        "Отменить запись": "Cancel recording",

        // MARK: Меню-бар и палитра
        "Остановить диктовку": "Stop dictation",
        "Идёт запись — говорите": "Recording — speak",
        "Голос в текст в любом приложении": "Voice to text in any app",
        "Область": "Area",
        "Весь экран": "Full screen",
        "Палитра": "Palette",
        "Последние диктовки": "Recent dictations",
        "Окно": "Window",
        "Мастер": "Setup",
        "Выйти из Omni": "Quit Omni",
        "Запись идёт": "Recording",
        "Голос, буфер, скриншоты": "Voice, clipboard, screenshots",
        "Голос в текст · %@": "Voice to text · %@",
        "Скриншот области": "Area screenshot",
        "Выделить область мышью · %@": "Select an area with the mouse · %@",
        "Скриншот всего экрана": "Full-screen screenshot",
        "Снимок текущего дисплея": "Capture the current display",
        "Быстрый выбор из буфера": "Quick clipboard picker",
        "История копий · %@": "Clipboard history · %@",
        "Открыть вкладку «Диктовка»": "Open Dictation tab",
        "История и словарь": "History and glossary",
        "Открыть вкладку «Буфер»": "Open Clipboard tab",
        "Все записи и поиск": "All entries and search",
        "Открыть вкладку «Скриншот»": "Open Screenshot tab",
        "Захват и редактор": "Capture and editor",
        "Онбординг и проверка разрешений": "Setup wizard and permissions",
        "Мастер настройки и тестовая диктовка": "Setup wizard and test dictation",
        "Горячие клавиши, диктовка, система": "Hotkeys, dictation, system",
        "Завершить приложение": "Quit the application",
        "Открыть главное окно": "Open main window",
        "Вернуться к Omni · ⌘K внутри приложения": "Return to Omni · ⌘K inside the app",
        "Фото": "Image",
        "Диктовка · %@": "Dictation · %@",
        "Скриншот · %@ · %@": "Screenshot · %@ · %@",
        "Команда или поиск по буферу, диктовкам и скриншотам…": "Command or search clipboard, dictations and screenshots…",
        "Попробуйте другое слово или команду": "Try another word or command",
        "⌘K — открыть · ⌥⌘K — из любого приложения": "⌘K — open · ⌥⌘K — from any app",
        "Вставить последний текст": "Paste last text",
        "Словарь брендов…": "Brand glossary…",
        "Онбординг и разрешения…": "Setup wizard and permissions…",
        "Проверить обновления…": "Check for updates…",
        "Настройки (⌘,)": "Settings (⌘,)",
        "Голос в текст": "Voice to text",
        "История копий": "Clipboard history",
        "Захват и разметка": "Capture & annotate",

        // MARK: Буфер
        "Все": "All",
        "Текст": "Text",
        "История копий, поиск и закрепление.": "Clipboard history, search and pinning.",
        "Поиск по истории и тексту фото": "Search history and image text",
        "Пауза": "Pause",
        "Пока пусто": "Nothing here yet",
        "Скопируйте что-нибудь — оно появится здесь автоматически.": "Copy something — it will appear here automatically.",
        "Попробуйте другой запрос или фильтр.": "Try another query or filter.",
        "Редактирование": "Editing",
        "Предпросмотр": "Preview",
        "Распознанный текст": "Recognized text",
        "Скопировано %@": "Copied %@",
        "Поиск по буферу": "Search clipboard",
        "Буфер пуст": "Clipboard is empty",
        "Без Универсального доступа только копирует": "Without Accessibility it only copies",

        // MARK: Скриншоты
        "Захват, разметка и распознавание текста.": "Capture, annotate and recognize text.",
        "Выделите область мышью": "Select an area with the mouse",
        "Сделать снимок": "Take screenshot",
        "Поиск по тексту сохранённых скриншотов…": "Search text in saved screenshots…",
        "Индексирую…": "Indexing…",
        "Поиск работает по распознанному тексту: сохраните скриншот из редактора, и он появится в индексе.": "Search works on recognized text: save a screenshot from the editor and it will appear in the index.",
        "В индексе %d скриншотов · поиск по распознанному тексту и имени файла": "%d screenshots indexed · search by recognized text and file name",
        "Показать в Finder": "Show in Finder",
        "Текст не распознан": "No text recognized",
        "Последний скриншот": "Latest screenshot",
        "Сделайте первый скриншот": "Take your first screenshot",
        "После захвата откроется отдельное окно редактора с инструментами разметки.": "After capture, a separate editor window with annotation tools will open.",
        "Куда сохранять скриншоты": "Where to save screenshots",
        "Выберите папку для сохранения скриншотов": "Choose a folder for saving screenshots",
        "Нет доступа к записи экрана": "No screen recording access",
        "Выдайте разрешение в Системные настройки → Конфиденциальность → Запись экрана. После пересборки приложения macOS привязывает разрешение к старой сборке — в настройках галочка стоит, но система его не принимает. Нажмите «Сбросить разрешение», выдайте заново и перезапустите Omni.": "Grant permission in System Settings → Privacy & Security → Screen Recording. After rebuilding the app, macOS ties the permission to the old build — the checkbox is on, but the system rejects it. Click “Reset permission”, grant it again and restart Omni.",
        "Открыть настройки": "Open Settings",
        "Сбросить разрешение": "Reset permission",
        "Перезапустить Omni": "Restart Omni",
        "Закрыть закреплённый скриншот": "Close pinned screenshot",
        "Omni — Скриншот": "Omni — Screenshot",
        "Стрелка": "Arrow",
        "Линия": "Line",
        "Рамка": "Rectangle",
        "Эллипс": "Ellipse",
        "Карандаш": "Pencil",
        "Маркер": "Highlighter",
        "Блюр": "Blur",
        "Шаг": "Step",
        "Обрезать": "Crop",
        "Пипетка": "Eyedropper",
        "Копировать текст": "Copy text",
        "Нет скриншота": "No screenshot",
        "Выделите область экрана или снимите весь экран — кадр появится здесь.": "Select a screen area or capture the full screen — the frame will appear here.",
        "Повернуть на 90° (⌥ — против часовой)": "Rotate 90° (⌥ — counterclockwise)",
        "Отменить (⌘Z)": "Undo (⌘Z)",
        "Повторить (⇧⌘Z)": "Redo (⇧⌘Z)",
        "Очистить всё": "Clear all",
        "Цвет обводки": "Stroke color",
        "Заливка": "Fill",
        "Цвет и плотность заливки": "Fill color and opacity",
        "Распознаю…": "Recognizing…",
        "Распознать текст": "Recognize text",
        "Закрепить": "Pin",
        "Закрепить скриншот поверх всех окон": "Pin the screenshot above all windows",
        "Сохранить…": "Save…",
        "Цвет заливки": "Fill color",
        "Плотность": "Opacity",
        "Кубики блюра": "Blur size",
        "Кисть": "Brush",
        "%d аннотаций": "%d annotations",
        "Сбросить масштаб (колесо мыши или pinch — зум)": "Reset zoom (mouse wheel or pinch to zoom)",
        "Выделите область — кубики %d px": "Select an area — %d px blocks",
        "Размер маркера: %d": "Highlighter size: %d",
        "Клик — поставить номер шага": "Click to place a step number",
        "Клик — скопировать цвет пикселя": "Click to copy the pixel color",
        "Распознаю текст…": "Recognizing text…",
        "Клик по блоку — скопировать · «Скопировать всё» в панели": "Click a block to copy · “Copy all” in the panel",
        "Выделите область для обрезки": "Select an area to crop",
        "Нажмите «Обрезать» или выделите заново": "Press “Crop” or select again",
        "колесо — зум · пробел / 2 пальца — двигать · ⌘C · ⌘S · Esc": "wheel — zoom · space / 2 fingers — pan · ⌘C · ⌘S · Esc",
        "Блюр %d": "Blur %d",
        "Обрезано: %d×%d": "Cropped: %d×%d",
        "Повёрнуто на 90° по часовой": "Rotated 90° clockwise",
        "Повёрнуто на 90° против часовой": "Rotated 90° counterclockwise",
        "Цвет %@ скопирован в буфер": "Color %@ copied to clipboard",
        "Текст на скриншоте не найден": "No text found in the screenshot",
        "Найдено блоков: %d. Кликните по блоку — скопируется.": "Found %d blocks. Click a block to copy it.",
        "Блоков: %d": "Blocks: %d",
        "Скопировать всё": "Copy all",
        "Скрыть OCR-блоки": "Hide OCR blocks",
        "Скопированы все блоки (%d)": "Copied all blocks (%d)",
        "Кликните по строке текста": "Click a line of text",
        "Скопировано: %@": "Copied: %@",
        "Скриншот закреплён поверх окон": "Screenshot pinned above windows",
        "Скопировано в буфер": "Copied to clipboard",
        "Не удалось подготовить PNG": "Could not prepare PNG",
        "Не удалось сохранить: %@": "Could not save: %@",
        "Сохранить скриншот": "Save screenshot",
        "Сохранено: %@": "Saved: %@",
        "Сохранено": "Saved",
        // MARK: Поддержка
        "Поддержать проект": "Support the project",
        "Если Omni вам пригодился, спасибо можно отправить донатом:": "If Omni saves you time, you can say thanks with a donation:",
        "USDT · сеть TRON (TRC20)": "USDT · TRON (TRC20) network",
        "Скопировать адрес": "Copy address",
        "Скопировано": "Copied",
        "Исходный код и релизы": "Source code and releases",
        "Открыть GitHub": "Open GitHub",
        "Обратная связь": "Feedback",
        "Нашли ошибку или есть идея? Напишите на GitHub — это помогает развитию Omni.": "Found a bug or have an idea? Tell us on GitHub — it helps Omni grow.",
        "Сообщить об ошибке": "Report a bug",
        "Предложить идею": "Suggest an idea",
    ]
}

/// Короткие обёртки для строк: работают из любого контекста (включая
/// nonisolated-сервисы и фоновые очереди).
func L(_ key: String) -> String {
    L10n.text(key)
}

func LF(_ key: String, _ args: CVarArg...) -> String {
    L10n.format(key, args)
}

/// Дата в формате текущего языка интерфейса.
func LDate(_ date: Date, _ style: Date.FormatStyle) -> String {
    date.formatted(style.locale(L10n.currentLocale))
}
