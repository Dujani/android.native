#!/usr/bin/env bash
# libpq (cliente PostgreSQL) 19.0, estable actual, solo cliente:
# sin servidor, sin ICU/readline/ldap/gssapi. Meson cruzado NDK.
# Lo usa el modulo postgres de Hydra y la gema pg de MSF.
source "$(dirname "$0")/../common.sh"
VERSION="19.0"; ARCHIVE="postgresql-$VERSION.tar.gz"
URL="https://ftp.postgresql.org/pub/source/v$VERSION/$ARCHIVE"
SHA256="763a0da85d78278db309b7fdc63dc7f980b256507a97384f074a6c78dd6d926a"
fetch_and_extract "$ARCHIVE" "$URL" "$SHA256" "postgresql-$VERSION"
cd "$SRC_DIR"
# bionic no tiene nl_langinfo_l: codeset fijo UTF-8 (como en Ruby).
sed -i 's/nl_langinfo_l(CODESET, loc)/"UTF-8"/g' src/port/chklocale.c
command -v meson >/dev/null || { echo "falta meson en el host"; exit 1; }
command -v ninja >/dev/null || { echo "falta ninja en el host"; exit 1; }
cat > "$WORK_DIR/android-cross.ini" <<EOF
[binaries]
c = '$CC'
cpp = '$CXX'
ar = '$AR'
ranlib = '$RANLIB'
strip = '$STRIP'
pkg-config = 'pkg-config'
[host_machine]
system = 'android'
cpu_family = 'aarch64'
cpu = 'aarch64'
endian = 'little'
[built-in options]
c_args = ['-I$PREFIX/include']
c_link_args = ['-L$PREFIX/lib']
prefix = '$PREFIX'
libdir = 'lib'
includedir = 'include'
[properties]
needs_exe_wrapper = true
EOF
rm -rf build-android
meson setup build-android --cross-file "$WORK_DIR/android-cross.ini" \
  --buildtype=release \
  -Dssl=openssl -Dgssapi=disabled -Dldap=disabled -Dicu=disabled \
  -Dreadline=disabled -Dzlib=disabled -Dlibxml=disabled \
  -Dlibxslt=disabled -Dllvm=disabled -Dplperl=disabled \
  -Dplpython=disabled -Dpltcl=disabled -Dnls=disabled \
  -Ddocs=disabled -Dextra_include_dirs="$PREFIX/include" \
  -Dextra_lib_dirs="$PREFIX/lib"
# Solo cliente: libpq + comunes. Nada de servidor.
ninja -C build-android -j"$JOBS" \
  src/interfaces/libpq/libpq.a \
  src/common/libpgcommon.a \
  src/port/libpgport.a \
  src/common/libpgcommon_shlib.a \
  src/interfaces/libpq-oauth/libpq-oauth.a
mkdir -p "$PREFIX/lib" "$PREFIX/include"
cp build-android/src/interfaces/libpq/libpq.a "$PREFIX/lib/"
cp build-android/src/common/libpgcommon.a "$PREFIX/lib/"
cp build-android/src/port/libpgport.a "$PREFIX/lib/"
cp build-android/src/common/libpgcommon_shlib.a "$PREFIX/lib/"
cp build-android/src/interfaces/libpq-oauth/libpq-oauth.a "$PREFIX/lib/" 2>/dev/null || true
cp src/interfaces/libpq/libpq-fe.h src/interfaces/libpq/libpq-events.h \
   "$PREFIX/include/"
mkdir -p "$PREFIX/include/libpq"
cp src/interfaces/libpq/*.h "$PREFIX/include/libpq/"
cp src/include/libpq/libpq-fs.h "$PREFIX/include/libpq/"
cp src/include/pg_config_manual.h "$PREFIX/include/" 2>/dev/null || true
cp build-android/src/include/pg_config.h "$PREFIX/include/" 2>/dev/null || true
cp src/include/postgres_ext.h "$PREFIX/include/" 2>/dev/null || true
cp src/include/postgres_ext.h "$PREFIX/include/" 2>/dev/null || true
cp build-android/src/include/pg_config.h "$PREFIX/include/" 2>/dev/null || true
# pg_config de mentira para consumidores (gema pg): rutas del prefijo.
mkdir -p "$PREFIX/bin"
cat > "$PREFIX/bin/pg_config" <<EOF
#!/bin/sh
case "\$1" in
  --includedir) echo "$PREFIX/include" ;;
  --libdir) echo "$PREFIX/lib" ;;
  --version) echo "PostgreSQL $VERSION" ;;
  --cflags) echo "-I$PREFIX/include" ;;
  --ldflags) echo "-L$PREFIX/lib" ;;
  --libs) echo "-Wl,--start-group -lpq -lpq-oauth -lpgcommon -lpgcommon_shlib -lpgport -Wl,--end-group -lcurl -lcares -lidn2 -lssl -lcrypto -lz" ;;
  *) echo "$PREFIX" ;;
esac
EOF
chmod +x "$PREFIX/bin/pg_config"
test -f "$PREFIX/lib/libpq.a"
test -f "$PREFIX/include/libpq-fe.h"
echo "libpq $VERSION OK"
