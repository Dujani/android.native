#!/usr/bin/env bash
# libyaml 0.2.7 — YAML (Ruby psych). El tarball oficial se llama yaml-*.
source "$(dirname "$0")/../common.sh"

VERSION="0.2.7"
ARCHIVE="yaml-$VERSION.tar.gz"
URL="https://github.com/yaml/libyaml/releases/download/$VERSION/$ARCHIVE"
SHA256="0c39256b8be0fc689f5c7bfdea1bc9f3fb1fd648468fd3cc6fd375e09ffb6f13"

fetch_and_extract "$ARCHIVE" "$URL" "$SHA256" "yaml-$VERSION"
autotools_build --disable-shared --enable-static
drop_shared libyaml
test -f "$PREFIX/lib/libyaml.a"
# El CMake de libyaml no siempre instala la .pc: se genera aquí para que
# los consumidores la encuentren por pkg-config como al resto.
cat > "$PREFIX/lib/pkgconfig/yaml-0.1.pc" <<EOF
prefix=$PREFIX
exec_prefix=\${prefix}
libdir=\${exec_prefix}/lib
includedir=\${prefix}/include

Name: LibYAML
Description: Library to parse and emit YAML
Version: $VERSION
Libs: -L\${libdir} -lyaml
Cflags: -I\${includedir}
EOF
echo "libyaml $VERSION instalado en $PREFIX"
