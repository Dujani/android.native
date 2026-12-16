#!/usr/bin/env bash
# OpenSSL 3.5.10 (rama LTS 3.5) — TLS de todo el core. Se fija la LTS y no
# la 4.x: varias piezas del ecosistema aún no compilan contra 4.x (ver
# inventario). Configure oficial android-arm64; requiere perl en el host.
source "$(dirname "$0")/../common.sh"

VERSION="3.5.10"
ARCHIVE="openssl-$VERSION.tar.gz"
URL="https://github.com/openssl/openssl/releases/download/openssl-$VERSION/$ARCHIVE"
SHA256="809c73022dfbda5dc7c6c6908cb838d59cbbace61c02f4e6b5cbf0b3c456ca03"

fetch_and_extract "$ARCHIVE" "$URL" "$SHA256" "openssl-$VERSION"
cd "$SRC_DIR"
# Configure busca el compilador del NDK en el PATH.
mkdir -p "$WORK_DIR/fakebin"
ln -sf "$CC" "$WORK_DIR/fakebin/aarch64-linux-android-gcc"
ln -sf "$CXX" "$WORK_DIR/fakebin/aarch64-linux-android-g++"
export PATH="$WORK_DIR/fakebin:$TOOLCHAIN/bin:$PATH"
export ANDROID_NDK_ROOT="$NDK" CROSS_COMPILE="$WORK_DIR/fakebin/aarch64-linux-android-"
./Configure android-arm64 --cross-compile-prefix="$WORK_DIR/fakebin/aarch64-linux-android-" \
    -D__ANDROID_API__="$ANDROID_API" \
    --prefix="$PREFIX" \
    --openssldir="$PREFIX/ssl" \
    --libdir=lib \
    no-shared \
    no-tests \
    no-docs
make -j"$JOBS" build_libs
# install_dev: cabeceras, librerías estáticas y .pc, sin binarios ni man.
make install_dev
test -f "$PREFIX/lib/libssl.a"
test -f "$PREFIX/lib/libcrypto.a"
echo "openssl $VERSION instalado en $PREFIX"
