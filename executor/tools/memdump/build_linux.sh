#!/usr/bin/env bash
# vvv memdump — build para Linux/macOS (solo para probar el flujo).
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
g++ -std=c++17 -O2 -Wall -Wextra -o memdump main.cpp common.cpp platform_linux.cpp
echo "[+] listo: ./memdump"
./memdump --help
