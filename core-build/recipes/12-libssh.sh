#!/usr/bin/env bash
# libssh 0.12.2 — cliente SSH de Hydra. Contra el OpenSSL y zlib del
# prefijo; sin GSSAPI (no hay Kerberos en el core) ni captura pcap.
source "$(dirname "$0")/../common.sh"

VERSION="0.12.2"
ARCHIVE="libssh-$VERSION.tar.xz"
URL="https://www.libssh.org/files/0.12/$ARCHIVE"
SHA256="49560f677d96e3706a904ac2de1116e25f3680937d51e5c92198fcba4a1c1e9f"

fetch_and_extract "$ARCHIVE" "$URL" "$SHA256" "libssh-$VERSION"
export CFLAGS="$CFLAGS -DS_IWRITE=S_IWUSR"
cmake_build libssh -DCMAKE_C_FLAGS="-DS_IWRITE=S_IWUSR" \
    -DWITH_OPENSSL=ON \
    -DOPENSSL_ROOT_DIR="$PREFIX" \
    -DWITH_ZLIB=ON \
    -DWITH_GSSAPI=OFF \
    -DWITH_PCAP=OFF \
    -DWITH_GCRYPT=OFF \
    -DWITH_MBEDTLS=OFF \
    -DWITH_EXAMPLES=OFF \
    -DUNIT_TESTING=OFF
drop_shared libssh
test -f "$PREFIX/lib/libssh.a"
echo "libssh $VERSION instalado en $PREFIX"
