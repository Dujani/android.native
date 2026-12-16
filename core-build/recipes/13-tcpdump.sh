#!/usr/bin/env bash
source "$(dirname "$0")/../common.sh"
VERSION="4.99.7"; ARCHIVE="tcpdump-$VERSION.tar.gz"
URL="https://www.tcpdump.org/release/$ARCHIVE"
SHA256="8be364e28d3b745ef1459b385cd2f4bc0e1ebad7a5d2ebdf70071d6c9b5b9a54"
fetch_and_extract "$ARCHIVE" "$URL" "$SHA256" "tcpdump-$VERSION"
autotools_build --without-crypto --disable-smb
mkdir -p "$PREFIX/tools/tcpdump"
cp "$SRC_DIR/tcpdump" "$PREFIX/tools/tcpdump/tcpdump" 2>/dev/null || cp "$PREFIX/sbin/tcpdump" "$PREFIX/tools/tcpdump/tcpdump" || cp "$PREFIX/bin/tcpdump" "$PREFIX/tools/tcpdump/tcpdump"
test -f "$PREFIX/tools/tcpdump/tcpdump"
echo "tcpdump $VERSION OK"
