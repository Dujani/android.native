#!/usr/bin/env bash
# Gemas nativas de Metasploit 6.5.14 (Gemfile.lock) cruzadas para
# Ruby 3.4.13 arm64-v8a API24. Descarga .gem oficiales de rubygems.org
# con SHA-256 fijado (plataforma ruby), ejecuta extconf con el ruby del
# host pero el rbconfig cruzado del Ruby compilado en 18-ruby-msf, y
# empaqueta en tools/msf-gems (componente actualizable, ver package.sh).
# Tolerante por gema: resumen OK/FALLO; sale con error si falla alguna
# de las imprescindibles (CORE_GEMS).
source "$(dirname "$0")/../common.sh"

RUBY_PREFIX="$PREFIX/tools/ruby"
GEMS_DIR="$PREFIX/tools/msf-gems"
RBCONFIG_DIR="$(find "$RUBY_PREFIX/lib/ruby" -name rbconfig.rb -path '*aarch64*' -exec dirname {} \; | head -1)"
[ -n "$RBCONFIG_DIR" ] || { echo "sin rbconfig cruzado en $RUBY_PREFIX"; exit 1; }
echo "rbconfig cruzado: $RBCONFIG_DIR"
# Solo rbconfig.rb cruzado en RUBYLIB: el directorio completo taparia
# las extensiones nativas del ruby host (monitor.so etc.).
mkdir -p "$WORK_DIR/cross-rbconfig"
cp "$RBCONFIG_DIR/rbconfig.rb" "$WORK_DIR/cross-rbconfig/"
RBCONFIG_DIR="$WORK_DIR/cross-rbconfig"
# Ruby del host MISMA version que el cruzado (rbconfig exige coincidencia):
# se compila 3.4.13 para el host desde el tarball ya cacheado por 18.
HOST_RUBY="$WORK_DIR/host-ruby/bin/ruby"
if [ ! -x "$HOST_RUBY" ]; then
  fetch_and_extract "ruby-3.4.13.tar.gz" \
    "https://cache.ruby-lang.org/pub/ruby/3.4/ruby-3.4.13.tar.gz" \
    "d0d3bf3dd8c224a3c3b7ecd816a0f1b2cbcf4f87b5afcbdbe91d3fef177f351a" \
    "ruby-3.4.13"
  ( cd "$SRC_DIR" && env -u CC -u CXX -u AR -u RANLIB -u LD -u NM -u READELF -u OBJCOPY -u STRIP -u CFLAGS -u CXXFLAGS -u CPPFLAGS -u LDFLAGS -u PKG_CONFIG_PATH -u PKG_CONFIG_LIBDIR -u PKG_CONFIG_SYSROOT_DIR CPPFLAGS= LDFLAGS= \
      ./configure --prefix="$WORK_DIR/host-ruby" --disable-install-doc --with-openssl-dir=/usr \
        --without-gmp --disable-dtrace >/dev/null && make -j"$JOBS" >/dev/null && make install >/dev/null )
fi
"$HOST_RUBY" --version
# mini_portile2 (dependencia de compilacion de nokogiri/sqlite3 en el lock)
"$WORK_DIR/host-ruby/bin/gem" install --no-document --install-dir "$WORK_DIR/host-ruby/lib/ruby/gems/3.4.0" mini_portile2 -v 2.8.9
export GEM_PATH="$WORK_DIR/host-ruby/lib/ruby/gems/3.4.0"

