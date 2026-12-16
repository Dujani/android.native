#!/usr/bin/env bash
# curl 8.24.0 — libcurl (Ettercap/Hydra/Subversion). Solo la librería,
# estática, contra el OpenSSL/zlib/c-ares/libidn2 de este mismo prefijo.
# Sin LDAP (no hay OpenLDAP en la tanda 1), sin libpsl/brotli/zstd/nghttp2
# (piezas no incluidas todavía; se activarán cuando entren en el core).
# CA: se apunta al almacén de Android; aun así el consumidor debe fijar
# su bundle/ruta de CA al usarlo (ver README).
source "$(dirname "$0")/../common.sh"

VERSION="8.24.0"
ARCHIVE="curl-$VERSION.tar.gz"
URL="https://curl.se/download/$ARCHIVE"
SHA256="879678355aba249bff88332d297dae28c606dbd435720faa52d166c2abf15ef4"

fetch_and_extract "$ARCHIVE" "$URL" "$SHA256" "curl-$VERSION"
cmake_build curl \
    -DBUILD_CURL_EXE=OFF \
    -DBUILD_STATIC_LIBS=ON \
    -DBUILD_TESTING=OFF \
    -DCURL_BUILD_TESTS=OFF \
    -DCURL_USE_OPENSSL=ON \
    -DOPENSSL_ROOT_DIR="$PREFIX" \
    -DENABLE_ARES=ON \
    -DCURL_USE_LIBIDN2=ON \
    -DCURL_USE_LIBPSL=OFF \
    -DUSE_NGHTTP2=OFF \
    -DCURL_BROTLI=OFF \
    -DCURL_ZSTD=OFF \
    -DCURL_USE_LIBSSH2=OFF \
    -DCURL_USE_LIBSSH=OFF \
    -DCURL_DISABLE_LDAP=ON \
    -DCURL_DISABLE_LDAPS=ON \
    -DENABLE_IPV6=ON \
    -DCURL_CA_PATH=/system/etc/security/cacerts
drop_shared libcurl
test -f "$PREFIX/lib/libcurl.a"
echo "curl $VERSION instalado en $PREFIX"
