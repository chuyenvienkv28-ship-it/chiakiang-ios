#!/usr/bin/env bash
# Tạo IPA KHÔNG KÝ (unsigned) để cài bằng AltStore / Sideloadly / TrollStore.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT/ios"
xcodegen generate
xcodebuild -project ChiakiRemote.xcodeproj -scheme ChiakiRemote -configuration Release \
	-sdk iphoneos -derivedDataPath "$ROOT/build/derived" \
	CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build
APP="$ROOT/build/derived/Build/Products/Release-iphoneos/ChiakiRemote.app"
rm -rf "$ROOT/build/ipa" && mkdir -p "$ROOT/build/ipa/Payload"
cp -R "$APP" "$ROOT/build/ipa/Payload/"
(cd "$ROOT/build/ipa" && zip -qr ChiakiRemote.ipa Payload)
echo "IPA: $ROOT/build/ipa/ChiakiRemote.ipa"
