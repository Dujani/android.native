#!/usr/bin/env bash
source "$(dirname "$0")/../common.sh"
VERSION="0.8.5.2"; ARCHIVE="ettercap-$VERSION.tar.gz"
URL="https://github.com/Ettercap/ettercap/releases/download/v$VERSION/$ARCHIVE"
SHA256="ea126104cafca590dc138fdf9bc8bac06e7fab70296ec5f2c7b356fd038745af"
fetch_and_extract "$ARCHIVE" "$URL" "$SHA256" "ettercap-$VERSION"
cmake_build ettercap \
  -DENABLE_GTK=OFF -DENABLE_CURSES=OFF -DENABLE_PLUGINS=ON \
  -DENABLE_IPV6=ON -DBUNDLED_LIBS=OFF \
  -DCMAKE_INSTALL_PREFIX="$PREFIX/tools/ettercap"
test -f "$PREFIX/tools/ettercap/bin/ettercap" || test -f "$PREFIX/tools/ettercap/sbin/ettercap"
echo "ettercap $VERSION OK"
