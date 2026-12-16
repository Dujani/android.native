# core-build — compilación nativa moderna del core (tanda 1)

Sustituye el build histórico (`build.sh` + `ndk-build` con GCC 4.8,
`gnustl_static` y un `Android.mk` por fork) por recetas que descargan el
**tarball oficial** de cada pieza, verifican su **SHA-256 fijado** y lo
compilan cruzado con el NDK moderno a un **prefijo común**.

- **Toolchain:** NDK r27/r28 (Clang), `arm64-v8a`, API mínima 24,
  STL `c++_static`.
- **Enlace:** todo estático (`.a` en `$PREFIX/lib`). Los binarios del core
  enlazan estas librerías y no arrastran `.so` de terceros.
- **Sin submódulos de forks muertos:** la versión de cada pieza es una
  línea (`VERSION`/`URL`/`SHA256`) en su receta.

## Uso

```sh
export ANDROID_NDK_HOME=/ruta/al/android-ndk-r28b
./core-build/build.sh            # las 12 piezas, en orden de dependencias
./core-build/build.sh zlib curl  # solo algunas (respetando el orden)
```

Requisitos del host: `curl`, `tar`, `unzip`, `make`, `cmake`, `perl`
(OpenSSL), `pkg-config`; `ninja` si está (si no, Make).

Variables: `PREFIX` (defecto `core-build/prefix`), `DOWNLOAD_DIR`
(caché de tarballs, defecto `core-build/downloads`), `WORK_DIR`,
`LOG_DIR`, `ANDROID_API` (defecto 24), `JOBS`.

`build.sh` es **tolerante a fallo por pieza**: si una receta falla sigue
con las demás, deja el log completo en `logs/<pieza>.log`, imprime el
resumen OK/FALLO (también en `logs/summary.txt`) y sale con código
distinto de 0 si algo falló. La caché de descargas se reutiliza solo si
el SHA-256 coincide con el fijado; si no, se vuelve a descargar y a
verificar.

## Piezas de la tanda 1 (librerías base)

Versiones del inventario del core (`inventario-core-csploit.md`),
verificadas como reales el 2026-12-16 descargando cada tarball oficial y
calculando su SHA-256. Todas existían tal cual salvo libidn2, donde el
inventario decía «2.3.x» y se fijó la última real, 2.3.8.

| # | Pieza | Versión | Sustituye a | SHA-256 del tarball oficial |
|---|-------|---------|-------------|------------------------------|
| 1 | zlib | 1.4 | — | `02dd159783677a749c04adbdd02b55b8a2bcc7e054f51b76b549199a916ad584` |
| 2 | OpenSSL (LTS) | 3.5.10 | — | `809c73022dfbda5dc7c6c6908cb838d59cbbace61c02f4e6b5cbf0b3c456ca03` |
| 3 | libpcap | 1.11.1 | — | `7985b1d20ff82c1e384115038046e0b15034648c6f45c92e08601d4ee1b369ed` |
| 4 | expat | 2.11.0 | — | `b3e3fcbb629e4d357a9cc0af5b146b85959bcf1cefe87e529d2c0a9234be737f` |
| 5 | c-ares | 1.34.9 | — | `9364b70a12eb59a06830fb488d9357f90100dff0d98b23ea3593a183d43e6f2f` |
| 6 | PCRE2 | 10.50 | PCRE1 (EOL) | `6b82c13aec938cc8187e31d067277160ebd2262524c3ecd2dbf392511d623e4d` |
| 7 | libyaml | 0.2.7 | — | `0c39256b8be0fc689f5c7bfdea1bc9f3fb1fd648468fd3cc6fd375e09ffb6f13` |
| 8 | SQLite (amalgamación) | 3.55.0 | — | `c3408626159420e3096ff78825648787eb92e3e1250ecbae1ea096cfeb1fd782` |
| 9 | libnet | 1.3 | — | `ad1e2dd9b500c58ee462acd839d0a0ea9a2b9248a1287840bc601e774fb6b28f` |
| 10 | libidn2 | 2.3.8 | libidn1 | `f557911bf6171621e1f72ff35f5b1825bb35b52ed45325dcdee931e5d3c0787a` |
| 11 | curl (libcurl) | 8.24.0 | — | `879678355aba249bff88332d297dae28c606dbd435720faa52d166c2abf15ef4` |
| 12 | libssh | 0.12.2 | — | `49560f677d96e3706a904ac2de1116e25f3680937d51e5c92198fcba4a1c1e9f` |

Fuentes oficiales: zlib.net, github.com/openssl, tcpdump.org,
github.com/libexpat, github.com/c-ares, github.com/PCRE2Project,
github.com/yaml, sqlite.org, github.com/libnet, ftp.gnu.org, curl.se y
libssh.org. La URL exacta de cada una está en su receta.

Decisiones de configuración:

- **OpenSSL LTS 3.5** y no 4.x: parte del ecosistema (Ettercap, Hydra,
  Ruby, libssh) aún puede no compilar contra 4.x.
- **PCRE2** solo 8 bits + Unicode, **sin JIT** (memoria ejecutable W^X
  en Android).
- **libpcap** backend Linux PF_PACKET, sin USB/Bluetooth/RDMA/netmap/
  DPDK/rpcap/libnl/dbus.
- **libidn2** con el subconjunto de libunistring incluido en su tarball
  y sin libiconv externo.
- **curl** solo libcurl estática contra OpenSSL/zlib/c-ares/libidn2 del
  prefijo; sin LDAP ni libpsl/brotli/zstd/nghttp2 hasta que esas piezas
  entren en el core. La ruta de CA apunta al almacén de Android
  (`/system/etc/security/cacerts`), pero el consumidor debe fijar su
  bundle/ruta de CA al usarla: no hay bundle empaquetado todavía.
- **SQLite** amalgamación con FTS5, RTREE, column-metadata y funciones
  matemáticas (enlazar con `-lm`, declarado en su `.pc`).

## Actualizar una pieza

1. Cambia `VERSION` (y `URL` si el patrón cambia) en su receta.
2. Descarga el tarball oficial nuevo y pon su SHA-256 real en `SHA256`.
3. Corre `./core-build/build.sh <pieza>` y revisa su log.

Nunca se actualiza el hash sin descargar el tarball de la fuente oficial.

## CI

`.github/workflows/core-ci.yml`: `permissions: contents: read`, sin
secretos, acciones fijadas por SHA, caché del zip del NDK y de los
tarballs, y sube como artefactos los logs por pieza y el prefijo
compilado (con manifiesto de archivos y SHA-256 de las librerías).
