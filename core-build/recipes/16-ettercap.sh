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
cmake_build ettercap -DCMAKE_SHARED_LINKER_FLAGS="-Wl,-z,undefs" -DCMAKE_MODULE_LINKER_FLAGS="-Wl,-z,undefs" \
  -DENABLE_GTK=OFF -DENABLE_GEOIP=OFF -DHAVE_RESOLV=c -DENABLE_CURSES=OFF -DENABLE_PLUGINS=ON \
  -DENABLE_IPV6=ON -DBUNDLED_LIBS=OFF \
  -DCMAKE_INSTALL_PREFIX="$PREFIX/tools/ettercap"
test -f "$PREFIX/tools/ettercap/bin/ettercap" || test -f "$PREFIX/tools/ettercap/sbin/ettercap"
echo "ettercap $VERSION OK"
