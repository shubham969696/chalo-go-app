#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="$ROOT_DIR/chalo_go"
ANDROID_DIR="$APP_DIR/android"
LOCAL_PROPS="$ANDROID_DIR/local.properties"

ANDROID_SDK="${ANDROID_HOME:-/Users/jaimatadi/Library/Android/sdk}"
JAVA_JBR="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
EXT_VOL="/Volumes/03 Raj Studio"

echo "=== Chalo Go Environment Connector ==="
echo "Project root: $ROOT_DIR"

# 1. Check Node.js
if command -v node >/dev/null 2>&1; then
  echo "✅ Node.js: $(node -v) ($(which node))"
else
  echo "❌ Node.js not found"
fi

# 2. Check Java (Android Studio JBR)
if [ -x "$JAVA_JBR/bin/java" ]; then
  export JAVA_HOME="$JAVA_JBR"
  echo "✅ Java (Android Studio JBR): $JAVA_HOME"
elif command -v java >/dev/null 2>&1; then
  echo "✅ Java: $(which java)"
else
  echo "❌ Java not found"
fi

# 3. Check Android SDK & AVDs
if [ -d "$ANDROID_SDK" ]; then
  export ANDROID_HOME="$ANDROID_SDK"
  export ANDROID_SDK_ROOT="$ANDROID_SDK"
  echo "✅ Android SDK: $ANDROID_SDK"
  [ -x "$ANDROID_SDK/platform-tools/adb" ] && echo "✅ adb: $ANDROID_SDK/platform-tools/adb"
  [ -x "$ANDROID_SDK/emulator/emulator" ] && echo "✅ Emulators:" && "$ANDROID_SDK/emulator/emulator" -list-avds 2>/dev/null | sed 's/^/   - /' || true
else
  echo "❌ Android SDK not found at $ANDROID_SDK"
fi

# 4. Auto-detect Flutter SDK (checks PATH and common paths including external drive)
FLUTTER_BIN=""
for candidate in \
  "$(command -v flutter 2>/dev/null || true)" \
  "$ROOT_DIR/flutter/bin/flutter" \
  "$EXT_VOL/flutter/bin/flutter" \
  "$HOME/flutter/bin/flutter" \
  "$HOME/development/flutter/bin/flutter" \
  "/opt/homebrew/bin/flutter" \
  "/usr/local/bin/flutter"; do
  if [ -n "$candidate" ] && [ -x "$candidate" ]; then
    FLUTTER_BIN="$candidate"
    break
  fi
done

if [ -n "$FLUTTER_BIN" ]; then
  FLUTTER_SDK="$(cd "$(dirname "$FLUTTER_BIN")/.." && pwd)"
  echo "✅ Flutter SDK found: $FLUTTER_SDK"
  cat > "$LOCAL_PROPS" <<EOF
sdk.dir=$ANDROID_SDK
flutter.sdk=$FLUTTER_SDK
flutter.buildMode=debug
flutter.versionName=1.0.0
flutter.versionCode=1
EOF
  echo "✅ Updated $LOCAL_PROPS with both sdk.dir and flutter.sdk"
else
  echo "⚠️  Flutter SDK binary not found yet (VS Code Flutter extension IS installed)."
  echo "   Recommended install on external drive (177 GB free; internal SSD only has ~5.6 GB free):"
  echo "   git clone https://github.com/flutter/flutter.git -b stable \"$EXT_VOL/flutter\""
  cat > "$LOCAL_PROPS" <<EOF
sdk.dir=$ANDROID_SDK
# flutter.sdk=$EXT_VOL/flutter
flutter.buildMode=debug
flutter.versionName=1.0.0
flutter.versionCode=1
EOF
  echo "✅ Updated $LOCAL_PROPS with sdk.dir=$ANDROID_SDK"
fi

# 5. Cache directories on external drive to protect internal SSD
if [ -d "$EXT_VOL" ]; then
  mkdir -p "$EXT_VOL/.pub-cache" "$EXT_VOL/.gradle"
  export PUB_CACHE="$EXT_VOL/.pub-cache"
  export GRADLE_USER_HOME="$EXT_VOL/.gradle"
  echo "✅ PUB_CACHE -> $PUB_CACHE"
  echo "✅ GRADLE_USER_HOME -> $GRADLE_USER_HOME"
fi

echo "=== Done ==="
