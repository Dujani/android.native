#!/usr/bin/env bash
# libffi 3.8.3: lo necesitan las gemas ffi y fiddle de MSF.
source "$(dirname "$0")/../common.sh"
VERSION="3.8.3"; ARCHIVE="libffi-$VERSION.tar.gz"
URL="https://github.com/libffi/libffi/releases/download/v$VERSION/$ARCHIVE"
SHA256="ec4eced49619165c5a18a66b00a0a501250e74eb1b0e7b6547c8beabf95a98e2"
fetch_and_extract "$ARCHIVE" "$URL" "$SHA256" "libffi-$VERSION"
cd "$SRC_DIR"
./configure --host="$TARGET" --prefix="$PREFIX" \
  --disable-shared --enable-static --disable-docs
make -j"$JOBS"
make install
test -f "$PREFIX/lib/libffi.a"
echo "libffi $VERSION OK"
