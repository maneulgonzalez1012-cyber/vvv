#!/usr/bin/env python3
"""
build_cardrive.py — empaqueta src/CARDRIVE/ en un solo archivo loadstring-able.

Misma estrategia que build_esp.py: el fuente es modular, el usuario final
carga UNA URL. Las dependencias se resuelven acá y se concatenan en orden
topológico.

    local Rules = require(script.Parent.Rules)

se reescribe a:

    local Rules = __cardrive_require("Rules")

y el artefacto se carga con:

    local TURBO = loadstring(game:HttpGet("<URL>/roblox/de_turbo.lua"))()

Uso:  python3 tools/build_cardrive.py
Salida: roblox/de_turbo.lua
"""

from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "src" / "CARDRIVE"
OUT = ROOT / "roblox" / "de_turbo.lua"

# orden topológico: reglas y utilidades primero, entrada al final
ORDER = [
    "Rules",
    "Legacy",
    "Assist",
    "Drive",
    "Input",
    "Store",
    "Turbo",
    "TURBO",
]

REQUIRE_RE = re.compile(r"require\(\s*script((?:\.(?:Parent|[A-Za-z_][A-Za-z0-9_]*))+)\s*\)")


def collect():
    modules = {}
    for path in sorted(SRC.rglob("*.lua")):
        rel = path.relative_to(SRC)
        if rel.name == "init.lua":
            key = str(rel.parent).replace("\\", "/").replace("/", ".")
            if key == ".":
                key = "TURBO"
        else:
            key = str(rel.with_suffix("")).replace("\\", "/").replace("/", ".")
        modules[key] = path.read_text(encoding="utf-8")
    return modules


def path_of(key: str) -> list:
    if key == "TURBO":
        return []
    return key.split(".")


def resolve(module_key: str, suffix: str) -> str:
    base = path_of(module_key)
    segments = suffix.lstrip(".").split(".") if suffix else []
    for seg in segments:
        if seg == "Parent":
            if not base:
                raise ValueError(f"{module_key}: 'Parent' más allá de la raíz")
            base = base[:-1]
        else:
            base = base + [seg]
    return ".".join(base) if base else "TURBO"


def rewrite(module_key: str, src: str) -> str:
    def sub(m):
        target = resolve(module_key, m.group(1))
        return f'__cardrive_require("{target}")'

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
        "--[[\n"
        "\tDrive Empire — turbo de velocidad.\n"
        "\tGenerado por tools/build_cardrive.py — NO EDITAR A MANO.\n"
        f"\tFuente: src/CARDRIVE/ ({len(ORDER)} módulos)\n\n"
        "\tCargar:\n"
        '\t\tlocal TURBO = loadstring(game:HttpGet("<URL>/roblox/de_turbo.lua"))()\n\n'
        "\tAutostart activo. Atajos: RightCtrl prende/apaga, RightAlt cambia\n"
        "\tde modo. El panel es Rayfield Gen2 (examples/de_turbo_rayfield.lua):\n"
        "\teste artefacto no trae GUI propia.\n\n"
        "\t?diagnostico en la barra de comandos imprime el estado completo.\n"
        "]]\n\n"
        "local __cardrive_modules = {}\n"
        "local __cardrive_cache = {}\n\n"
        "local function __cardrive_require(key)\n"
        "\tlocal cached = __cardrive_cache[key]\n"
        "\tif cached ~= nil then\n"
        "\t\treturn cached\n"
        "\tend\n"
        "\tlocal factory = __cardrive_modules[key]\n"
        "\tif not factory then\n"
        '\t\terror("[turbo] módulo inexistente: " .. tostring(key), 2)\n'
        "\tend\n"
        "\tlocal result = factory()\n"
        "\t__cardrive_cache[key] = result\n"
        "\treturn result\n"
        "end\n"
    )

    for key in ORDER:
        src = rewrite(key, modules[key])
        out.append("\n-- =====================================================\n")
        out.append(f"-- {key}\n")
        out.append("-- =====================================================\n")
        out.append(f'__cardrive_modules["{key}"] = function()\n')
        out.append(src.rstrip("\n"))
        out.append("\nend\n")

    out.append(
        "\n-- =====================================================\n"
        "-- entrada\n"
        "-- =====================================================\n\n"
        'return __cardrive_require("TURBO")\n'
    )

    return "".join(out)


def main():
    content = build()
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(content, encoding="utf-8")

    # Compuerta: dentro del artefacto no existe el global `script`.
    code = re.sub(r"--\[\[.*?\]\]", "", content, flags=re.S)
    code = re.sub(r"--[^\n]*", "", code)
    if re.search(r"\bscript\b", code):
        matches = list(re.finditer(r"\bscript\b", code))
        lines = [
            f"  linea {content[:m.start()].count(chr(10)) + 1}: {code[m.start():m.start() + 60]!r}"
            for m in matches
        ]
        sys.exit(
            "el artefacto usa `script`, que no existe tras el empaquetado\n"
            + "\n".join(lines[:10])
        )

    # igual que `wc -l`
    lines = content.count("\n")
    if not content.endswith("\n"):
        lines += 1
    print(f"escrito {OUT.relative_to(ROOT)}  ({lines} lineas, {len(content)} bytes)")


if __name__ == "__main__":
    main()
