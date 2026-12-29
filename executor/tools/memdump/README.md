# vvv memdump

Volcador de memoria de proceso. Windows (objetivo real) y Linux (para testear
el flujo). Manifest en JSON + blobs binarios + sha256 por módulo.

> Recordatorio: contra el cliente oficial de Roblox el handle a nivel de
> usuario está bloqueado por Hyperion. Esto sirve para targets sin protección,
> para el cliente viejo, y para auto-diagnóstico. Para análisis del cliente
> de Roblox usa `../collect_client.ps1` (binario en disco, sin protección).

## Salida

```
memdump_<pid>_<fecha>/
  index.json     manifest: modulos, regiones, hashes, offsets
  modules.bin    imagenes de modulos (file offset == RVA -> se reconstruye como PE)
  regions.bin    resto de regiones legibles, concatenadas
  full.dmp       minidump (opcional, solo Windows)
```

`index.json` es lo que le pasa `analyze_dump.py`: convierte offset de archivo
en VA real (`base + offset`), así los hits salen con dirección de memoria.

## Uso

```bash
memdump --list --name roblox          # ver procesos
memdump --name RobloxPlayerBeta       # el ultimo que coincide
memdump --pid 12345 --out dump_01     # pid exacto
memdump --pid 12345 --minidump        # ademas full.dmp (Windows)
memdump --pid 12345 --no-regions      # solo modulos
```

## Compilar

Linux:

```bash
g++ -std=c++17 -O2 -Wall -Wextra -o memdump main.cpp common.cpp platform_linux.cpp
```

Windows (MSVC, sin dependencias externas):

```bat
build_windows.bat
:: o a mano:
cl /std:c++20 /EHsc /O2 main.cpp common.cpp platform_windows.cpp /link /OUT:memdump.exe
```

Windows (MinGW):

```bash
x86_64-w64-mingw32-g++ -std=c++20 -O2 -o memdump.exe main.cpp common.cpp platform_windows.cpp
```

## Notas

- Requiere el mismo usuario que el proceso objetivo (o admin).
- Las regiones ilegibles se rellenan con 0 y se marcan `dumped:false`.
- El hash SHA-256 de cada módulo va en el manifest: sirve para verificar que
  el archivo llegó íntegro tras pasarlo de una máquina a otra.
