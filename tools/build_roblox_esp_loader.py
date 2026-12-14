#!/usr/bin/env python3
"""Bundle the standalone Roblox ESP and Rayfield Gen 2 UI into one executor file."""

import argparse
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CORE = ROOT / "examples" / "roblox_esp.lua"
GUI = ROOT / "examples" / "roblox_esp_gui.lua"
OUTPUT = ROOT / "examples" / "roblox_esp_loader.lua"
HEADER = (
    "-- Loader autónomo: pega este archivo completo en tu executor; carga Rayfield Gen 2 automáticamente.\n"
    "-- Generado por tools/build_roblox_esp_loader.py; no editar a mano.\n"
)


def bundle() -> str:
    core = CORE.read_text(encoding="utf-8").rstrip()
    gui = GUI.read_text(encoding="utf-8").rstrip()
    return f"{HEADER}local function runESP()\n{core}\nend\n\n{gui}\n"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="fail if the generated loader is stale")
    args = parser.parse_args()
    generated = bundle()
    if args.check:
        if not OUTPUT.exists() or OUTPUT.read_text(encoding="utf-8") != generated:
            print("examples/roblox_esp_loader.lua está desactualizado; ejecuta python3 tools/build_roblox_esp_loader.py")
            return 1
        return 0
    if not OUTPUT.exists() or OUTPUT.read_text(encoding="utf-8") != generated:
        OUTPUT.write_text(generated, encoding="utf-8")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
