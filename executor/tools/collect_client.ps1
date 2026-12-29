# vvv collect_client — junta el cliente de Roblox desde disco para analisis estatico.
#
# El cliente en disco NO esta protegido (Hyperion solo protege el proceso en
# memoria), asi que aqui no hay que fightear con handles, drivers ni minidumps:
# se copia el binario y se analiza como PE normal.
#
#   powershell -ExecutionPolicy Bypass -File collect_client.ps1
#   powershell -ExecutionPolicy Bypass -File collect_client.ps1 -IncludeGameData
#
# Salida: .\roblox_client_<version>\  y  roblox_client_<version>.zip

param(
    [switch]$IncludeGameData,
    [string]$OutDir = ".",
    [string]$Version = ""
)

$ErrorActionPreference = "Stop"

function Get-RobloxVersionDirs {
    $dirs = @()

    # Instalador clasico (Roblox en %LOCALAPPDATA%\Roblox\Versions)
    $classic = Join-Path $env:LOCALAPPDATA "Roblox\Versions"
    if (Test-Path $classic) {
        Get-ChildItem $classic -Directory | ForEach-Object { $dirs += $_.FullName }
    }

    # Microsoft Store (paquete)
    $pkgRoot = Join-Path $env:LOCALAPPDATA "Packages"
    if (Test-Path $pkgRoot) {
        Get-ChildItem $pkgRoot -Directory -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -like "Microsoft.RobloxClient*" } |
            ForEach-Object {
                $inner = Join-Path $_.FullName "LocalCache\Local\Roblox\Versions"
                if (Test-Path $inner) {
                    Get-ChildItem $inner -Directory | ForEach-Object { $dirs += $_.FullName }
                }
            }
    }

    # Instaladores antiguos que dejan el exe suelto
    $legacy = Join-Path $env:LOCALAPPDATA "Roblox\RobloxPlayerBeta.exe"
    if (Test-Path $legacy) { $dirs += (Split-Path $legacy) }

    return $dirs
}

function Get-VersionKey($path) {
    $exe = Join-Path $path "RobloxPlayerBeta.exe"
    if (-not (Test-Path $exe)) { return $null }
    $vi = (Get-Item $exe).VersionInfo
    return $vi.ProductVersion
}

$dirs = Get-RobloxVersionDirs
if ($dirs.Count -eq 0) {
    Write-Host "[!] no encontre ninguna instalacion de Roblox en este equipo" -ForegroundColor Red
    Write-Host "    revisa %LOCALAPPDATA%\Roblox\Versions"
    exit 1
}

# ordena por version (mas reciente primero)
$dirs = $dirs | Sort-Object { Get-VersionKey $_ } -Descending
if ($Version -ne "") {
    $dirs = $dirs | Where-Object { (Get-VersionKey $_) -like "*$Version*" }
}

$chosen = $dirs | Select-Object -First 1
$vkey = Get-VersionKey $chosen
Write-Host "[+] version: $vkey" -ForegroundColor Green
Write-Host "[+] carpeta: $chosen"

$stamp = if ($vkey) { ($vkey -replace "[^0-9A-Za-z]", "") } else { "unknown" }
$dest = Join-Path $OutDir "roblox_client_$stamp"
New-Item -ItemType Directory -Force -Path $dest | Out-Null

# ---------------------------------------------------------------- que copiar
$patterns = @("*.exe", "*.dll", "*.pdb", "*.json", "*.xml", "*.config", "*.ini")
$copied = 0
$bytes = 0

foreach ($pat in $patterns) {
    Get-ChildItem -Path $chosen -Filter $pat -File -ErrorAction SilentlyContinue | ForEach-Object {
        Copy-Item $_.FullName -Destination $dest -Force
        $script:copied++
        $script:bytes += $_.Length
    }
}

# ReflectionCache: datos de reflexion de Roblox (nombres de clases/props) -> oro para RE
$refl = Join-Path $chosen "ReflectionCache"
if (Test-Path $refl) {
    Copy-Item $refl -Destination $dest -Recurse -Force
    Write-Host "[+] ReflectionCache copiado" -ForegroundColor Cyan
}

# Assemblies / metadata si existen
foreach ($extra in @("Metadata", "Assemblies", "Data", "config")) {
    $p = Join-Path $chosen $extra
    if (Test-Path $p) {
        Copy-Item $p -Destination $dest -Recurse -Force -ErrorAction SilentlyContinue
        Write-Host "[+] $extra copiado" -ForegroundColor Cyan
    }
}

if ($IncludeGameData) {
    $gd = Join-Path $chosen "Game_Data"
    if (Test-Path $gd) {
        Write-Host "[+] Game_Data (pesado, tardara)..." -ForegroundColor Yellow
        Copy-Item $gd -Destination $dest -Recurse -Force
    }
}

# ---------------------------------------------------------------- zip
$zip = Join-Path $OutDir "roblox_client_$stamp.zip"
if (Test-Path $zip) { Remove-Item $zip -Force }
Compress-Archive -Path (Join-Path $dest "*") -DestinationPath $zip -CompressionLevel Optimal

$zipSize = [math]::Round((Get-Item $zip).Length / 1MB, 1)
Write-Host ""
Write-Host "[+] archivos copiados : $copied" -ForegroundColor Green
Write-Host "[+] tamano carpeta     : $([math]::Round($bytes/1MB,1)) MB" -ForegroundColor Green
Write-Host "[+] zip                : $zip ($zipSize MB)" -ForegroundColor Green
Write-Host ""
Write-Host "manda el zip al vvv" -ForegroundColor Cyan
