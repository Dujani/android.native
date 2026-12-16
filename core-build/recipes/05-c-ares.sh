#!/usr/bin/env bash
# c-ares 1.34.9 — DNS asíncrono (curl/nmap).
source "$(dirname "$0")/../common.sh"

VERSION="1.34.9"
ARCHIVE="c-ares-$VERSION.tar.gz"
URL="https://github.com/c-ares/c-ares/releases/download/v$VERSION/$ARCHIVE"
SHA256="9364b70a12eb59a06830fb488d9357f90100dff0d98b23ea3593a183d43e6f2f"

fetch_and_extract "$ARCHIVE" "$URL" "$SHA256" "c-ares-$VERSION"
cmake_build c-ares \
    -DCARES_STATIC=ON \
    -DCARES_SHARED=OFF \
    -DCARES_BUILD_TOOLS=OFF \
    -DCARES_BUILD_TESTS=OFF \
    -DCARES_INSTALL=ON
drop_shared libcares
test -f "$PREFIX/lib/libcares.a"
echo "c-ares $VERSION instalado en $PREFIX"
