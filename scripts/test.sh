#!/bin/bash
# Запуск тестов: Xcode -> обычный swift test; Command Line Tools ->
# добавляем пути к Testing.framework, иначе SwiftPM не находит модуль.
set -euo pipefail
cd "$(dirname "$0")/.."

if [ -d /Applications/Xcode.app ]; then
    exec swift test
fi

DEV_DIR="$(xcode-select -p)"
FRAMEWORKS="$DEV_DIR/Library/Developer/Frameworks"
INTEROP="$DEV_DIR/Library/Developer/usr/lib"

exec swift test \
    -Xswiftc -F -Xswiftc "$FRAMEWORKS" \
    -Xlinker -rpath -Xlinker "$FRAMEWORKS" \
    -Xlinker -rpath -Xlinker "$INTEROP"
