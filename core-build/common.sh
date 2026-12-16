#!/usr/bin/env bash
# Infraestructura común de core-build (tanda 1: librerías base).
#
# Cada receta en recipes/ hace `source ../common.sh`, fija VERSION/URL/SHA256
# de su tarball oficial y compila a un prefijo común ($PREFIX) con el NDK
# (Clang, arm64-v8a, API 24 por defecto). Todo estático: el core enlaza estas
# librerías en sus binarios y no arrastra .so sueltos de terceros.
#
# Variables de entorno reconocidas:
#   ANDROID_NDK_HOME / ANDROID_NDK_ROOT / NDK_HOME   ruta del NDK (r27/r28)
#   ANDROID_API      nivel de API mínimo (defecto: 24)
#   PREFIX           prefijo de instalación común
#                    (defecto: core-build/prefix)
#   DOWNLOAD_DIR     caché de tarballs descargados
#                    (defecto: core-build/downloads)
#   WORK_DIR         árboles de fuentes extraídos (defecto: core-build/work)
#   JOBS             paralelismo de make/cmake (defecto: nproc)
set -euo pipefail

CORE_BUILD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export CORE_BUILD_DIR

ANDROID_API="${ANDROID_API:-24}"
ANDROID_ABI="arm64-v8a"
TARGET="aarch64-linux-android"
export ANDROID_API ANDROID_ABI TARGET

PREFIX="${PREFIX:-$CORE_BUILD_DIR/prefix}"
DOWNLOAD_DIR="${DOWNLOAD_DIR:-$CORE_BUILD_DIR/downloads}"
WORK_DIR="${WORK_DIR:-$CORE_BUILD_DIR/work}"
JOBS="${JOBS:-$(nproc 2>/dev/null || echo 4)}"
export PREFIX DOWNLOAD_DIR WORK_DIR JOBS

NDK="${ANDROID_NDK_HOME:-${ANDROID_NDK_ROOT:-${NDK_HOME:-}}}"
if [ -z "$NDK" ] || [ ! -d "$NDK/toolchains/llvm/prebuilt" ]; then
    echo "ERROR: NDK no encontrado. Define ANDROID_NDK_HOME (r27/r28)." >&2
    exit 1
fi
case "$(uname -s)" in
    Linux)  HOST_TAG="linux-x86_64" ;;
    Darwin) HOST_TAG="darwin-x86_64" ;;
    *) echo "ERROR: host no soportado: $(uname -s)" >&2; exit 1 ;;
esac
TOOLCHAIN="$NDK/toolchains/llvm/prebuilt/$HOST_TAG"
if [ ! -x "$TOOLCHAIN/bin/${TARGET}${ANDROID_API}-clang" ]; then
    echo "ERROR: no existe $TOOLCHAIN/bin/${TARGET}${ANDROID_API}-clang" >&2
    exit 1
fi
export NDK TOOLCHAIN
export ANDROID_NDK_HOME="$NDK"

export CC="$TOOLCHAIN/bin/${TARGET}${ANDROID_API}-clang"
export CXX="$TOOLCHAIN/bin/${TARGET}${ANDROID_API}-clang++"
export AR="$TOOLCHAIN/bin/llvm-ar"
export RANLIB="$TOOLCHAIN/bin/llvm-ranlib"
export STRIP="$TOOLCHAIN/bin/llvm-strip"
export LD="$TOOLCHAIN/bin/ld.lld"
export NM="$TOOLCHAIN/bin/llvm-nm"
export READELF="$TOOLCHAIN/bin/llvm-readelf"
export OBJCOPY="$TOOLCHAIN/bin/llvm-objcopy"

export CFLAGS="-O2 -fPIC"
export CXXFLAGS="-O2 -fPIC"
export CPPFLAGS="-I$PREFIX/include"
export LDFLAGS="-L$PREFIX/lib"

# pkg-config solo debe ver el prefijo común, nunca las .pc del host.
export PKG_CONFIG_PATH="$PREFIX/lib/pkgconfig:$PREFIX/share/pkgconfig"
export PKG_CONFIG_LIBDIR="$PKG_CONFIG_PATH"
export PKG_CONFIG_SYSROOT_DIR=""

CMAKE_TOOLCHAIN_FILE="$NDK/build/cmake/android.toolchain.cmake"
export CMAKE_TOOLCHAIN_FILE

mkdir -p "$PREFIX/include" "$PREFIX/lib/pkgconfig" "$DOWNLOAD_DIR" "$WORK_DIR"

