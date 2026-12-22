#!/usr/bin/env bash
set -euo pipefail

if [ $# -lt 1 ]; then
  echo "Usage: ./scripts/build_release_apk.sh https://your-service.onrender.com"
  exit 1
fi

SERVER_URL="${1%/}"
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
EXT_VOL="/Volumes/03 Raj Studio"

export ANDROID_HOME="/Users/jaimatadi/Library/Android/sdk"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
export PUB_CACHE="$EXT_VOL/.pub-cache"
export GRADLE_USER_HOME="$EXT_VOL/.gradle"
export TMPDIR="$EXT_VOL/.tmp"
export PATH="$ROOT_DIR/flutter/bin:$EXT_VOL/flutter/bin:$ANDROID_HOME/platform-tools:$JAVA_HOME/bin:$PATH"

echo "🔗 Building Chalo Go APK connected to: $SERVER_URL"
cd "$ROOT_DIR/chalo_go"
flutter build apk --release --no-pub --dart-define="API_BASE_URL=$SERVER_URL"
echo "✅ Ready: $ROOT_DIR/chalo_go/build/app/outputs/flutter-apk/app-release.apk"
