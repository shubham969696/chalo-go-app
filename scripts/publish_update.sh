#!/usr/bin/env bash
set -euo pipefail

if [ $# -lt 2 ]; then
  echo "Usage: ./scripts/publish_update.sh <version> <build_number> [release_notes]"
  echo "Example: ./scripts/publish_update.sh 1.0.1 2 \"Live map & bug fixes\""
  exit 1
fi

NEW_VERSION="$1"
NEW_BUILD="$2"
NOTES="${3:-Bug fixes and improvements}"
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
PUBSPEC="$ROOT_DIR/chalo_go/pubspec.yaml"

# Bump version in pubspec.yaml
python3 -c "
import re
p = '$PUBSPEC'
txt = open(p).read()
txt = re.sub(r'^version:\s*.*$', 'version: ${NEW_VERSION}+${NEW_BUILD}', txt, flags=re.M)
open(p, 'w').write(txt)
print('✅ Updated pubspec.yaml version to ${NEW_VERSION}+${NEW_BUILD}')
"

# Build release APK pointing at live Render server
"$ROOT_DIR/scripts/build_release_apk.sh" https://chalo-go-api.onrender.com

echo ""
echo "========================================================="
echo "1) Upload this APK to a new GitHub Release (tag: v${NEW_VERSION}):"
echo "   https://github.com/shubham969696/chalo-go-app/releases/new"
echo "   File: $ROOT_DIR/chalo_go/build/app/outputs/flutter-apk/app-release.apk"
echo ""
echo "2) Update these Render Environment variables on chalo-go-api:"
echo "   APP_LATEST_VERSION = ${NEW_VERSION}"
echo "   APP_LATEST_BUILD   = ${NEW_BUILD}"
echo "   APP_APK_URL        = https://github.com/shubham969696/chalo-go-app/releases/download/v${NEW_VERSION}/app-release.apk"
echo "   APP_RELEASE_NOTES  = ${NOTES}"
echo ""
echo "Every phone with ChaloGo will automatically show the Update popup!"
echo "========================================================="
