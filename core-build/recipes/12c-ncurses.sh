#!/usr/bin/env bash
source "$(dirname "$0")/../common.sh"
VERSION="6.6"; ARCHIVE="ncurses-$VERSION.tar.gz"
URL="https://ftp.gnu.org/pub/gnu/ncurses/$ARCHIVE"
SHA256="355b4cbbed880b0381a04c46617b7656e362585d52e9cf84a67e2009b749ff11"
fetch_and_extract "$ARCHIVE" "$URL" "$SHA256" "ncurses-$VERSION"
autotools_build --without-shared --with-normal --without-debug \
  --without-ada --without-cxx --without-cxx-binding --without-manpages \
  --without-tests --disable-stripping --with-fallbacks=xterm,linux,vt100 \
  --enable-widec
ls "$PREFIX/lib/" | grep curses || true
test -f "$PREFIX/include/curses.h" || test -f "$PREFIX/include/ncursesw/curses.h"
for h in curses.h term.h termcap.h unctrl.h; do ln -sfn "ncursesw/$h" "$PREFIX/include/$h" 2>/dev/null || true; done
ln -sfn libncursesw.a "$PREFIX/lib/libcurses.a" 2>/dev/null || true
ln -sfn libncursesw.a "$PREFIX/lib/libncurses.a" 2>/dev/null || true
echo "ncurses $VERSION OK"