sha256_of() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$1" | awk '{print $1}'
    else
        shasum -a 256 "$1" | awk '{print $1}'
    fi
}

# fetch_and_extract <archivo> <url> <sha256> <directorio-fuente>
# Descarga el tarball oficial a la caché ($DOWNLOAD_DIR) si falta o si su
# hash no coincide con el fijado, verifica SIEMPRE el SHA-256 antes de
# extraer y deja la ruta del árbol de fuentes en $SRC_DIR.
fetch_and_extract() {
    local archive="$1" url="$2" sha256="$3" src_name="$4"
    local cached="$DOWNLOAD_DIR/$archive"
    if [ -f "$cached" ] && [ "$(sha256_of "$cached")" = "$sha256" ]; then
        echo "== $archive: en caché, SHA-256 OK"
    else
        echo "== $archive: descargando $url"
        curl -fL --retry 3 --connect-timeout 30 -o "$cached.tmp" "$url"
        local got
        got="$(sha256_of "$cached.tmp")"
        if [ "$got" != "$sha256" ]; then
            echo "ERROR: SHA-256 de $archive no coincide." >&2
            echo "  esperado: $sha256" >&2
            echo "  obtenido: $got" >&2
            rm -f "$cached.tmp"
            exit 1
        fi
        mv "$cached.tmp" "$cached"
        echo "== $archive: SHA-256 OK"
    fi
    SRC_DIR="$WORK_DIR/$src_name"
    rm -rf "$SRC_DIR"
    case "$archive" in
        *.zip) unzip -q "$cached" -d "$WORK_DIR" ;;
        *)     tar -xf "$cached" -C "$WORK_DIR" ;;
    esac
    if [ ! -d "$SRC_DIR" ]; then
        echo "ERROR: tras extraer $archive no existe $SRC_DIR" >&2
        exit 1
    fi
    export SRC_DIR
}

# cmake_build <nombre> [opciones cmake extra...]
# Compila $SRC_DIR con el toolchain del NDK e instala en $PREFIX.
cmake_build() {
    local name="$1"; shift
    local build_dir="$WORK_DIR/build-$name"
    local generator="Unix Makefiles"
    if command -v ninja >/dev/null 2>&1; then
        generator="Ninja"
    fi
    rm -rf "$build_dir"
    cmake -S "$SRC_DIR" -B "$build_dir" -G "$generator" \
        -DCMAKE_TOOLCHAIN_FILE="$CMAKE_TOOLCHAIN_FILE" \
        -DANDROID_ABI="$ANDROID_ABI" \
        -DANDROID_PLATFORM="android-$ANDROID_API" \
        -DANDROID_STL="c++_static" \
        -DCMAKE_BUILD_TYPE=Release \
        -DBUILD_SHARED_LIBS=OFF \
        -DCMAKE_INSTALL_PREFIX="$PREFIX" \
        -DCMAKE_INSTALL_LIBDIR=lib \
        -DCMAKE_PREFIX_PATH="$PREFIX" \
        -DCMAKE_FIND_ROOT_PATH="$PREFIX" \
        "$@"
    cmake --build "$build_dir" --parallel "$JOBS"
    cmake --install "$build_dir"
}

# autotools_build [opciones configure extra...]
# Cross-compile clásico: --host=aarch64-linux-android, estático, a $PREFIX.
# Las variables de caché autoconf que una pieza necesite se exportan en su
# receta antes de llamar aquí.
autotools_build() {
    local build_triplet="x86_64-pc-linux-gnu"
    if [ -x "$SRC_DIR/config.guess" ]; then
        build_triplet="$("$SRC_DIR/config.guess")"
    elif [ -x "$SRC_DIR/build-aux/config.guess" ]; then
        build_triplet="$("$SRC_DIR/build-aux/config.guess")"
    fi
    cd "$SRC_DIR"
    ./configure \
        --host="$TARGET" \
        --build="$build_triplet" \
        --prefix="$PREFIX" \
        --libdir="$PREFIX/lib" \
        --includedir="$PREFIX/include" \
        --disable-shared \
        --enable-static \
        "$@"
    make -j"$JOBS"
    make install
}

# El prefijo es estático: fuera cualquier .so que una pieza instale pese a
# pedirle solo estático (p. ej. el CMake de zlib construye ambas).
drop_shared() {
    rm -f "$PREFIX/lib/$1".so "$PREFIX/lib/$1".so.*
}
