#!/usr/bin/env bash
# libidn2 2.3.8 — IDNA2008/TR46; sustituye a libidn1 (curl/Subversion).
# El inventario decía «2.3.x»: 2.3.8 es la última real en ftp.gnu.org
# (verificado en el listado el 2026-12-16).
# --with-included-libunistring: usa el subconjunto de libunistring que el
# propio tarball trae, sin arrastrar otra pieza; sin libiconv externo
# (bionic no lo trae como librería enlazable en API 24).
source "$(dirname "$0")/../common.sh"

VERSION="2.3.8"
ARCHIVE="libidn2-$VERSION.tar.gz"
URL="https://ftp.gnu.org/gnu/libidn/$ARCHIVE"
SHA256="f557911bf6171621e1f72ff35f5b1825bb35b52ed45325dcdee931e5d3c0787a"

fetch_and_extract "$ARCHIVE" "$URL" "$SHA256" "libidn2-$VERSION"
autotools_build \
    --with-included-libunistring \
    --without-libiconv-prefix \
    --disable-nls \
    --disable-doc
drop_shared libidn2
test -f "$PREFIX/lib/libidn2.a"
echo "libidn2 $VERSION instalado en $PREFIX"
