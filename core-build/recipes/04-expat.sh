#!/usr/bin/env bash
# expat 2.11.0 — parser XML (apr-util/Subversion).
source "$(dirname "$0")/../common.sh"

VERSION="2.11.0"
ARCHIVE="expat-$VERSION.tar.gz"
URL="https://github.com/libexpat/libexpat/releases/download/R_2_11_0/$ARCHIVE"
SHA256="b3e3fcbb629e4d357a9cc0af5b146b85959bcf1cefe87e529d2c0a9234be737f"

fetch_and_extract "$ARCHIVE" "$URL" "$SHA256" "expat-$VERSION"
cmake_build expat \
    -DEXPAT_SHARED_LIBS=OFF \
    -DEXPAT_BUILD_TOOLS=OFF \
    -DEXPAT_BUILD_EXAMPLES=OFF \
    -DEXPAT_BUILD_TESTS=OFF \
    -DEXPAT_BUILD_DOCS=OFF
drop_shared libexpat
test -f "$PREFIX/lib/libexpat.a"
echo "expat $VERSION instalado en $PREFIX"
