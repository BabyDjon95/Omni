#!/bin/bash
# Сборка Omni.app без Xcode: SwiftPM -> ручной бандл + виджет + Sparkle.
set -euo pipefail
cd "$(dirname "$0")"

APP_DIR="build/Omni.app"
WIDGET_DIR="$APP_DIR/Contents/PlugIns/OmniWidget.appex"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources" \
         "$APP_DIR/Contents/Frameworks" \
         "$WIDGET_DIR/Contents/MacOS"

swift build -c release
cp .build/release/Omni "$APP_DIR/Contents/MacOS/Omni"
cp Resources/AppIcon.icns "$APP_DIR/Contents/Resources/AppIcon.icns"
cp .build/release/OmniWidget "$WIDGET_DIR/Contents/MacOS/OmniWidget"
# Локализованные описания разрешений для системных диалогов.
for loc in en ru; do
    if [ -f "Resources/$loc.lproj/InfoPlist.strings" ]; then
        mkdir -p "$APP_DIR/Contents/Resources/$loc.lproj"
        cp "Resources/$loc.lproj/InfoPlist.strings" "$APP_DIR/Contents/Resources/$loc.lproj/InfoPlist.strings"
    fi
done

# Sparkle.framework (бинарный артефакт SwiftPM).
SPARKLE_SRC="$(find .build/artifacts -path '*macos-arm64_x86_64/Sparkle.framework' -type d | head -1)"
if [ -n "$SPARKLE_SRC" ]; then
    cp -R "$SPARKLE_SRC" "$APP_DIR/Contents/Frameworks/Sparkle.framework"
    # Добавляем rpath, чтобы бинарник нашёл Sparkle в Contents/Frameworks.
    if ! otool -l "$APP_DIR/Contents/MacOS/Omni" | grep -q '@executable_path/../Frameworks'; then
        install_name_tool -add_rpath @executable_path/../Frameworks "$APP_DIR/Contents/MacOS/Omni" 2>/dev/null || true
    fi
else
    echo "WARNING: Sparkle.framework не найден — автообновления будут недоступны"
fi

# transcribe.cpp runtime (CTranscribe.framework из xcframework).
TRANSCRIBE_SRC="$(find .build/artifacts -path '*macos-arm64_x86_64/CTranscribe.framework' -type d | head -1)"
if [ -n "$TRANSCRIBE_SRC" ]; then
    cp -R "$TRANSCRIBE_SRC" "$APP_DIR/Contents/Frameworks/CTranscribe.framework"
else
    echo "WARNING: CTranscribe.framework не найден — локальные модели недоступны"
fi

FEED_URL="${SPARKLE_FEED_URL:-}"
PUBLIC_KEY="${SPARKLE_PUBLIC_KEY:-}"

cat > "$APP_DIR/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key>
    <string>com.omni.app</string>
    <key>CFBundleName</key>
    <string>Omni</string>
    <key>CFBundleDisplayName</key>
    <string>Omni</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleExecutable</key>
    <string>Omni</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleLocalizations</key>
    <array>
        <string>en</string>
        <string>ru</string>
    </array>
    <key>CFBundleVersion</key>
    <string>1.0</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>LSMinimumSystemVersion</key>
    <string>15.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>LSMultipleInstancesProhibited</key>
    <true/>
    <key>NSMicrophoneUsageDescription</key>
    <string>Omni использует микрофон для диктовки по горячей клавише.</string>
    <key>NSSpeechRecognitionUsageDescription</key>
    <string>Omni распознаёт вашу речь и расставляет знаки препинания.</string>
    <key>NSScreenCaptureUsageDescription</key>
    <string>Omni делает скриншоты экрана для редактора аннотаций.</string>
    <key>NSAppleEventsUsageDescription</key>
    <string>Omni вставляет распознанный текст в активное поле ввода.</string>
    <key>SUFeedURL</key>
    <string>$FEED_URL</string>
    <key>SUPublicEDKey</key>
    <string>$PUBLIC_KEY</string>
    <key>SUEnableAutomaticChecks</key>
    <true/>
</dict>
</plist>
PLIST

cat > "$WIDGET_DIR/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key>
    <string>com.omni.app.widget</string>
    <key>CFBundleName</key>
    <string>OmniWidget</string>
    <key>CFBundleDisplayName</key>
    <string>Omni</string>
    <key>CFBundleExecutable</key>
    <string>OmniWidget</string>
    <key>CFBundlePackageType</key>
    <string>XPC!</string>
    <key>CFBundleVersion</key>
    <string>1.0</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleSupportedPlatforms</key>
    <array>
        <string>MacOSX</string>
    </array>
    <key>LSMinimumSystemVersion</key>
    <string>15.0</string>
    <key>NSExtension</key>
    <dict>
        <key>NSExtensionAttributes</key>
        <dict>
            <key>NSExtensionPointVersion</key>
            <string>3.0</string>
        </dict>
        <key>NSExtensionPointIdentifier</key>
        <string>com.apple.widgetkit-extension</string>
    </dict>
</dict>
</plist>
PLIST

# App Group: общий контейнер для статистики виджета.
mkdir -p build/entitlements
cat > "build/entitlements/Omni.entitlements" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.security.application-groups</key>
    <array>
        <string>group.com.omni.app</string>
    </array>
