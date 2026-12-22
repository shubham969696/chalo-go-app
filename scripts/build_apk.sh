#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="$ROOT_DIR/chalo_go"
EXT_VOL="/Volumes/03 Raj Studio"

export ANDROID_HOME="${ANDROID_HOME:-/Users/jaimatadi/Library/Android/sdk}"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
export JAVA_HOME="${JAVA_HOME:-/Applications/Android Studio.app/Contents/jbr/Contents/Home}"
if [ -d "$EXT_VOL" ]; then
  mkdir -p "$EXT_VOL/.pub-cache" "$EXT_VOL/.gradle" "$EXT_VOL/.tmp"
  export PUB_CACHE="$EXT_VOL/.pub-cache"
  export GRADLE_USER_HOME="$EXT_VOL/.gradle"
  export TMPDIR="$EXT_VOL/.tmp"
  export PATH="$ROOT_DIR/flutter/bin:$EXT_VOL/flutter/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$JAVA_HOME/bin:$PATH"
fi

"$ROOT_DIR/scripts/connect_env.sh"

if ! command -v flutter >/dev/null 2>&1; then
  echo ""
  echo "❌ Flutter SDK is still missing."
  echo "   Install onto external drive (saves internal SSD space):"
  echo "   git clone https://github.com/flutter/flutter.git -b stable \"$EXT_VOL/flutter\""
  echo "   Then re-run: ./scripts/build_apk.sh"
  exit 1
fi

cd "$APP_DIR"
echo "1) Checking Flutter & Android toolchain..."
flutter config --android-sdk "$ANDROID_HOME"
flutter doctor -v || true

echo "2) Fetching dependencies (cached on external drive)..."
flutter pub get

echo "3) Running static analysis..."
flutter analyze

echo "4) Running Flutter unit & widget tests..."
flutter test

echo "5) Building Android Release APK..."
flutter build apk --release

echo "✅ APK ready at: $APP_DIR/build/app/outputs/flutter-apk/app-release.apk"
