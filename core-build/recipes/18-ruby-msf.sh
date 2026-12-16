#!/usr/bin/env bash
# Ruby 3.4.13 (serie que fija Metasploit 6.5.14 en .ruby-version; NO la
# ultima Ruby, rompería MSF) + Metasploit Framework 6.5.14 estable.
source "$(dirname "$0")/../common.sh"
RUBY_VERSION="3.4.13"; MSF_VERSION="6.5.14"
fetch_and_extract "ruby-$RUBY_VERSION.tar.gz" \
  "https://cache.ruby-lang.org/pub/ruby/3.4/ruby-$RUBY_VERSION.tar.gz" \
  "d0d3bf3dd8c224a3c3b7ecd816a0f1b2cbcf4f87b5afcbdbe91d3fef177f351a" \
  "ruby-$RUBY_VERSION"
cd "$SRC_DIR"
sed -i 's/nl_langinfo(CODESET)/"UTF-8" \/* parche API24: sin nl_langinfo *\//' localeinit.c || true
# Cross-compile: necesita ruby del host (runner) como baseruby.
./configure --host="$TARGET" --prefix="$PREFIX/tools/ruby" \
  --with-openssl-dir="$PREFIX" --with-zlib-dir="$PREFIX" \
  --with-libyaml-dir="$PREFIX" --disable-install-doc --disable-install-rdoc \
  --without-gmp --disable-dtrace ac_cv_func_getpgrp_void=yes || true
make -j"$JOBS" || make -j"$JOBS" miniruby
make install || true
test -f "$PREFIX/tools/ruby/bin/ruby"
# Metasploit: solo empaquetado (interpretado), gemas nativas en tanda aparte.
fetch_and_extract "msf-$MSF_VERSION.tar.gz" \
  "https://github.com/rapid7/metasploit-framework/archive/refs/tags/$MSF_VERSION.tar.gz" \
  "a9b0f4dc402b69b823e4a5f81eb3daf27739ce04fd941933ad718429d09e3356" \
  "metasploit-framework-$MSF_VERSION"
mkdir -p "$PREFIX/tools/msf"
cp -a "$SRC_DIR/." "$PREFIX/tools/msf/"
# Wrapper --password-file: la app (fase2) pasa solo la ruta; la contrasena
# nunca va en argv de la app ni en logs. Residual: msfrpcd real exige -P,
# visible en argv del proceso hijo (mismo uid/root) hasta parche upstream.
cat > "$PREFIX/tools/msf/msfrpcd-wrapper.sh" <<'WRAP'
#!/system/bin/sh
# Uso: msfrpcd-wrapper.sh --password-file <ruta600> [args msfrpcd]
PW_FILE=""
while [ $# -gt 0 ]; do
  case "$1" in
    --password-file) PW_FILE="$2"; shift 2 ;;
    *) break ;;
  esac
done
[ -n "$PW_FILE" ] && [ -f "$PW_FILE" ] || { echo "falta --password-file" >&2; exit 1; }
PW="$(cat "$PW_FILE")"
DIR="$(cd "$(dirname "$0")" && pwd)"
exec "$DIR/../ruby/bin/ruby" "$DIR/msfrpcd" -P "$PW" -S -a 127.0.0.1 "$@"
WRAP
chmod 700 "$PREFIX/tools/msf/msfrpcd-wrapper.sh"
test -f "$PREFIX/tools/msf/msfrpcd"
echo "ruby $RUBY_VERSION + msf $MSF_VERSION OK"