</dict>
</plist>
PLIST
cat > "build/entitlements/OmniWidget.entitlements" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.security.app-sandbox</key>
    <true/>
    <key>com.apple.security.application-groups</key>
    <array>
        <string>group.com.omni.app</string>
    </array>
</dict>
</plist>
PLIST

KEYCHAIN="$HOME/Library/Keychains/omni-dev.keychain-db"
IDENTITY="Omni Dev"
SIGN_IDENTITY=""
RELEASE="${RELEASE:-0}"

if [ "$RELEASE" = "1" ] && [ -n "${DEVELOPER_ID_APPLICATION:-}" ]; then
    SIGN_IDENTITY="$DEVELOPER_ID_APPLICATION"
elif [ -f "$KEYCHAIN" ] && security find-identity -v -p codesigning "$KEYCHAIN" 2>/dev/null | grep -q "$IDENTITY"; then
    security unlock-keychain -p "${OMNI_KEYCHAIN_PASSWORD:-}" "$KEYCHAIN" >/dev/null 2>&1 || true
    SIGN_IDENTITY="$IDENTITY"
fi

sign_target() {
    local target="$1"
    local entitlements="$2"
    if [ -n "$SIGN_IDENTITY" ]; then
        if [ "$RELEASE" = "1" ]; then
            codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" \
                --entitlements "$entitlements" "$target" 2>/dev/null
        else
            codesign --force --sign "$SIGN_IDENTITY" --keychain "$KEYCHAIN" \
                --entitlements "$entitlements" "$target" 2>/dev/null
        fi
    else
        codesign --force --sign - --entitlements "$entitlements" "$target" 2>/dev/null || true
    fi
}

if [ -n "$SIGN_IDENTITY" ]; then
    # Вложенные части подписываем до приложения.
    if [ -d "$APP_DIR/Contents/Frameworks/CTranscribe.framework" ]; then
        if [ "$RELEASE" = "1" ]; then
            codesign --force --deep --options runtime --timestamp --sign "$SIGN_IDENTITY" \
                "$APP_DIR/Contents/Frameworks/CTranscribe.framework" 2>/dev/null || true
        else
            codesign --force --deep --sign "$SIGN_IDENTITY" --keychain "$KEYCHAIN" \
                "$APP_DIR/Contents/Frameworks/CTranscribe.framework" 2>/dev/null || true
        fi
    fi
    if [ -d "$APP_DIR/Contents/Frameworks/Sparkle.framework" ]; then
        if [ "$RELEASE" = "1" ]; then
            codesign --force --deep --options runtime --timestamp --sign "$SIGN_IDENTITY" \
                "$APP_DIR/Contents/Frameworks/Sparkle.framework" 2>/dev/null || true
        else
            codesign --force --deep --sign "$SIGN_IDENTITY" --keychain "$KEYCHAIN" \
                "$APP_DIR/Contents/Frameworks/Sparkle.framework" 2>/dev/null || true
        fi
    fi
    sign_target "$WIDGET_DIR" "build/entitlements/OmniWidget.entitlements"
    sign_target "$APP_DIR" "build/entitlements/Omni.entitlements"
    echo "Signed with: $SIGN_IDENTITY"
else
    echo "WARNING: signing identity not found — ad-hoc signing (permissions reset on rebuild)"
    if [ -d "$APP_DIR/Contents/Frameworks/CTranscribe.framework" ]; then
        codesign --force --deep --sign - "$APP_DIR/Contents/Frameworks/CTranscribe.framework" 2>/dev/null || true
    fi
    if [ -d "$APP_DIR/Contents/Frameworks/Sparkle.framework" ]; then
        codesign --force --deep --sign - "$APP_DIR/Contents/Frameworks/Sparkle.framework" 2>/dev/null || true
    fi
    sign_target "$WIDGET_DIR" "build/entitlements/OmniWidget.entitlements"
    sign_target "$APP_DIR" "build/entitlements/Omni.entitlements"
    /usr/bin/tccutil reset ScreenCapture com.omni.app >/dev/null 2>&1 || true
fi

codesign --verify --deep --strict "$APP_DIR" 2>/dev/null || true

# Регистрируем расширение виджета в LaunchServices (не критично для запуска).
/usr/bin/pluginkit -a "$WIDGET_DIR" >/dev/null 2>&1 || true

echo "Built: $APP_DIR"

if [ "${INSTALL:-0}" = "1" ]; then
    # Виджет регистрируется macOS только из Applications (не из папки сборки).
    mkdir -p "$HOME/Applications"
    rm -rf "$HOME/Applications/Omni.app"
    cp -R "$APP_DIR" "$HOME/Applications/Omni.app"
    /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$HOME/Applications/Omni.app" >/dev/null 2>&1 || true
    /usr/bin/pluginkit -a "$HOME/Applications/Omni.app/Contents/PlugIns/OmniWidget.appex" >/dev/null 2>&1 || true
    echo "Installed: $HOME/Applications/Omni.app (widget registered)"
    if [ "${NO_OPEN:-0}" != "1" ]; then
        open "$HOME/Applications/Omni.app"
    fi
else
    if [ "${NO_OPEN:-0}" != "1" ]; then
        open "$APP_DIR"
    fi
fi
