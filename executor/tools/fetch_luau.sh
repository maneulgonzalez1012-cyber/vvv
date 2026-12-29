#!/usr/bin/env bash
# vvv fetch_luau — baja y compila Luau (motor de Luau, el mismo que corre Roblox).
#
# Uso:  tools/fetch_luau.sh [version]
#
# Luau queda en executor/third_party/luau-<ver>/ (fuera del repo: esta en .gitignore)
# Se usa para:
#   - el harness de tests del core (mock de la VM del cliente)
#   - compilar bytecode Luau identico al que ejecuta Roblox
set -euo pipefail

VER="${1:-0.640}"
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$DIR/third_party"
NAME="luau-$VER"

mkdir -p "$OUT"
cd "$OUT"

if [ ! -d "$NAME" ]; then
    echo "[fetch] bajando Luau $VER..."
    curl -sSL "https://codeload.github.com/luau-lang/luau/tar.gz/refs/tags/$VER" -o "luau-$VER.tar.gz"
    tar xzf "luau-$VER.tar.gz"
    rm -f "luau-$VER.tar.gz"
fi

# cmake >= 4 requiere el flag de politica para proyectos con cmake_minimum_required < 3.10
CMAKE="${CMAKE:-cmake}"
command -v "$CMAKE" >/dev/null 2>&1 || { echo "[fetch] falta cmake (pip install cmake)"; exit 1; }

echo "[fetch] compilando Luau (tarda un par de minutos)..."
cd "$NAME"
"$CMAKE" -S . -B build -DCMAKE_BUILD_TYPE=Release \
    -DLUAU_BUILD_CLI=ON -DLUAU_BUILD_TESTS=OFF \
    -DCMAKE_POLICY_VERSION_MINIMUM=3.5
"$CMAKE" --build build -j "$(nproc 2>/dev/null || echo 2)"

echo "[fetch] listo:"
ls -la build/libLuau.* build/luau 2>/dev/null || true
