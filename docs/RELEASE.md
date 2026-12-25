# Release и автообновления Omni

## 1. Developer ID

Нужен Apple Developer аккаунт и сертификат **Developer ID Application** в связке ключей.
Проверка:

```bash
security find-identity -v -p codesigning | grep "Developer ID Application"
```

Локальная сборка без сертификата использует самоподписанный `Omni Dev` из
`~/Library/Keychains/omni-dev.keychain-db` (разрешения TCC привязаны к сертификату
и переживают пересборки). Если keychain защищён паролем, задайте `OMNI_KEYCHAIN_PASSWORD`;
если сертификата нет — `build.sh` откатывается на ad-hoc подпись. Для распространения
без предупреждений Gatekeeper нужен именно Developer ID.

Тесты: `./scripts/test.sh` (Swift Testing; для Command Line Tools без Xcode скрипт сам
добавляет пути к `Testing.framework`).

## 2. Sparkle: ключи и appcast

1. Сгенерировать пару ключей (утилита `generate_keys` лежит в Sparkle framework):

```bash
SPARKLE_BIN=$(find ~/Omni/.build/artifacts -path '*Sparkle.framework/Versions/B/Resources/bin' -type d | head -1)
"$SPARKLE_BIN/generate_keys"
```

Публичный ключ сохранить — он пойдёт в `SPARKLE_PUBLIC_KEY`.
Приватный ключ хранится в Keychain; не коммитить.

2. Задать feed URL (например, GitHub Pages / собственный сервер) и публичный ключ:

```bash
export SPARKLE_FEED_URL="https://example.com/omni/appcast.xml"
export SPARKLE_PUBLIC_KEY="<публичный ключ из generate_keys>"
```

`build.sh` подставит `SUFeedURL`, `SUPublicEDKey` и `SUEnableAutomaticChecks` в `Info.plist`.
В dev-сборке эти поля пустые, поэтому «Проверить обновления…» показывает предупреждение.

## 3. Нотаризация

```bash
export DEVELOPER_ID_APPLICATION="Developer ID Application: Your Name (TEAMID)"
export APPLE_ID="you@example.com"
export APP_SPECIFIC_PASSWORD="xxxx-xxxx-xxxx-xxxx"
export TEAM_ID="TEAMID"
./scripts/release.sh
```

Скрипт:
- собирает `.app` с hardened runtime и `--timestamp`;
- подписывает Sparkle.framework, виджет `OmniWidget.appex` и приложение;
- отправляет zip в `notarytool`, ждёт результат, стаплит `.app`;
- собирает и нотаризует DMG;
- проверяет подпись и Gatekeeper.

## 4. Appcast

После нотаризации положить `build/Omni.zip` в папку релиза и сгенерировать appcast:

```bash
SPARKLE_BIN=$(find ~/Omni/.build/artifacts -path '*Sparkle.framework/Versions/B/Resources/bin' -type d | head -1)
"$SPARKLE_BIN/generate_appcast" /path/to/release-folder
```

Полученный `appcast.xml` загрузить на `SPARKLE_FEED_URL` вместе с zip.
Sparkle сам проверит подпись обновления по `SUPublicEDKey`.

## 5. Виджет

Виджет `OmniWidget.appex` встраивается в `Omni.app/Contents/PlugIns`.
macOS регистрирует виджет, когда приложение установлено в `/Applications` или `~/Applications`
(а не запускается напрямую из папки сборки). Для установки в `~/Applications` и регистрации
виджета используйте:

```bash
INSTALL=1 ./build.sh
```

После установки:

1. Открыть Omni из `~/Applications`.
2. Правый клик по рабочему столу → «Изменить виджеты…» → найти Omni.

Статистика передаётся через App Group `group.com.omni.app`
(entitlement есть у приложения и виджета). В dev-сборке виджет может показывать
пустые значения, пока приложение не запущено из Applications.
