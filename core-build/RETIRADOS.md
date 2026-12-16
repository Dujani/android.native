# Componentes retirados por decisión de Dujani (2026-12-16)

- **libbthread**: eliminado (submódulo y referencia en Android.mk). Ettercap moderno no lo necesita.
- **libncp**: eliminado. El módulo Novell NCP de Hydra queda excluido de la receta de Hydra; no se compila ni se empaqueta.
- **thomson**: eliminado sin mantener el algoritmo. La librería nativa `thomson` ya no se compila; el keygen Thomson de la app Java (`ThomsonKeygen`, `System.loadLibrary("thomson")`) debe retirarse en la rama Java para no romper en ejecución.

Ninguna receta de `core-build/` ni el workflow CI debe descargar, compilar o empaquetar estos tres componentes.
