#!/usr/bin/env bash
# Codigo propio: common + daemon (forks Dujani, ramas fase1/fase2),
# handlers y cliente JNI de este repo, arpspoof propio sobre libnet/libpcap.
source "$(dirname "$0")/../common.sh"
REPO="$(cd "$CORE_BUILD_DIR/.." && pwd)"
cd "$WORK_DIR"
[ -d common ] || git clone -q --depth 1 -b fix/fase1-criticos-common https://github.com/Dujani/common.git common
[ -d daemon ] || git clone -q --depth 1 -b fix/fase2-coordinada https://github.com/Dujani/daemon.git daemon
INC="-I$WORK_DIR/common/include -I$WORK_DIR/common/src -I$WORK_DIR/common/include/csploit -I$WORK_DIR/daemon -I$REPO/cSploitHandlers -I$PREFIX/include"
mkdir -p "$PREFIX/lib" "$PREFIX/handlers" "$PREFIX/tools/arpspoof"
# common estatica
rm -f "$WORK_DIR"/common-*.o
for f in "$WORK_DIR"/common/src/*.c; do
  $CC $CFLAGS $INC -c "$f" -o "$WORK_DIR/common-$(basename "$f" .c).o"
done
$AR rcs "$PREFIX/lib/libcSploitCommon.a" "$WORK_DIR"/common-*.o
# daemon
$CC $CFLAGS $INC "$WORK_DIR"/daemon/*.c -o "$PREFIX/cSploitd" \
  "$PREFIX/lib/libcSploitCommon.a" -ldl -lm
test -f "$PREFIX/cSploitd"
# handlers .so (raw/blind quedan tras allowlist del daemon fase2)
for f in "$REPO"/cSploitHandlers/*.c; do
  name="$(basename "$f" .c)"
  $CC $CFLAGS $INC -DCSPLOIT_HANDLER_ABI_VERSION=2 -shared "$f" -o "$PREFIX/handlers/$name.so" \
    "$PREFIX/lib/libcSploitCommon.a" -lm || echo "handler $name FALLO"
done
ls "$PREFIX/handlers/"
# cliente JNI
JNI_INC="$(find "$NDK" -name jni.h -path '*sysroot*' | head -1 | xargs dirname)"
$CC $CFLAGS $INC -I"$JNI_INC" "-D_U_=__attribute__((unused))" -shared "$REPO"/cSploitClient/*.c \
  -o "$PREFIX/lib/libcSploitClient.so" "$PREFIX/lib/libcSploitCommon.a" -llog -lm
test -f "$PREFIX/lib/libcSploitClient.so"
# arpspoof propio
$CC $CFLAGS -I"$PREFIX/include" "$CORE_BUILD_DIR/own/arpspoof.c" \
  -o "$PREFIX/tools/arpspoof/arpspoof" "$PREFIX/lib/libnet.a" "$PREFIX/lib/libpcap.a" -lm
test -f "$PREFIX/tools/arpspoof/arpspoof"
echo "own OK"
