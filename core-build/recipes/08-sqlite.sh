#!/usr/bin/env bash
# SQLite 3.55.0 — amalgamación oficial de un solo archivo (Subversion/Ruby).
# Se compila sqlite3.c directamente con el Clang del NDK.
source "$(dirname "$0")/../common.sh"

VERSION="3.55.0"
# La amalgamación numera la versión como 3550000 y cuelga del año de release.
ARCHIVE="sqlite-amalgamation-3550000.zip"
URL="https://www.sqlite.org/2026/$ARCHIVE"
SHA256="c3408626159420e3096ff78825648787eb92e3e1250ecbae1ea096cfeb1fd782"

fetch_and_extract "$ARCHIVE" "$URL" "$SHA256" "sqlite-amalgamation-3550000"
cd "$SRC_DIR"
# shellcheck disable=SC2086
"$CC" $CFLAGS $CPPFLAGS \
    -DSQLITE_THREADSAFE=1 \
    -DSQLITE_ENABLE_FTS5 \
    -DSQLITE_ENABLE_RTREE \
    -DSQLITE_ENABLE_COLUMN_METADATA \
    -DSQLITE_ENABLE_MATH_FUNCTIONS \
    -DSQLITE_SECURE_DELETE \
    -c sqlite3.c -o sqlite3.o
"$AR" rcs "$PREFIX/lib/libsqlite3.a" sqlite3.o
"$RANLIB" "$PREFIX/lib/libsqlite3.a"
install -m 644 sqlite3.h sqlite3ext.h "$PREFIX/include/"
cat > "$PREFIX/lib/pkgconfig/sqlite3.pc" <<EOF
prefix=$PREFIX
exec_prefix=\${prefix}
libdir=\${exec_prefix}/lib
includedir=\${prefix}/include

Name: SQLite
Description: SQL database engine (amalgamation)
Version: $VERSION
Libs: -L\${libdir} -lsqlite3
Libs.private: -lm
Cflags: -I\${includedir}
EOF
test -f "$PREFIX/lib/libsqlite3.a"
echo "sqlite $VERSION instalado en $PREFIX"
