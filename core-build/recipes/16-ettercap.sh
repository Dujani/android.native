#!/usr/bin/env bash
source "$(dirname "$0")/../common.sh"
VERSION="0.8.5.2"; ARCHIVE="ettercap-$VERSION.tar.gz"
URL="https://github.com/Ettercap/ettercap/releases/download/v$VERSION/$ARCHIVE"
SHA256="ea126104cafca590dc138fdf9bc8bac06e7fab70296ec5f2c7b356fd038745af"
fetch_and_extract "$ARCHIVE" "$URL" "$SHA256" "ettercap-$VERSION"
sed -i 's/Operating system not supported/Android soportado via parche core-build/' "$SRC_DIR/cmake/Modules/EttercapOSTest.cmake" || true
grep -rl 'CMAKE_SYSTEM_NAME' "$SRC_DIR/cmake/Modules/EttercapOSTest.cmake" >/dev/null && sed -i 's/message(FATAL_ERROR/message(STATUS/g' "$SRC_DIR/cmake/Modules/EttercapOSTest.cmake" || true
sed -i 's/#define CANCELLATION_POINT().*/#define CANCELLATION_POINT() ((void)0) \/* bionic sin pthread_testcancel *\//' "$SRC_DIR/include/ec_threads.h" || true
grep -rlE 'pthread_(cancel|setcancelstate|setcanceltype)' "$SRC_DIR/src" "$SRC_DIR/include" | xargs sed -i -E 's/pthread_(cancel|setcancelstate|setcanceltype)\([^;]*\)/((void)0)/g' || true
export CFLAGS="$CFLAGS -DPTHREAD_CANCEL_DISABLE=0 -DPTHREAD_CANCEL_ENABLE=1 -DPTHREAD_CANCEL_ASYNCHRONOUS=1 -DPTHREAD_CANCEL_DEFERRED=0"
grep -rl 'no-undefined' "$SRC_DIR" --include='*.cmake' --include='CMakeLists.txt' | xargs sed -i 's/-Wl,--no-undefined//g' || true
sed -i '1i void http_create_ident(void *, void *);' "$SRC_DIR/plug-ins/sslstrip/sslstrip.c" || true
grep -rlE 'CMAKE_SYSTEM_NAME.*(Linux|Android)' "$SRC_DIR" --include='CMakeLists.txt' --include='*.cmake' | xargs sed -i 's/STREQUAL "Linux"/MATCHES "Linux|Android"/g; s/STREQUAL Linux/MATCHES "Linux|Android"/g' 2>/dev/null || true
cat > "$WORK_DIR/ettercap-os-stub.c" <<'STUB'
#include <string.h>
#include <unistd.h>
#include <sys/ioctl.h>
#include <sys/socket.h>
#include <net/if.h>
int get_iface_mtu(const char *iface) {
  int fd = socket(AF_INET, SOCK_DGRAM, 0);
  if (fd < 0) return 1500;
  struct ifreq ifr; memset(&ifr, 0, sizeof(ifr));
  strncpy(ifr.ifr_name, iface, IFNAMSIZ - 1);
  int mtu = (ioctl(fd, SIOCGIFMTU, &ifr) == 0) ? ifr.ifr_mtu : 1500;
  close(fd);
  return mtu;
}
STUB
$CC $CFLAGS -c "$WORK_DIR/ettercap-os-stub.c" -o "$WORK_DIR/ettercap-os-stub.o"
cmake_build ettercap -DCMAKE_EXE_LINKER_FLAGS="-Wl,-z,undefs $PREFIX/lib/libcares.a $PREFIX/lib/libidn2.a $WORK_DIR/ettercap-os-stub.o" -DCMAKE_SHARED_LINKER_FLAGS="-Wl,-z,undefs" -DCMAKE_MODULE_LINKER_FLAGS="-Wl,-z,undefs" \
  -DENABLE_GTK=OFF -DENABLE_GEOIP=OFF -DHAVE_RESOLV=c -DENABLE_CURSES=OFF -DENABLE_PLUGINS=ON \
  -DENABLE_IPV6=ON -DBUNDLED_LIBS=OFF \
  -DCMAKE_INSTALL_PREFIX="$PREFIX/tools/ettercap"
test -f "$PREFIX/tools/ettercap/bin/ettercap" || test -f "$PREFIX/tools/ettercap/sbin/ettercap"
echo "ettercap $VERSION OK"
