#!/usr/bin/env bash
# Compila la tanda 1 de librerías base del core moderno, en orden de
# dependencias, a un prefijo común ($PREFIX, defecto core-build/prefix).
#
# Tolerante a fallo por pieza: si una receta falla se sigue con las demás,
# cada pieza deja su log en logs/<pieza>.log y al final se imprime (y se
# guarda en logs/summary.txt) el resumen OK/FALLO. El código de salida es
# 0 solo si todas las piezas pedidas compilaron.
#
# Uso:
#   ANDROID_NDK_HOME=/ruta/al/ndk ./core-build/build.sh [pieza ...]
# Sin argumentos compila las 12; con argumentos, solo las nombradas
# (p. ej. ./core-build/build.sh zlib openssl), respetando el orden.
set -uo pipefail

CORE_BUILD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PREFIX="${PREFIX:-$CORE_BUILD_DIR/prefix}"
LOG_DIR="${LOG_DIR:-$CORE_BUILD_DIR/logs}"
export PREFIX
mkdir -p "$LOG_DIR" "$PREFIX"

# Orden de dependencias: zlib/openssl primero (curl y libssh los usan),
# c-ares y libidn2 antes de curl, libssh al final.
RECIPES=(
    01-zlib
    02-openssl
    03-libpcap
    04-expat
    05-c-ares
    06-pcre2
    07-libyaml
    08-sqlite
    09-libnet
    10-libidn2
    11-curl
    12-libssh
    12a-libiconv
    12b-mariadb
    12c-ncurses
    12d-libpq
    12e-libffi
    12f-libxml2
    13-tcpdump
    14-nmap
    15-hydra
    16-ettercap
    17-own
    18-ruby-msf
    19-msf-gems
    20-msf-gems-pure
)

# Preflight: herramientas del host que las recetas necesitan.
missing=0
for tool in curl tar unzip make cmake perl pkg-config; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "ERROR: falta '$tool' en el host de compilación." >&2
        missing=1
    fi
done
if [ -z "${ANDROID_NDK_HOME:-${ANDROID_NDK_ROOT:-${NDK_HOME:-}}}" ]; then
    echo "ERROR: define ANDROID_NDK_HOME apuntando al NDK r27/r28." >&2
    missing=1
fi
[ "$missing" -eq 0 ] || exit 1

want() {
    local name="$1"; shift
    [ "$#" -eq 0 ] && return 0
    local arg
    for arg in "$@"; do
        [ "$arg" = "$name" ] || [ "$arg" = "${name#*-}" ] && return 0
    done
    return 1
}

declare -a results=()
failures=0
ran=0
for recipe in "${RECIPES[@]}"; do
    want "$recipe" "$@" || continue
    ran=$((ran + 1))
    log="$LOG_DIR/$recipe.log"
    echo "=== $recipe (log: $log)"
    if bash "$CORE_BUILD_DIR/recipes/$recipe.sh" >"$log" 2>&1; then
        echo "    OK"
        results+=("OK    $recipe")
    else
        echo "    FALLO (ver $log)"
        tail -n 20 "$log" | sed 's/^/    | /'
        results+=("FALLO $recipe")
        failures=$((failures + 1))
    fi
done

if [ "$ran" -eq 0 ]; then
    echo "ERROR: ninguna pieza coincide con: $*" >&2
    echo "Piezas: ${RECIPES[*]}" >&2
    exit 2
fi

{
    echo "Resumen core-build tanda 1 (arm64-v8a, API ${ANDROID_API:-24}, prefijo: $PREFIX)"
    printf '%s\n' "${results[@]}"
    echo "Total: $ran piezas, $((ran - failures)) OK, $failures con fallo."
} | tee "$LOG_DIR/summary.txt"

[ "$failures" -eq 0 ]
