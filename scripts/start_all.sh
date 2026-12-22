#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="$ROOT_DIR/chalo_go"
EXT_VOL="/Volumes/03 Raj Studio"

export ANDROID_HOME="/Users/jaimatadi/Library/Android/sdk"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
export PUB_CACHE="$EXT_VOL/.pub-cache"
export GRADLE_USER_HOME="$EXT_VOL/.gradle"
export TMPDIR="$EXT_VOL/.tmp"
export PATH="$ROOT_DIR/flutter/bin:$EXT_VOL/flutter/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$JAVA_HOME/bin:$PATH"

# Connect/update local.properties first
"$ROOT_DIR/scripts/connect_env.sh"

# Seed backend DB if empty
(cd "$ROOT_DIR/backend" && npm run seed)

echo ""
echo "🚀 Starting Chalo Go Backend API at http://localhost:4000 ..."
echo "   (Press Ctrl+C to stop)"
echo "   Android Emulator URL: http://10.0.2.2:4000"
echo ""
(cd "$ROOT_DIR/backend" && exec npm start)
