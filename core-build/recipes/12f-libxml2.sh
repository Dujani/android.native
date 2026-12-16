#!/usr/bin/env bash
# libxml2 2.15.4 + libxslt 1.1.43: los necesita la gema nokogiri de MSF
# con --use-system-libraries (el vendored de mini_portile no cruza bien).
source "$(dirname "$0")/../common.sh"
VERSION="2.15.4"; ARCHIVE="libxml2-$VERSION.tar.xz"
URL="https://download.gnome.org/sources/libxml2/2.15/$ARCHIVE"
SHA256="98087fd181d9070724f3fbc65c7377db03038eb92bd882374daff44940138821"
fetch_and_extract "$ARCHIVE" "$URL" "$SHA256" "libxml2-$VERSION"
cd "$SRC_DIR"
./configure --host="$TARGET" --prefix="$PREFIX" \
  --disable-shared --enable-static --without-python --without-icu \
  --without-lzma --with-zlib="$PREFIX" --with-iconv="$PREFIX"
make -j"$JOBS"
make install
test -f "$PREFIX/lib/libxml2.a"
XVERSION="1.1.43"; XARCHIVE="libxslt-$XVERSION.tar.xz"
fetch_and_extract "$XARCHIVE" \
  "https://download.gnome.org/sources/libxslt/1.1/$XARCHIVE" \
  "5a3d6b383ca5afc235b171118e90f5ff6aa27e9fea3303065231a6d403f0183a" \
  "libxslt-$XVERSION"
cd "$SRC_DIR"
./configure --host="$TARGET" --prefix="$PREFIX" \
  --disable-shared --enable-static --without-python --without-crypto \
  --with-libxml-prefix="$PREFIX"
make -j"$JOBS"
make install
test -f "$PREFIX/lib/libxslt.a"
echo "libxml2 $VERSION + libxslt $XVERSION OK"
