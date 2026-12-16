#!/usr/bin/env bash
# Genera core-manifest.json: versiones de componentes y restricciones de
# compatibilidad para el comprobador de actualizaciones de la app.
set -euo pipefail
OUT="${1:-core-manifest.json}"
cat > "$OUT" <<'JSON'
{
  "core_format": 2,
  "abi": "arm64-v8a",
  "min_api": 24,
  "components": {
    "zlib": "1.4", "openssl": "3.5.10-lts", "libpcap": "1.11.1",
    "expat": "2.11.0", "c-ares": "1.34.9", "pcre2": "10.50",
    "libyaml": "0.2.7", "sqlite": "3.55.0", "libnet": "1.3",
    "libidn2": "2.3.8", "curl": "8.24.0", "libssh": "0.12.2",
    "tcpdump": "4.99.7", "nmap": "7.992", "hydra": "9.9",
    "ettercap": "0.8.5.2", "ruby": "3.4.13",
    "metasploit-framework": "6.5.14"
  },
  "compatibility": [
    {"component": "ruby", "version": "3.4.13",
     "required_by": "metasploit-framework 6.5.14 (.ruby-version)",
     "rule": "no actualizar ruby fuera de la serie que fije MSF"},
    {"component": "openssl", "version": "3.5.10-lts",
     "rule": "LTS como base; 4.x cuando ettercap/hydra/ruby/libssh compilen contra ella"}
  ],
  "removed": ["libbthread", "libncp", "thomson", "hydra-ncp-module",
              "hydra-firebird-module", "bdb", "pcre1", "libidn1"]
}
JSON
echo "manifiesto en $OUT"
