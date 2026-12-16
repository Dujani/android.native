#!/usr/bin/env bash
# Empaqueta el prefijo compilado POR COMPONENTES actualizables por separado:
# daemon, cada handler, cada herramienta, ruby, msf y librerias. Genera
# dist/components/<nombre>-<version>.tar.xz + dist/core-manifest.json con
# version, abi, api minima, compatibilidad app/componentes, SHA-256 y
# tamano de cada componente. La firma Ed25519 del manifiesto se aplica en
# el paso de release protegido (clave fuera de CI); aqui queda el hueco
# "signature": null y el manifiesto NO es instalable sin firma valida.
# La app instala con intercambio atomico (directorio nuevo + rename) y
# rollback a la version anterior si la verificacion/arranque falla.
set -euo pipefail
CORE_BUILD_DIR="$(cd "$(dirname "$0")" && pwd)"
PREFIX="${PREFIX:-$CORE_BUILD_DIR/prefix}"
DIST="${DIST:-$CORE_BUILD_DIR/dist}"
ABI="arm64-v8a"; API="${ANDROID_API:-24}"; APP_MIN="2.0"; APP_MAX="3.x"
HANDLER_ABI=2
rm -rf "$DIST"; mkdir -p "$DIST/components"
declare -A VERSIONS=(
  [daemon]="2.0" [client]="2.0" [tcpdump]="4.99.7" [nmap]="7.992"
  [hydra]="9.9" [ettercap]="0.8.5.2" [arpspoof]="1.0-propio"
  [ruby]="3.4.13" [msf]="6.5.14" [msf-gems]="6.5.14-ruby3.4.13" [msf-gems-pure]="6.5.14-ruby3.4.13" [libpq]="19.0" [libraries]="1.0"
)
entries=""
add_component() { # nombre ruta-en-prefijo dependencias-json
  local name="$1" rel="$2" deps="${3:-[]}"
  [ -e "$PREFIX/$rel" ] || { echo "omitido $name (no existe $rel)"; return; }
  local ver="${VERSIONS[$name]:-1.0}"
  local file="$name-$ver.tar.xz"
  tar -cJf "$DIST/components/$file" -C "$PREFIX" "$rel"
  local sha size
  sha="$(sha256sum "$DIST/components/$file" | awk '{print $1}')"
  size="$(stat -c%s "$DIST/components/$file")"
  entries+="    {\"name\": \"$name\", \"version\": \"$ver\", \"file\": \"$file\", \"sha256\": \"$sha\", \"size\": $size, \"abi\": \"$ABI\", \"min_api\": $API, \"app_compat\": \">=$APP_MIN <$APP_MAX\", \"handler_abi\": $HANDLER_ABI, \"depends\": $deps, \"atomic_install\": true, \"rollback\": true},\n"
  echo "componente $name $ver ($size B)"
}
add_component daemon cSploitd '["libraries"]'
add_component client lib/libcSploitClient.so '["daemon"]'
for so in "$PREFIX"/handlers/*.so; do
  [ -e "$so" ] || continue
  n="handler-$(basename "$so" .so)"; VERSIONS[$n]="2.0"
  add_component "$n" "handlers/$(basename "$so")" '["daemon","libraries"]'
done
add_component tcpdump tools/tcpdump '["libraries"]'
add_component nmap tools/nmap '["libraries"]'
add_component hydra tools/hydra '["libraries"]'
add_component ettercap tools/ettercap '["libraries"]'
add_component arpspoof tools/arpspoof '["libraries"]'
add_component ruby tools/ruby '["libraries"]'
add_component msf tools/msf '[{"name":"ruby","version":"3.4.13","rule":"serie fijada por MSF"},{"name":"msf-gems","version":"6.5.14-ruby3.4.13"},{"name":"msf-gems-pure","version":"6.5.14-ruby3.4.13"}]'
add_component msf-gems tools/msf-gems '[{"name":"ruby","version":"3.4.13","rule":"extensiones nativas compiladas para esta serie"},{"name":"msf","version":"6.5.14"},{"name":"libraries"}]'
add_component msf-gems-pure tools/msf-gems-pure '[{"name":"ruby","version":"3.4.13","rule":"serie fijada por MSF"},{"name":"msf","version":"6.5.14"}]'
# Librerias base como un componente (enlazadas estaticas en herramientas;
# se publican para reconstruccion y para handlers dinamicos).
mkdir -p "$DIST/.libs" && cp -a "$PREFIX/lib" "$PREFIX/include" "$DIST/.libs/" 2>/dev/null || true
tar -cJf "$DIST/components/libraries-1.0.tar.xz" -C "$DIST/.libs" . && rm -rf "$DIST/.libs"
sha="$(sha256sum "$DIST/components/libraries-1.0.tar.xz" | awk '{print $1}')"
size="$(stat -c%s "$DIST/components/libraries-1.0.tar.xz")"
entries+="    {\"name\": \"libraries\", \"version\": \"1.0\", \"file\": \"libraries-1.0.tar.xz\", \"sha256\": \"$sha\", \"size\": $size, \"abi\": \"$ABI\", \"min_api\": $API, \"app_compat\": \">=$APP_MIN <$APP_MAX\", \"handler_abi\": $HANDLER_ABI, \"depends\": [], \"atomic_install\": true, \"rollback\": true},\n"
{
  echo '{'
  echo '  "core_format": 2,'
  echo "  \"abi\": \"$ABI\", \"min_api\": $API, \"handler_abi\": $HANDLER_ABI,"
  echo "  \"app_compat\": \">=$APP_MIN <$APP_MAX\","
  echo '  "install": {"atomic_swap": true, "rollback_on_failure": true, "verify_sha256": true, "require_signature": true},'
  echo '  "components": ['
  printf '%b' "$entries" | sed '$ s/,$//'
  echo '  ],'
  echo '  "removed": ["libbthread","libncp","thomson","hydra-ncp-module"],'
  echo '  "signature": null'
  echo '}'
} > "$DIST/core-manifest.json"
echo "manifiesto: $DIST/core-manifest.json"
ls -la "$DIST/components/"
