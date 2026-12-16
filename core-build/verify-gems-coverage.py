#!/usr/bin/env python3
"""Verifica que msf-gems (nativas) + msf-gems-pure cubren el Gemfile.lock
completo de Metasploit 6.5.14 sin faltantes ni sobrantes.

Uso: verify-gems-coverage.py [prefijo]   (defecto core-build/prefix)
Lee $PREFIX/tools/msf/Gemfile.lock (seccion GEM + GIT; la seccion PATH
es el propio metasploit-framework, componente msf) y compara contra
tools/msf-gems/gems/* y tools/msf-gems-pure/gems/*. Las nativas deben
contener algun .so en lib/. Sale con error si falta o sobra alguna.
"""
import os
import re
import sys

prefix = sys.argv[1] if len(sys.argv) > 1 else os.path.join(
    os.path.dirname(os.path.abspath(__file__)), "prefix")
lock_path = os.path.join(prefix, "tools/msf/Gemfile.lock")
with open(lock_path) as fh:
    lock = fh.read()

expected = {}
for section in ("GEM", "GIT"):
    m = re.search(rf"^{section}\n(.*?)(?=^\S|\Z)", lock, re.M | re.S)
    if not m:
        continue
    for name, ver in re.findall(r"^    ([A-Za-z0-9_.-]+) \(([^)]+)\)",
                                 m.group(1), re.M):
        expected[f"{name}-{ver}"] = name

def installed(component):
    base = os.path.join(prefix, "tools", component, "gems")
    if not os.path.isdir(base):
        return {}
    return {d: os.path.join(base, d) for d in os.listdir(base)
            if os.path.isdir(os.path.join(base, d))}

native = installed("msf-gems")
pure = installed("msf-gems-pure")
have = {**pure, **native}
overlap = sorted(set(native) & set(pure))
missing = sorted(set(expected) - set(have))
extra = sorted(set(have) - set(expected))
no_so = []
for gem, path in sorted(native.items()):
    lib = os.path.join(path, "lib")
    found = any(f.endswith(".so") for _, _, files in os.walk(lib)
                for f in files)
    if not found:
        no_so.append(gem)

def size_of(paths):
    total = 0
    for p in paths:
        for root, _, files in os.walk(p):
            for f in files:
                fp = os.path.join(root, f)
                if not os.path.islink(fp):
                    total += os.path.getsize(fp)
    return total

print(f"Gemfile.lock (GEM+GIT): {len(expected)} gemas")
print(f"msf-gems (nativas):     {len(native)} gemas, "
      f"{size_of(native.values())} bytes")
print(f"msf-gems-pure:          {len(pure)} gemas, "
      f"{size_of(pure.values())} bytes")
print(f"cubiertas:              {len(set(expected) & set(have))}"
      f"/{len(expected)}")
ok = True
for label, items in (("FALTAN", missing), ("SOBRAN", extra),
                     ("DUPLICADAS nativa+pura", overlap),
                     ("NATIVAS SIN .so", no_so)):
    if items:
        ok = False
        print(f"{label}: {', '.join(items)}")
print("COBERTURA COMPLETA" if ok else "COBERTURA INCOMPLETA")
sys.exit(0 if ok else 1)
