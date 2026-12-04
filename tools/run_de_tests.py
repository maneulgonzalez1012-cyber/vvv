#!/usr/bin/env python3
"""
run_de_tests.py — corre los self-tests del turbo (motor + panel).

No hay Luau en CI, pero lupa trae Lua 5.4 y el turbo está escrito para
correr ahí también (nada de math.clamp, table.clear ni sintaxis de Luau).
Eso permite ejercitar la lógica sin Roblox.

Uso:
    python3 tools/run_de_tests.py            # build + motor + panel
    python3 tools/run_de_tests.py --no-build # solo los tests
    python3 tools/run_de_tests.py --only engine

Salida: código 0 si todo pasa, 1 si algo falla.
"""

from pathlib import Path
import os
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parent.parent
SUITES = {
    "engine": ROOT / "tools" / "de_selftest.lua",
    "gui": ROOT / "tools" / "de_gui_selftest.lua",
}


def find_lua_binary():
    for name in ("lua5.4", "lua54", "lua", "luajit"):
        binary = shutil.which(name)
        if binary:
            return binary
    return None


def run_with_binary(binary, script):
    env = dict(os.environ)
    env["VVV_ROOT"] = str(ROOT)
    result = subprocess.run([binary, str(script)], cwd=ROOT, env=env)
    return result.returncode


def run_with_lupa(script):
    try:
        import lupa
    except ImportError:
        return None

    lua = lupa.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(f'VVV_ROOT = "{ROOT}"')
    try:
        lua.execute(script.read_text(encoding="utf-8"))
    except Exception as error:  # noqa: BLE001
        print(error)
        return 1
    return 0


def main():
    only = None
    if "--only" in sys.argv:
        only = sys.argv[sys.argv.index("--only") + 1]

    if "--no-build" not in sys.argv:
        result = subprocess.run(
            [sys.executable, str(ROOT / "tools" / "build_cardrive.py")],
            cwd=ROOT,
        )
        if result.returncode != 0:
            sys.exit(result.returncode)

    binary = find_lua_binary()
    if binary is None:
        try:
            import lupa  # noqa: F401
        except ImportError:
            sys.exit(
                "no hay runtime de Lua: instalá lua5.4 o 'pip install lupa'.\n"
                "El test no se puede saltar: es lo único que verifica el motor."
            )

    failures = 0
    for name, script in SUITES.items():
        if only and name != only:
            continue
        print(f"\n===== suite: {name} =====")
        if binary:
            code = run_with_binary(binary, script)
        else:
            code = run_with_lupa(script)
        if code != 0:
            failures += 1

    if failures:
        print(f"\nfallos: {failures} suite(s)")
        sys.exit(1)

    print("\ntodo verde")


if __name__ == "__main__":
    main()
