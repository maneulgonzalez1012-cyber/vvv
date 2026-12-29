# vvv collect_client — junta el cliente de Roblox desde disco y saca un JSON
# con lo que interesa (para pegarlo por chat; un .zip no pasa).
#
#   powershell -ExecutionPolicy Bypass -File collect_client.ps1
#   powershell -ExecutionPolicy Bypass -File collect_client.ps1 -IncludeGameData
#
# Salida:
#   .\reporte.json         -> inventario + firmas Luau/Roblox + strings (SIEMPRE)
#   .\reporte_full.json    -> igual pero con secciones/imports/exports (si hay python)
#   .\roblox_client_<ver>\ -> copia de los binarios (opcional, para trabajar local)
#
# El cliente en disco NO esta protegido: no hay que fightear con Hyperion ni con
# handles de kernel para leer el binario.

param(
    [switch]$IncludeGameData,
    [string]$OutDir = ".",
    [string]$Version = "",
    [switch]$NoCopy
)

$ErrorActionPreference = "Stop"

$Signatures = [ordered]@{
    luau      = @("luau_compile","luau_load","luau_execute","luau_resume","luau_callhook","luau_getmemory","luau_stackoverflow","luau_newstate","luau_clone","luau_ref","luau_unref","luau_dump","luau_codegen","luau_optimize","luau_compile_options")
    lua       = @("lua_State","luaD_call","luaD_pcall","lua_pcall","luaL_traceback","lua_getinfo","lua_newstate","lua_setreadonly","lua_ref","lua_unref","luaL_newstate","lua_getstack","lua_getupvalue")
    scheduler = @("RobloxTaskScheduler","RobloxTaskSchedulerService","JobScheduler","MainThread","RenderThread","PhysicsThread","WorkerThread","ExecuteInRobloxThread")
    script    = @("ScriptContext","ScriptService","ExecuteScript","CompileScript","LoadScript","ProtectedString","RobloxService","ScriptSignal","RobloxLuaSourceContainer")
    anticheat = @("Hyperion","Sentinel","Byfron","HyperionSdk","AntiCheat","Overclock")
    reflexion = @("ReflectionCache","rbx_dom","rbx::","Roblox::","FastArray","DataModel")
}

function Get-RobloxVersionDirs {
    $dirs = @()
    $classic = Join-Path $env:LOCALAPPDATA "Roblox\Versions"
    if (Test-Path $classic) {
        Get-ChildItem $classic -Directory | ForEach-Object { $dirs += $_.FullName }
    }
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
    $legacy = Join-Path $env:LOCALAPPDATA "Roblox\RobloxPlayerBeta.exe"
    if (Test-Path $legacy) { $dirs += (Split-Path $legacy) }
    return $dirs | Select-Object -Unique
}

function Get-VersionKey($path) {
    $exe = Join-Path $path "RobloxPlayerBeta.exe"
    if (-not (Test-Path $exe)) { return "" }
    return (Get-Item $exe).VersionInfo.ProductVersion
}

# Escanea un binario buscando las firmas. Lee en bloques para no matar la RAM.
function Scan-Binary($path) {
    $hits = New-Object System.Collections.ArrayList
    $interesting = New-Object System.Collections.ArrayList
    $chunk = 4MB
    $overlap = 4096

    $allSigs = @()
    foreach ($cat in $Signatures.Keys) { foreach ($s in $Signatures[$cat]) { $allSigs += ,@($cat, $s) } }

    $fs = [System.IO.File]::OpenRead($path)
    try {
        $buf = New-Object byte[] ($chunk + $overlap)
        $base = 0
        $carry = 0
        $read = $fs.Read($buf, $carry, $chunk)
        while ($read -gt 0) {
            $len = $carry + $read
            $text = [System.Text.Encoding]::ASCII.GetString($buf, 0, $len)
            foreach ($pair in $allSigs) {
                $cat = $pair[0]; $sig = $pair[1]
                $idx = $text.IndexOf($sig, [System.StringComparison]::OrdinalIgnoreCase)
                while ($idx -ge 0) {
                    $abs = $base + $idx
                    $st = [Math]::Max(0, $idx - 16)
                    $len2 = [Math]::Min(80, $len - $st)
                    $snip = $text.Substring($st, $len2) -replace "[^\x20-\x7E]", "."
                    [void]$hits.Add([ordered]@{
                        cat = $cat; sig = $sig; string = $snip
                        offset = "0x" + $abs.ToString("x")
                    })
                    $idx = $text.IndexOf($sig, $idx + $sig.Length, [System.StringComparison]::OrdinalIgnoreCase)
                    if ($hits.Count -gt 400) { break }
                }
                if ($hits.Count -gt 400) { break }
            }
            # strings tipo simbolo (nombres de funcion) una sola vez por bloque
            if ($interesting.Count -lt 300) {
                foreach ($m in [regex]::Matches($text, '[A-Za-z_][A-Za-z0-9_]{4,40}')) {
                    if ($interesting.Count -ge 300) { break }
                    $v = $m.Value
                    if ($v -match '^(luau|lua_|Lua|rbx|Roblox|Hyperion|Sentinel)' -or
                        $v -match '(Scheduler|ScriptContext|ExecuteScript|ProtectedString)') {
                        [void]$interesting.Add([ordered]@{
                            offset = "0x" + ($base + $m.Index).ToString("x")
                            s = $v
                        })
                    }
                }
            }
            #Overlap: nos quedamos con el final del bloque
            $keep = [Math]::Min($len, $overlap)
            [Array]::Copy($buf, $len - $keep, $buf, 0, $keep)
            $carry = $keep
            $base += $read
            $read = $fs.Read($buf, $carry, $chunk)
        }
    } finally {
        $fs.Close()
    }
    return @{ hits = $hits; strings = $interesting }
}

