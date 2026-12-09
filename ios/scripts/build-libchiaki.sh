#!/usr/bin/env bash
# Build libchiaki.a cho iOS.  Yêu cầu: brew install cmake protobuf python3 xcodegen ; pip3 install protobuf grpcio-tools
set -euo pipefail
TARGET="${1:-device}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
PREFIX="$ROOT/build/ios-deps-$TARGET/prefix"
OUT="$ROOT/build/ios-chiaki-$TARGET"

[ -f "$ROOT/third-party/nanopb/generator/nanopb_generator.py" ] || (cd "$ROOT" && git submodule update --init --recursive third-party/nanopb third-party/jerasure third-party/gf-complete third-party/curl)

if [ "$TARGET" = "device" ]; then SDK=iphoneos; else SDK=iphonesimulator; fi
cmake -S "$ROOT/ios" -B "$OUT" -G Xcode \
	-DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT=$SDK -DCMAKE_OSX_ARCHITECTURES=arm64 \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=15.0 -DCHIAKI_IOS_DEPS="$PREFIX"
cmake --build "$OUT" --config Release --target chiaki -- -sdk $SDK CODE_SIGNING_ALLOWED=NO
mkdir -p "$PREFIX/lib"
find "$OUT" -name 'libchiaki.a' -path '*Release*' -exec cp {} "$PREFIX/lib/libchiaki.a" \;
echo "OK: $PREFIX/lib/libchiaki.a"
