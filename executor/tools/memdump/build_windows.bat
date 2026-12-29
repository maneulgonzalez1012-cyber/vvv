@echo off
REM vvv memdump — build para Windows (MSVC, sin dependencias externas).
REM Uso:  build_windows.bat   (desde esta carpeta, con VS Developer Prompt)

setlocal
where cl >nul 2>nul
if errorlevel 1 (
  echo [!] no encuentro cl.exe — abre "x64 Native Tools Command Prompt for VS"
  exit /b 1
)

echo [*] compilando memdump.exe...
cl /nologo /std:c++20 /EHsc /O2 /W4 ^
   main.cpp common.cpp platform_windows.cpp ^
   /link /OUT:memdump.exe

if errorlevel 1 (
  echo [!] fallo la compilacion
  exit /b 1
)

echo [+] listo: memdump.exe
memdump.exe --help
