#!/usr/bin/env python3
"""
build_esp.py — empaqueta src/ESP/ en un solo archivo loadstring-able.

El código fuente es modular (una responsabilidad por archivo). El usuario
final carga UNA URL con loadstring. Este script resuelve las dependencias
en tiempo de build y concatena en orden topológico.

Estrategia: reescritura estática de rutas, igual que build_nova.py.

    local Util = require(script.Parent.Util)

se reescribe a:

    local Util = __esp_require("Util")

y el artefacto final es:

    local ESP = loadstring(game:HttpGet("<URL>/roblox/esp_hitbox.lua"))()

Uso:  python3 tools/build_esp.py
Salida: roblox/esp_hitbox.lua
"""

from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "src" / "ESP"
OUT = ROOT / "roblox" / "esp_hitbox.lua"

# orden topológico explícito: las dependencias van antes que los dependientes
ORDER = [
    "Config",
    "Util",
    "Bones",
    "Chams",
    "Render",
    "Esp",
    "Hitbox",
    "Input",
    "Store",
    "ESP",
]

# require(script.Parent.X) | require(script.Parent.X.Y)
REQUIRE_RE = re.compile(r"require\(\s*script((?:\.(?:Parent|[A-Za-z_][A-Za-z0-9_]*))+)\s*\)")


def collect():
    modules = {}
    for path in sorted(SRC.rglob("*.lua")):
        rel = path.relative_to(SRC)
        if rel.name == "init.lua":
            key = str(rel.parent).replace("\\", "/").replace("/", ".")
            if key == ".":
                key = "ESP"
        else:
            key = str(rel.with_suffix("")).replace("\\", "/").replace("/", ".")
        modules[key] = path.read_text(encoding="utf-8")
    return modules


def path_of(key: str) -> list:
    """Ruta del módulo dentro del árbol.

    "ESP"    -> []  (la raíz)
    "Config" -> ["Config"]
    """
    if key == "ESP":
        return []
    return key.split(".")


def resolve(module_key: str, suffix: str) -> str:
    """script.Parent.Util desde Config -> Util"""
    base = path_of(module_key)
    segments = suffix.lstrip(".").split(".") if suffix else []
    for seg in segments:
        if seg == "Parent":
            if not base:
                raise ValueError(f"{module_key}: 'Parent' más allá de la raíz")
            base = base[:-1]
        else:
            base = base + [seg]
    return ".".join(base) if base else "ESP"


def rewrite(module_key: str, src: str) -> str:
    def sub(m):
        target = resolve(module_key, m.group(1))
        return f'__esp_require("{target}")'

    return REQUIRE_RE.sub(sub, src)


def build():
    modules = collect()

    missing = [m for m in ORDER if m not in modules]
    if missing:
        sys.exit(f"faltan módulos: {missing}")
    extra = [m for m in modules if m not in ORDER]
    if extra:
        sys.exit(f"módulos sin declarar en ORDER: {extra}")

    out = []
    out.append(
        '--[[\n'
        "\tESP + Hitbox expander — para Roblox.\n"
        "\tGenerado por tools/build_esp.py — NO EDITAR A MANO.\n"
        f"\tFuente: src/ESP/ ({len(ORDER)} módulos)\n\n"
        "\tCargar:\n"
        '\t\tlocal ESP = loadstring(game:HttpGet("<URL>/roblox/esp_hitbox.lua"))()\n\n'
        "\tAutostart activo. getgenv().ESP_AUTOSTART = false lo desactiva.\n"
        "\tLa GUI es Rayfield Gen2 (examples/esp_rayfield.lua): este\n"
        "\tartefacto no trae panel propio.\n"
        "]]\n\n"
        "local __esp_modules = {}\n"
        "local __esp_cache = {}\n\n"
        "local function __esp_require(key)\n"
        "\tlocal cached = __esp_cache[key]\n"
        "\tif cached ~= nil then\n"
        "\t\treturn cached\n"
        "\tend\n"
        "\tlocal factory = __esp_modules[key]\n"
        "\tif not factory then\n"
        '\t\terror("[ESP] módulo inexistente: " .. tostring(key), 2)\n'
        "\tend\n"
        "\tlocal result = factory()\n"
        "\t__esp_cache[key] = result\n"
        "\treturn result\n"
        "end\n"
    )

    for key in ORDER:
        src = rewrite(key, modules[key])
        out.append("\n-- =====================================================\n")
        out.append(f"-- {key}\n")
        out.append("-- =====================================================\n")
        out.append(f'__esp_modules["{key}"] = function()\n')
        out.append(src.rstrip("\n"))
        out.append("\nend\n")

    out.append(
        "\n-- =====================================================\n"
        "-- entrada\n"
        "-- =====================================================\n\n"
        'return __esp_require("ESP")\n'
    )

    return "".join(out)


def main():
    content = build()
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(content, encoding="utf-8")

    # Compuerta: dentro del artefacto no existe el global `script`. Cualquier
    # uso que sobreviva (require(script.X), script.Core, script.Parent) es un
    # error fatal en runtime, no un detalle de estilo.
    code = re.sub(r"--\[\[.*?\]\]", "", content, flags=re.S)
    code = re.sub(r"--[^\n]*", "", code)
    strays = re.findall(r"\bscript\b", code)
    if strays:
        lines = [
            f"  linea {content[:m.start()].count(chr(10)) + 1}: {code[m.start() : m.start() + 60]!r}"
            for m in re.finditer(r"\bscript\b", code)
        ]
        sys.exit(
            "el artefacto usa `script`, que no existe tras el empaquetado\n"
            + "\n".join(lines[:10])
        )

    # igual que `wc -l`: un archivo que termina en newline no tiene una
    # línea vacía al final
    lines = content.count("\n")
    if not content.endswith("\n"):
        lines += 1
    print(f"escrito {OUT.relative_to(ROOT)}  ({lines} lineas, {len(content)} bytes)")


if __name__ == "__main__":
    main()
