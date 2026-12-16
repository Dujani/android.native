#!/usr/bin/env bash
# libpcap 1.11.1 — captura de paquetes (tcpdump/Ettercap/Nmap).
# Backend Linux PF_PACKET; sin USB/Bluetooth/RDMA/netmap/DPDK/rpcap ni
# libnl/dbus: en Android no existen y solo añaden dependencias.
source "$(dirname "$0")/../common.sh"

VERSION="1.11.1"
ARCHIVE="libpcap-$VERSION.tar.gz"
URL="https://www.tcpdump.org/release/$ARCHIVE"
SHA256="7985b1d20ff82c1e384115038046e0b15034648c6f45c92e08601d4ee1b369ed"

fetch_and_extract "$ARCHIVE" "$URL" "$SHA256" "libpcap-$VERSION"
autotools_build \
    --with-pcap=linux \
    --without-libnl \
    --disable-dbus \
    --disable-rdma \
    --disable-bluetooth \
    --disable-usb \
    --disable-netmap \
    --without-dpdk \
    --disable-remote
drop_shared libpcap
test -f "$PREFIX/lib/libpcap.a"
echo "libpcap $VERSION instalado en $PREFIX"
