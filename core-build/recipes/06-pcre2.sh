#!/usr/bin/env bash
# PCRE2 10.50 — sustituye a PCRE1 (EOL desde 2021) para Ettercap/Hydra.
# Solo la librería de 8 bits con Unicode; JIT desactivado a propósito:
# en Android el JIT exige memoria ejecutable (W^X) y no compensa aquí.
source "$(dirname "$0")/../common.sh"

VERSION="10.50"
ARCHIVE="pcre2-$VERSION.tar.gz"
URL="https://github.com/PCRE2Project/pcre2/releases/download/pcre2-$VERSION/$ARCHIVE"
SHA256="6b82c13aec938cc8187e31d067277160ebd2262524c3ecd2dbf392511d623e4d"

fetch_and_extract "$ARCHIVE" "$URL" "$SHA256" "pcre2-$VERSION"
cmake_build pcre2 \
    -DPCRE2_BUILD_PCRE2_8=ON \
    -DPCRE2_BUILD_PCRE2_16=OFF \
    -DPCRE2_BUILD_PCRE2_32=OFF \
    -DBUILD_STATIC_LIBS=ON \
    -DPCRE2_BUILD_TESTS=OFF \
    -DPCRE2_BUILD_PCRE2GREP=OFF \
    -DPCRE2_SUPPORT_JIT=OFF \
    -DPCRE2_SUPPORT_UNICODE=ON
drop_shared libpcre2-8
test -f "$PREFIX/lib/libpcre2-8.a"
echo "pcre2 $VERSION instalado en $PREFIX"