# nombre version sha256(plataforma ruby, rubygems.org)
GEMS=(
"bcrypt 3.1.22 1f0072e88c2d705d94aff7f2c5cb02eb3f1ec4b8368671e19112527489f29032"
"bcrypt_pbkdf 1.1.2 c2414c23ce66869b3eb9f643d6a3374d8322dfb5078125c82792304c10b94cf6"
"bigdecimal 4.1.1 1c09efab961da45203c8316b0cdaec0ff391dfadb952dd459584b63ebf8054ca"
"bootsnap 1.26.1 5b5bd90f8f13ea338627c1d56ffbe2ea25e743ac48c2afec1a9bea3a06a264e2"
"bson 5.2.0 c468c1e8a3cfa1e80531cc519a890f85586986721d8e305f83465cc36bb82608"
"date 3.4.1 bf268e14ef7158009bfeaec40b5fa3c7271906e88b196d958a89d4b408abe64f"
"ed25519 1.4.0 16e97f5198689a154247169f3453ef4cfd3f7a47481fde0ae33206cdfdcac506"
"eventmachine 1.2.7 994016e42aa041477ba9cff45cbe50de2047f25dd418eba003e84f0d16560972"
"ffi 1.16.3 6d3242ff10c87271b0675c58d68d3f10148fabc2ad6da52a18123f06078871fb"
"fiddle 1.1.8 7fa8ee3627271497f3add5503acdbc3f40b32f610fc1cf49634f083ef3f32eee"
"hrr_rb_ssh-ed25519 0.4.2 e81e2c7f4b90a80524073deebac9e8bb14c7c6ab13ffe12477c3d42a99dcdad5"
"io-console 0.9.5 83dd9bbf4c4680416629245b39cd4212eb5f4d9a4ea91804870c1f6b846414d5"
"json 2.21.2 1f1d3b7cf2b3ba1a69beca0bb6db13d5438b80bff3cd54cdaaa620b9b07c1c6a"
"msgpack 1.8.7 dfefec761b5f9047e6e8d95d2c7f8af4b3725d984a01942adc533aa819a2df33"
"network_interface 0.0.4 9f1c8a713987a31ee70e75e70aadd3178a960b86590716ed133c01c488561343"
"nokogiri 1.19.7 abe94507c54cb18f872777b16bdca4aad32b1abdc4c52fe843f1c80fbdf992b8"
"openssl 3.3.3 d46902138f2987c13122fab826030a11c2bb9b8a16394215cbfc5062c5e2d335"
"openssl-ccm 1.3.0 be01742f6cdf479770fae025880fe034f9125fb9c52cfab22ddc8aeb7673a7a7"
"pcaprub 0.13.3 7b1cb817c20d5c8a0959fac0e930e756d156be533f238e35ab43075decb9e629"
"pg 1.7.0 f7b536501284e883d4c9ef86dbde0313063e4aaafc23575b0017b0d572a26afb"
"puma 8.0.2 c8ed871dfbbe66448ea9ffd46692342d9804d4071522b52b5331b7b6e7b686fb"
"racc 1.8.1 4a7f6929691dbec8b5209a0b373bc2614882b55fc5d2e447a21aaa691303d62f"
"redcarpet 3.6.1 d444910e6aa55480c6bcdc0cdb057626e8a32c054c29e793fa642ba2f155f445"
"sqlite3 2.10.2 f1ea68cd3287f8a49f39a088ac9e4bd0ef4e7f394c3d4a60dd4c7e44b0566964"
"stringio 3.1.1 53456e14175c594e0e8eb2206a1be33f3974d4fe21c131e628908b05c8c2ae1e"
"thin 2.0.1 5bbde5648377f5c3864b5da7cd89a23b5c2d8d8bb9435719f6db49644bcdade9"
"unix-crypt 1.3.2 5c1bb2a67799e84a60d75740699084cc7a2a0791dc5b3f6e9492a080a7784c23"
"byebug 13.0.0 d2263efe751941ca520fa29744b71972d39cbc41839496706f5d9b22e92ae05d"
"debug 1.11.1 2e0b0ac6119f2207a6f8ac7d4a73ca8eb4e440f64da0a3136c30343146e952b6"
"erb 6.0.7 c5ca6dc25b0ef974a44dc8f59fe847577122483b1968a38dec305c60bf91ee92"
"http_parser.rb 0.8.1 9ae8df145b39aa5398b2f90090d651c67bd8e2ebfe4507c966579f641e11097a"
"nio4r 2.7.5 6c90168e48fb5f8e768419c93abb94ba2b892a1d0602cb06eef16d8b7df1dca1"
"prism 1.9.0 7b530c6a9f92c24300014919c9dcbc055bf4cdf51ec30aed099b06cd6674ef85"
"rbs 4.1.3 0c4474a9751cdc14364bfad0b3e53678323bbdc2c31683b0445932867dbab8c4"
"ruby-prof 2.0.5 dbc3b5112089538ac33303145db0cbd77cbdcdbc05b09e44a967ff72a36d6c0e"
"strptime 0.2.5 98ed77ff7717a47387ba473614f478e78b162d70a64072fd71d54f547e079af9"
"syslog 0.4.0 c4c38ae982fe72903ec41094b5e5f2dcbbc66f510d0225c9702e5e980d827472"
"websocket-driver 0.8.2 97c556b019bf3410b4961002ac501621e9322d3f8a7bc02161a09301cc4c4146"
)
CORE_GEMS=" bcrypt eventmachine ffi json msgpack nokogiri openssl pg pcaprub sqlite3 erb http_parser.rb nio4r prism strptime syslog websocket-driver "

mkdir -p "$GEMS_DIR/gems" "$GEMS_DIR/specifications" "$DOWNLOAD_DIR"
declare -a results=(); core_fail=0

