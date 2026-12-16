#!/usr/bin/env bash
source "$(dirname "$0")/../common.sh"
VERSION="1.18"; ARCHIVE="libiconv-$VERSION.tar.gz"
URL="https://ftp.gnu.org/pub/gnu/libiconv/$ARCHIVE"
SHA256="3b08f5f4f9b4eb82f151a7040bfd6fe6c6fb922efe4b1659c66ea933276965e8"
fetch_and_extract "$ARCHIVE" "$URL" "$SHA256" "libiconv-$VERSION"
autotools_build --disable-shared --enable-static --disable-rpath
drop_shared iconv || true
test -f "$PREFIX/lib/libiconv.a"
echo "libiconv $VERSION OK"
