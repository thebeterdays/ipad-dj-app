#!/bin/zsh
# Собирает CDJDeck в неподписанный build/CDJDeck.ipa — его ставят на iPad
# через Sideloadly (Xcode 27 на iPadOS 16 устанавливать не умеет).
# Запуск: ./scripts/make-ipa.sh
set -e
# PATH может быть урезан настройками оболочки, а xcodebuild и zip лежат в /usr/bin
export PATH="/usr/bin:/bin:/usr/sbin:/sbin:$PATH"
cd "${0:a:h}/.."
ROOT="$PWD"
DD="$ROOT/build/DerivedData"

xcodebuild -project CDJDeck.xcodeproj -scheme CDJDeck -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' \
  -derivedDataPath "$DD" CODE_SIGNING_ALLOWED=NO -quiet build

APP="$DD/Build/Products/Release-iphoneos/CDJDeck.app"
[[ -d "$APP" ]] || { echo "Нет собранного приложения: $APP"; exit 1; }

rm -rf "$ROOT/build/Payload" "$ROOT/build/CDJDeck.ipa"
mkdir -p "$ROOT/build/Payload"
cp -R "$APP" "$ROOT/build/Payload/"
cd "$ROOT/build"
zip -qr CDJDeck.ipa Payload
rm -rf Payload

echo "Готово: build/CDJDeck.ipa ($(du -h CDJDeck.ipa | cut -f1))"
