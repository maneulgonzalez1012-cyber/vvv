#!/usr/bin/env python3
"""
vvv embed_assets — mete los assets (lua + panel web) dentro de un .cpp para
que el binario del executor no dependa de archivos sueltos.

    python3 tools/embed_assets.py assets/ build/assets_gen.cpp
"""

import os
import sys

FILES = [
    ("kExecutorApi", "executor_api.lua"),
    ("kMockRoblox", "mock_roblox.lua"),
    ("kPanelIndex", "panel/index.html"),
    ("kPanelApp", "panel/app.js"),
    ("kPanelStyle", "panel/style.css"),
]


def raw_literal(name: str, data: str) -> str:
    # El delimitador de un raw string de C++ admite hasta 16 caracteres.
    delim = ("VVV" + name.upper().replace("K", ""))[:16]
    while (")" + delim + "\"") in data:
        delim = (delim + "X")[:16]
    return f'const char* {name} = R"{delim}(\n{data}){delim}";\n'


def main():
    if len(sys.argv) < 3:
        print(__doc__)
        return 2
    assets_dir, out_path = sys.argv[1], sys.argv[2]
    os.makedirs(os.path.dirname(out_path) or ".", exist_ok=True)

    parts = [
        "// vvv core — assets embebidos (GENERADO por tools/embed_assets.py, no editar).",
        "#include \"vvv/assets.h\"",
        "",
        "namespace vvv {",
        "namespace assets {",
        "",
    ]
    for symbol, rel in FILES:
        path = os.path.join(assets_dir, rel)
        if not os.path.exists(path):
            print(f"[embed] falta {path}")
            return 1
        with open(path, encoding="utf-8") as fh:
            data = fh.read()
        parts.append(raw_literal(symbol, data))
        print(f"[embed] {rel} -> {symbol} ({len(data)} bytes)")

    parts.append("} // namespace assets")
    parts.append("} // namespace vvv")

    with open(out_path, "w", encoding="utf-8") as fh:
        fh.write("\n".join(parts))
    print(f"[embed] escrito {out_path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
