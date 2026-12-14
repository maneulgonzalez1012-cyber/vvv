#!/usr/bin/env python3
"""
build_nova.py — empaqueta src/NovaUI/ en un solo archivo loadstring-able.

El código fuente es modular (16 archivos, una responsabilidad cada uno).
El usuario final carga UNA URL con loadstring. Este script resuelve ambas
cosas sin bundler externo.

Estrategia: reescritura estática de rutas.

Cada módulo fuente escribe sus dependencias como en Roblox:

    local Util = require(script.Parent.Util)

El build sabe la ruta de cada módulo (por ejemplo "Core.Theme"), así que
`script.Parent.Util` se resuelve en tiempo de build a "Core.Util" y se
reescribe a:

    local Util = __nova_require("Core.Util")

Nada de tablas falsas ni de require() con objetos inventados: el artefacto
usa una función de require propia sobre un registro plano de módulos.

Uso:  python3 tools/build_nova.py
Salida: roblox/nova.lua
"""

from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "src" / "NovaUI"
OUT = ROOT / "roblox" / "nova.lua"

# orden topológico explícito: las dependencias van antes que los dependientes
ORDER = [
    "Core.Util",
    "Core.Signal",
    "Core.Theme",
    "Core.Animation",
    "Core.State",
    "Core.Input",
    "Core.Config",
    "Core.Notify",
    "Core.CommandPalette",
    "Core.History",
    "Core.Plugins",
    "Components.Tooltip",
    "Components.Controls",
    "Components.Inputs",
    "Components.Display",
    "Components",
    "Window",
    "NovaUI",
]


def collect():
    modules = {}
    for path in sorted(SRC.rglob("*.lua")):
        rel = path.relative_to(SRC)
        if rel.name == "init.lua":
            key = str(rel.parent).replace("\\", "/").replace("/", ".")
            if key == ".":
                key = "NovaUI"
        else:
            key = str(rel.with_suffix("")).replace("\\", "/").replace("/", ".")
        modules[key] = path.read_text(encoding="utf-8")
    return modules


# require(script.Parent.X) | require(script.Parent.Y.X) | require(script.Core.X)
REQUIRE_RE = re.compile(r"require\(\s*script((?:\.(?:Parent|[A-Za-z_][A-Za-z0-9_]*))+)\s*\)")


def path_of(key: str) -> list:
    """Ruta del módulo dentro del árbol de Roblox.

    Window e Components son init.lua (carpetas), así que cuelgan de la raíz
    NovaUI igual que Core. Un módulo suelto en Core cuelga de Core.

    "NovaUI"        -> []              (es la raíz misma)
    "Window"        -> ["Window"]      (Script hijo de NovaUI)
    "Core.Util"     -> ["Core","Util"]
    """
    if key == "NovaUI":
        return []
    return key.split(".")


def resolve(module_key: str, suffix: str) -> str:
    """script.Parent.Util desde Core.Theme -> Core.Util"""
    base = path_of(module_key)
    segments = suffix.lstrip(".").split(".") if suffix else []
    for seg in segments:
        if seg == "Parent":
            if not base:
                raise ValueError(f"{module_key}: 'Parent' más allá de la raíz")
            base = base[:-1]
        else:
            base = base + [seg]
    return ".".join(base) if base else "NovaUI"


def rewrite(module_key: str, src: str) -> str:
    def sub(m):
        target = resolve(module_key, m.group(1))
        return f'__nova_require("{target}")'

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
        "\tNOVA UI v1.0.0 — framework de interfaces para Roblox.\n"
        "\tGenerado por tools/build_nova.py — NO EDITAR A MANO.\n"
        "\tFuente: src/NovaUI/ (16 módulos)\n\n"
        "\tCargar:\n"
        '\t\tlocal NOVA = loadstring(game:HttpGet("<URL>/roblox/nova.lua"))()\n'
        '\t\tlocal UI = NOVA:CreateWindow({ Title = "NOVA", Theme = "Midnight" })\n\n'
        "\tSin dependencias externas. Solo APIs documentadas de Roblox.\n"
        "]]\n\n"
        "local __nova_modules = {}\n"
        "local __nova_cache = {}\n\n"
        "local function __nova_require(key)\n"
        "\tlocal cached = __nova_cache[key]\n"
        "\tif cached ~= nil then\n"
        "\t\treturn cached\n"
        "\tend\n"
        "\tlocal factory = __nova_modules[key]\n"
        "\tif not factory then\n"
        '\t\terror("[NOVA] módulo inexistente: " .. tostring(key), 2)\n'
        "\tend\n"
        "\tlocal result = factory()\n"
        "\t__nova_cache[key] = result\n"
        "\treturn result\n"
        "end\n"
    )

    for key in ORDER:
        src = rewrite(key, modules[key])
        out.append(f"\n-- =====================================================\n")
        out.append(f"-- {key}\n")
        out.append(f"-- =====================================================\n")
        out.append(f'__nova_modules["{key}"] = function()\n')
        out.append(src.rstrip("\n"))
        out.append("\nend\n")

    out.append(
        "\n-- =====================================================\n"
        "-- entrada\n"
        "-- =====================================================\n\n"
        'return __nova_require("NovaUI")\n'
    )

    return "".join(out)


def main():
    content = build()
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(content, encoding="utf-8")

    # Compuerta: dentro del artefacto no existe el global `script`. Cualquier
    # uso que sobreviva (require(script.X), script.Core, script.Parent) es un
    # error fatal en runtime, no un detalle de estilo. Se revisa el artefacto
    # completo, no solo los require.
    code = re.sub(r"--\[\[.*?\]\]", "", content, flags=re.S)  # bloques de comentario
    code = re.sub(r"--[^\n]*", "", code)  # comentarios de linea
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

    lines = content.count("\n") + 1
    print(f"escrito {OUT.relative_to(ROOT)}  ({lines} lineas, {len(content)} bytes)")


if __name__ == "__main__":
    main()
