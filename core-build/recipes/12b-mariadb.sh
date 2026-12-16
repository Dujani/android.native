#!/usr/bin/env bash
# MariaDB Connector/C sustituye libmysqlclient muerto (modulo mysql Hydra).
source "$(dirname "$0")/../common.sh"
VERSION="3.4.12"; ARCHIVE="mariadb-$VERSION.tar.gz"
URL="https://github.com/mariadb-corporation/mariadb-connector-c/archive/refs/tags/v$VERSION.tar.gz"
SHA256="afcd5365edf3e50cf008bc83ad75e16f414229636560d963d5bbbe08a6bf5a65"
fetch_and_extract "$ARCHIVE" "$URL" "$SHA256" "mariadb-connector-c-$VERSION"
cmake_build mariadb -DWITH_SSL=OPENSSL -DWITH_ZLIB=SYSTEM \
  -DCLIENT_PLUGIN_DIALOG=OFF -DCLIENT_PLUGIN_CACHING_SHA2_PASSWORD=OFF \
  -DCLIENT_PLUGIN_SHA256_PASSWORD=OFF -DCLIENT_PLUGIN_MYSQL_CLEAR_PASSWORD=OFF \
  -DWITH_UNIT_TESTS=OFF -DWITH_CURL=OFF
ln -sfn mariadb "$PREFIX/include/mysql"
ln -sfn mariadb/libmariadbclient.a "$PREFIX/lib/libmysqlclient.a" 2>/dev/null || true || true
ls "$PREFIX/lib/" | grep -i maria || true
echo "mariadb-connector-c $VERSION OK"
