#!/usr/bin/env bash
# Build các thư viện phụ thuộc (OpenSSL, curl+WebSocket, opus, libevent, json-c, miniupnpc) cho iOS arm64.
# Chạy trên macOS có Xcode + cmake + git + perl:  ./ios/scripts/build-deps.sh [device|simulator]
set -euo pipefail

TARGET="${1:-device}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
WORK="$ROOT/build/ios-deps-$TARGET/src"
PREFIX="$ROOT/build/ios-deps-$TARGET/prefix"
MIN_IOS=15.0     # chạy được iOS 18+ (đặt thấp hơn cho thoải mái; app khai báo 18.0)
JOBS=$(sysctl -n hw.ncpu)

if [ "$TARGET" = "device" ]; then SDK=iphoneos; ARCH=arm64; TRIPLE_SUFFIX=""; else SDK=iphonesimulator; ARCH=arm64; TRIPLE_SUFFIX="-simulator"; fi
SDKROOT="$(xcrun --sdk $SDK --show-sdk-path)"
mkdir -p "$WORK" "$PREFIX"

CMAKE_IOS_ARGS=(
	-DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT=$SDK -DCMAKE_OSX_ARCHITECTURES=$ARCH
	-DCMAKE_OSX_DEPLOYMENT_TARGET=$MIN_IOS -DCMAKE_INSTALL_PREFIX="$PREFIX"
	-DCMAKE_PREFIX_PATH="$PREFIX" -DCMAKE_FIND_ROOT_PATH="$PREFIX"
	-DCMAKE_FIND_ROOT_PATH_MODE_LIBRARY=BOTH -DCMAKE_FIND_ROOT_PATH_MODE_INCLUDE=BOTH
	-DCMAKE_FIND_ROOT_PATH_MODE_PACKAGE=BOTH -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=OFF
	-DCMAKE_POSITION_INDEPENDENT_CODE=ON -DCMAKE_POLICY_VERSION_MINIMUM=3.5)

fetch() { # name url tag
	[ -d "$WORK/$1" ] || git clone --depth 1 --branch "$3" "$2" "$WORK/$1"
}

# ---------- OpenSSL ----------
if [ ! -f "$PREFIX/lib/libcrypto.a" ] && [ ! -f "$PREFIX/lib64/libcrypto.a" ]; then
	fetch openssl https://github.com/openssl/openssl.git openssl-3.3.2
	pushd "$WORK/openssl" >/dev/null
	if [ "$TARGET" = "device" ]; then CONF=ios64-xcrun; else CONF=iossimulator-xcrun; fi
	export CROSS_TOP="$(xcrun --sdk $SDK --show-sdk-platform-path)/Developer"
	export CROSS_SDK="$(basename "$SDKROOT")"
	./Configure $CONF no-shared no-tests no-apps no-async -mios-version-min=$MIN_IOS --prefix="$PREFIX" --libdir=lib
	make -j"$JOBS" build_libs && make install_dev
	popd >/dev/null
fi

# Xác định chính xác đường dẫn thư viện OpenSSL vừa cài
OPENSSL_LIB_DIR="$PREFIX/lib"
[ -f "$PREFIX/lib64/libcrypto.a" ] && OPENSSL_LIB_DIR="$PREFIX/lib64"

# ---------- Opus ----------
if [ ! -f "$PREFIX/lib/libopus.a" ]; then
	fetch opus https://github.com/xiph/opus.git v1.5.2
	cmake -S "$WORK/opus" -B "$WORK/opus-b" "${CMAKE_IOS_ARGS[@]}" -DOPUS_BUILD_PROGRAMS=OFF -DOPUS_BUILD_TESTING=OFF
	cmake --build "$WORK/opus-b" -j"$JOBS" && cmake --install "$WORK/opus-b"
fi

# ---------- libevent ----------
if [ ! -f "$PREFIX/lib/libevent_core.a" ]; then
	fetch libevent https://github.com/libevent/libevent.git release-2.1.12-stable
	cmake -S "$WORK/libevent" -B "$WORK/libevent-b" "${CMAKE_IOS_ARGS[@]}" \
		-DEVENT__LIBRARY_TYPE=STATIC -DEVENT__DISABLE_OPENSSL=ON -DEVENT__DISABLE_TESTS=ON \
		-DEVENT__DISABLE_SAMPLES=ON -DEVENT__DISABLE_BENCHMARK=ON -DEVENT__DISABLE_REGRESS=ON
	cmake --build "$WORK/libevent-b" -j"$JOBS" && cmake --install "$WORK/libevent-b"
fi

# ---------- json-c ----------
if [ ! -f "$PREFIX/lib/libjson-c.a" ]; then
	fetch json-c https://github.com/json-c/json-c.git json-c-0.17-20230812
	cmake -S "$WORK/json-c" -B "$WORK/json-c-b" "${CMAKE_IOS_ARGS[@]}" -DBUILD_TESTING=OFF -DBUILD_APPS=OFF -DDISABLE_EXTRA_LIBS=ON
	cmake --build "$WORK/json-c-b" -j"$JOBS" && cmake --install "$WORK/json-c-b"
fi

# ---------- miniupnpc ----------
if [ ! -f "$PREFIX/lib/libminiupnpc.a" ]; then
	fetch miniupnp https://github.com/miniupnp/miniupnp.git miniupnpc_2_2_8
	cmake -S "$WORK/miniupnp/miniupnpc" -B "$WORK/miniupnp-b" "${CMAKE_IOS_ARGS[@]}" \
		-DUPNPC_BUILD_STATIC=ON -DUPNPC_BUILD_SHARED=OFF -DUPNPC_BUILD_TESTS=OFF -DUPNPC_BUILD_SAMPLE=OFF
	cmake --build "$WORK/miniupnp-b" -j"$JOBS" && cmake --install "$WORK/miniupnp-b"
fi

# ---------- curl (có WebSocket thử nghiệm, dùng OpenSSL) ----------
if [ ! -f "$PREFIX/lib/libcurl.a" ]; then
	CURL_SRC="$ROOT/third-party/curl"
	[ -f "$CURL_SRC/CMakeLists.txt" ] || { echo "Thiếu third-party/curl: chạy 'git submodule update --init --recursive' trước"; exit 1; }
	cmake -S "$CURL_SRC" -B "$WORK/curl-b" "${CMAKE_IOS_ARGS[@]}" \
		-DBUILD_CURL_EXE=OFF -DBUILD_TESTING=OFF -DBUILD_STATIC_LIBS=ON -DHTTP_ONLY=ON -DENABLE_WEBSOCKETS=ON \
		-DCURL_USE_OPENSSL=ON -DOPENSSL_ROOT_DIR="$PREFIX" \
		-DOPENSSL_INCLUDE_DIR="$PREFIX/include" \
		-DOPENSSL_CRYPTO_LIBRARY="$OPENSSL_LIB_DIR/libcrypto.a" \
		-DOPENSSL_SSL_LIBRARY="$OPENSSL_LIB_DIR/libssl.a" \
		-DOPENSSL_USE_STATIC_LIBS=TRUE \
		-DCURL_USE_LIBPSL=OFF -DUSE_LIBIDN2=OFF -DCURL_USE_LIBSSH2=OFF -DCURL_DISABLE_LDAP=ON -DCURL_ZLIB=OFF \
		-DUSE_NGHTTP2=OFF -DCURL_BROTLI=OFF -DCURL_ZSTD=OFF
	cmake --build "$WORK/curl-b" -j"$JOBS" && cmake --install "$WORK/curl-b"
fi
echo "Dependencies đã sẵn sàng tại: $PREFIX"
