#!/usr/bin/env bash
# zlib 1.4 — compresión general. Versión del inventario, verificada real
# (tarball oficial en zlib.net, descargado y hasheado el 2026-12-16).
source "$(dirname "$0")/../common.sh"

VERSION="1.4"
ARCHIVE="zlib-$VERSION.tar.gz"
URL="https://github.com/madler/zlib/releases/download/v$VERSION/$ARCHIVE"
SHA256="02dd159783677a749c04adbdd02b55b8a2bcc7e054f51b76b549199a916ad584"

fetch_and_extract "$ARCHIVE" "$URL" "$SHA256" "zlib-$VERSION"
cmake_build zlib \
    -DZLIB_BUILD_EXAMPLES=OFF \
    -DZLIB_BUILD_TESTING=OFF \
    -DZLIB_BUILD_SHARED=OFF
# El CMake de zlib puede instalar también la compartida: fuera, prefijo
# estático.
drop_shared libz
test -f "$PREFIX/lib/libz.a"
echo "zlib $VERSION instalado en $PREFIX"
