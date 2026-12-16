#!/usr/bin/env bash
# libnet 1.3 — construcción/inyección de paquetes (Ettercap/arpspoof).
# Al cruzar hay que decirle la capa de enlace y el endianness: sus tests
# de configure no pueden ejecutar binarios arm64 en el host.
source "$(dirname "$0")/../common.sh"

VERSION="1.3"
ARCHIVE="libnet-$VERSION.tar.gz"
URL="https://github.com/libnet/libnet/releases/download/v$VERSION/$ARCHIVE"
SHA256="ad1e2dd9b500c58ee462acd839d0a0ea9a2b9248a1287840bc601e774fb6b28f"

fetch_and_extract "$ARCHIVE" "$URL" "$SHA256" "libnet-$VERSION"
export ac_cv_libnet_endianess=lil
export libnet_cv_have_packet_socket=yes
autotools_build \
    --with-link-layer=linux
drop_shared libnet
test -f "$PREFIX/lib/libnet.a"
echo "libnet $VERSION instalado en $PREFIX"
