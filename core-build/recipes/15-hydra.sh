#!/usr/bin/env bash
# Hydra sin modulos muertos: fuera firebird, ncp (Novell, retirado), bdb, odbc, svn.
source "$(dirname "$0")/../common.sh"
VERSION="9.9"; ARCHIVE="hydra-$VERSION.tar.gz"
URL="https://github.com/vanhauser-thc/thc-hydra/archive/refs/tags/v$VERSION.tar.gz"
SHA256="aa0cac9797a745f38dc2ba580f00af7c695d46b9cf1ced6a1ae8e62ccd999f0d"
fetch_and_extract "$ARCHIVE" "$URL" "$SHA256" "thc-hydra-$VERSION"
cd "$SRC_DIR"
export LIBS="-L$PREFIX/lib"
./configure --prefix="$PREFIX/tools/hydra" \
  --with-ssl="$PREFIX" --with-pcre="$PREFIX" \
  --with-postgres="$PREFIX" \
  --disable-firebird --disable-ncp --disable-oracle --disable-afp \
  --disable-svn --disable-odbc || true
sed -i 's|-L/usr/lib||g; s|-L/usr/local/lib||g; s|-L/lib/x86_64-linux-gnu||g; s|-L/lib ||g; s|-I/usr/include||g; s|-I/usr/local/include||g; s| /mysql||g; s| /postgresql||g' Makefile hydra*.mk 2>/dev/null || true
# Modulo postgres con libpq estatico del prefijo (12d-libpq).
grep -q 'hydra-postgres' Makefile || echo "AVISO: sin hydra-postgres en Makefile"
sed -i "s|-lpq|-L$PREFIX/lib -Wl,--start-group -lpq -lpq-oauth -lpgcommon -lpgcommon_shlib -lpgport -Wl,--end-group -lcurl -lcares -lidn2 -lz -lssl -lcrypto|g" Makefile hydra*.mk 2>/dev/null || true
make -j"$JOBS" hydra || make -j"$JOBS"
mkdir -p "$PREFIX/tools/hydra"
cp hydra "$PREFIX/tools/hydra/hydra"
test -f "$PREFIX/tools/hydra/hydra"
echo "hydra $VERSION OK"
