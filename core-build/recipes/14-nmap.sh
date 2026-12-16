#!/usr/bin/env bash
source "$(dirname "$0")/../common.sh"
VERSION="7.992"; ARCHIVE="nmap-$VERSION.tar.bz2"
URL="https://nmap.org/dist/$ARCHIVE"
SHA256="0c12660eddbf7eabeff6996cb0c044a4eadf2bb0c6fbcb340d6cf72b1caee402"
fetch_and_extract "$ARCHIVE" "$URL" "$SHA256" "nmap-$VERSION"
cd "$SRC_DIR"
sed -i 's/IN6_IS_ADDR_UNSPECIFIED(&entry->route_gw.addr_ip6)/(!memcmp(\&entry->route_gw.addr_ip6, "\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00", 16))/' libdnet-stripped/src/route-linux.c || true
./configure --host="$TARGET" --prefix="$PREFIX/tools/nmap" \
  --without-zenmap --without-ndiff --without-ncat --without-nping \
  --with-libpcap="$PREFIX" --with-libpcre="$PREFIX" --with-openssl="$PREFIX" \
  --with-libssh2=included --with-libz="$PREFIX" --with-liblua=included \
  ac_cv_prog_cc_works=yes || ./configure --host="$TARGET" --prefix="$PREFIX/tools/nmap" --without-zenmap --without-ndiff --without-ncat --without-nping --with-libpcap=included --with-libpcre=included --without-openssl --with-liblua=included
make -j"$JOBS"
make install
test -f "$PREFIX/tools/nmap/bin/nmap"
echo "nmap $VERSION OK"