# ---------------------------------------------------------------- main
$dirs = Get-RobloxVersionDirs
if ($dirs.Count -eq 0) {
    Write-Host "[!] no encontre ninguna instalacion de Roblox en este equipo" -ForegroundColor Red
    Write-Host "    revisa %LOCALAPPDATA%\Roblox\Versions"
    exit 1
}

$dirs = $dirs | Sort-Object { Get-VersionKey $_ } -Descending
if ($Version -ne "") { $dirs = $dirs | Where-Object { (Get-VersionKey $_) -like "*$Version*" } }
$chosen = $dirs | Select-Object -First 1
$vkey = Get-VersionKey $chosen
Write-Host "[+] version : $vkey" -ForegroundColor Green
Write-Host "[+] carpeta: $chosen"

$files = Get-ChildItem -Path $chosen -File | Where-Object { $_.Extension -in @(".exe", ".dll") }
if ($files.Count -eq 0) { Write-Host "[!] no hay exe/dll en esa carpeta" -ForegroundColor Red; exit 1 }

$report = [ordered]@{
    tool      = "vvv-client-report"
    version   = 1
    generated = (Get-Date).ToString("s")
    target    = $chosen
    files     = @()
}

$totalHits = @{}
foreach ($f in $files) {
    Write-Host "[+] escaneando $($f.Name) ($([math]::Round($f.Length/1MB,1)) MB)" -ForegroundColor DarkGray
    $sha = (Get-FileHash -Path $f.FullName -Algorithm SHA256).Hash.ToLower()
    $scan = Scan-Binary $f.FullName
    foreach ($h in $scan.hits) {
        if (-not $totalHits.ContainsKey($h.sig)) { $totalHits[$h.sig] = 0 }
        $totalHits[$h.sig]++
    }
    $report.files += [ordered]@{
        name    = $f.Name
        path    = $f.FullName
        size    = $f.Length
        sha256  = $sha
        hits    = $scan.hits
        strings = $scan.strings
    }
}

$report.summary = [ordered]@{
    files           = $report.files.Count
    totalBytes      = ($files | Measure-Object -Property Length -Sum).Sum
    hitsBySignature = $totalHits
    signaturesSeen  = @($totalHits.Keys | Sort-Object)
}

$json = $report | ConvertTo-Json -Depth 6
$outJson = Join-Path $OutDir "reporte.json"
Set-Content -Path $outJson -Value $json -Encoding UTF8
Write-Host ""
Write-Host "[+] $outJson ($([math]::Round((Get-Item $outJson).Length/1KB,1)) KB)" -ForegroundColor Green

# Si hay python, generamos el reporte richer (secciones PE, imports, exports)
$py = Get-Command python -ErrorAction SilentlyContinue
if ($py) {
    $tool = Join-Path $PSScriptRoot "client_report.py"
    if (Test-Path $tool) {
        & python $tool $chosen --out (Join-Path $OutDir "reporte_full.json") --max-hits 6 --max-strings 120
    }
}

# copia local de los binarios (opcional)
if (-not $NoCopy) {
    $stamp = if ($vkey) { ($vkey -replace "[^0-9A-Za-z]", "") } else { "unknown" }
    $dest = Join-Path $OutDir "roblox_client_$stamp"
    New-Item -ItemType Directory -Force -Path $dest | Out-Null
    Copy-Item $files.FullName -Destination $dest -Force
    $refl = Join-Path $chosen "ReflectionCache"
    if (Test-Path $refl) { Copy-Item $refl -Destination $dest -Recurse -Force }
    $zip = Join-Path $OutDir "roblox_client_$stamp.zip"
    if (Test-Path $zip) { Remove-Item $zip -Force }
    Compress-Archive -Path (Join-Path $dest "*") -DestinationPath $zip -CompressionLevel Optimal
    Write-Host "[+] copia local: $dest  (zip: $zip)" -ForegroundColor Green
}

Write-Host ""
Write-Host "pega el contenido de reporte.json en el chat" -ForegroundColor Cyan