build_gem() {
  local name="$1" ver="$2" sha="$3"
  local gemfile="$name-$ver.gem" cached="$DOWNLOAD_DIR/$name-$ver.gem"
  if [ ! -f "$cached" ] || [ "$(sha256_of "$cached")" != "$sha" ]; then
    curl -fL --retry 3 --connect-timeout 30 -o "$cached.tmp" \
      "https://rubygems.org/gems/$gemfile" || return 1
    [ "$(sha256_of "$cached.tmp")" = "$sha" ] || { echo "SHA no coincide $gemfile"; rm -f "$cached.tmp"; return 1; }
    mv "$cached.tmp" "$cached"
  fi
  local work="$WORK_DIR/gem-$name-$ver"
  rm -rf "$work"; mkdir -p "$work"
  tar -xf "$cached" -C "$work" || return 1
  mkdir -p "$work/data"
  tar -xzf "$work/data.tar.gz" -C "$work/data" || return 1
  local dest="$GEMS_DIR/gems/$name-$ver"
  rm -rf "$dest"; mkdir -p "$dest"
  cp -a "$work/data/." "$dest/"
  # Especificacion para bundler/rubygems desde metadata.gz
  "$HOST_RUBY" -ryaml -rzlib -e '
    spec = YAML.unsafe_load(Zlib::GzipReader.open(ARGV[0]).read)
    File.write(ARGV[1], spec.to_ruby)
  ' "$work/metadata.gz" "$GEMS_DIR/specifications/$name-$ver.gemspec" || true
  # Extension(es) nativa(s)
  local extconf
  extconf="$(find "$dest/ext" -name extconf.rb 2>/dev/null | head -5)"
  [ -n "$extconf" ] || { echo "$name: sin extconf (pura)"; return 0; }
  local args=()
  case "$name" in
    pg) args+=("--with-pg-config=$PREFIX/bin/pg_config" "--with-pg-include=$PREFIX/include" "--with-pg-lib=$PREFIX/lib") ;;
    sqlite3) args+=("--enable-system-libraries" "--with-sqlite3-dir=$PREFIX") ;;
    pcaprub) args+=("--with-pcap-dir=$PREFIX") ;;
    openssl|eventmachine|puma) args+=("--with-openssl-dir=$PREFIX") ;;
    nokogiri) args+=("--use-system-libraries" "--with-xml2-dir=$PREFIX" "--with-xslt-dir=$PREFIX") ;;
    ffi|fiddle) args+=("--with-ffi-dir=$PREFIX") ;;
  esac
  # pg: have_library con prototipo estricto de clang falla en conftest;
  # basta comprobar la libreria (el enlace final valida simbolos).
  if [ "$name" = pg ]; then
    sed -i "s/have_library( 'pq', 'PQconnectdb'/have_library( 'pq', nil/; s/have_library( 'libpq', 'PQconnectdb'/have_library( 'libpq', nil/" "$dest/ext/extconf.rb"
    # libpq 19 tiene ambas funciones; el conftest de have_func choca con
    # el prototipo estricto de clang. Se sustituye por true.
    sed -i "s/^have_func 'PQencryptPasswordConn'.*/true or/; s/^have_func 'PQresultMemorySize'.*/true/" "$dest/ext/extconf.rb"
  fi
  local built=0
  while IFS= read -r ec; do
    [ -n "$ec" ] || continue
    local dir; dir="$(dirname "$ec")"
    echo "== $name: extconf en $dir ${args[*]}"
    ( cd "$dir" && \
      RUBYLIB="$RBCONFIG_DIR" CC="$CC" CXX="$CXX" AR="$AR" RANLIB="$RANLIB" \
      CFLAGS="-O2 -fPIC -I$PREFIX/include" CXXFLAGS="-O2 -fPIC -I$PREFIX/include" \
      LDFLAGS="-L$PREFIX/lib" LIBS="-Wl,--start-group -lpq -lpq-oauth -lpgcommon -lpgcommon_shlib -lpgport -Wl,--end-group -lcurl -lcares -lidn2 -lssl -lcrypto -lz" \
      "$HOST_RUBY" extconf.rb "${args[@]}" && make -j"$JOBS" ) || { tail -n 30 "$dir/mkmf.log" 2>/dev/null; return 1; }
    # Copiar .so a lib/ y lib/<nombre>/ (rutas de require habituales)
    local so
    while IFS= read -r so; do
      mkdir -p "$dest/lib" "$dest/lib/$name"
      cp "$so" "$dest/lib/$(basename "$so")"
      cp "$so" "$dest/lib/$name/$(basename "$so")"
      built=1
    done < <(find "$dir" -maxdepth 2 -name '*.so' -type f)
  done <<< "$extconf"
  [ "$built" = 1 ] || { echo "$name: no se produjo .so"; return 1; }
  # Verificar arquitectura aarch64
  local first_so; first_so="$(find "$dest/lib" -name '*.so' | head -1)"
  "$READELF" -h "$first_so" | grep -q 'AArch64' || { echo "$name: .so no es AArch64"; return 1; }
  echo "$name $ver OK"
}

for entry in "${GEMS[@]}"; do
  read -r name ver sha <<< "$entry"
  log="$WORK_DIR/gem-$name.log"
  if build_gem "$name" "$ver" "$sha" >"$log" 2>&1; then
    echo "OK    $name $ver"; results+=("OK    $name $ver")
  else
    echo "FALLO $name $ver"; tail -n 40 "$log" | sed 's/^/    | /'
    results+=("FALLO $name $ver")
    case "$CORE_GEMS" in *" $name "*) core_fail=1 ;; esac
  fi
done
printf '%s\n' "${results[@]}" | tee "$GEMS_DIR/BUILD-RESULTS.txt"
cat > "$GEMS_DIR/COMPAT.txt" <<EOF
componente: msf-gems
metasploit: 6.5.14
ruby: 3.4.13 (serie fijada por MSF; no compatible con otra serie sin recompilar)
abi: arm64-v8a
min_api: $ANDROID_API
EOF
[ "$core_fail" = 0 ]
