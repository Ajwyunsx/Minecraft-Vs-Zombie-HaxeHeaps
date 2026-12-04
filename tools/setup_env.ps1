# MVZ2 Heaps + HashLink Environment Setup & Verification Script
# Usage: powershell -ExecutionPolicy Bypass -File tools\setup_env.ps1 [-LocalRepo]
param(
    [switch]$LocalRepo
)

$ErrorActionPreference = "Stop"
$PortRoot = Split-Path -Parent $PSScriptRoot
Push-Location $PortRoot

try {
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host "  MVZ2 Heaps Port - Environment Setup & Verification" -ForegroundColor Cyan
    Write-Host "============================================================" -ForegroundColor Cyan

    # 1. Verify Haxe & Haxelib
    $haxeCmd = Get-Command haxe -ErrorAction SilentlyContinue
    if (-not $haxeCmd -and (Test-Path "C:\HaxeToolkit\haxe\haxe.exe")) {
        $env:PATH = "C:\HaxeToolkit\haxe;$env:PATH"
        $haxeCmd = Get-Command haxe -ErrorAction SilentlyContinue
    }
    if (-not $haxeCmd) {
        Write-Host "[ERROR] Haxe not found! Please install Haxe 4.3+ from https://haxe.org/download/" -ForegroundColor Red
        exit 1
    }
    $haxeVer = (& haxe --version 2>&1)
    Write-Host "[OK] Haxe: $haxeVer ($($haxeCmd.Source))" -ForegroundColor Green

    # Optional project-local .haxelib repository
    if ($LocalRepo) {
        if (-not (Test-Path ".haxelib")) {
            Write-Host "[INFO] Creating local .haxelib repository..." -ForegroundColor Yellow
            & haxelib newrepo
        }
    }

    # 2. Ensure required Heaps + HashLink Haxelib libraries are installed
    $requiredLibs = @(
        @{ Name = "heaps";    Version = "2.1.0"  },
        @{ Name = "hldx";     Version = "1.16.0" },
        @{ Name = "hlsdl";    Version = "1.16.0" },
        @{ Name = "hlopenal"; Version = "1.16.0" }
    )

    $installedRaw = (& haxelib list 2>&1) -join "`n"
    foreach ($lib in $requiredLibs) {
        $name = $lib.Name
        $ver = $lib.Version
        if ($installedRaw -match "(?m)^$name\s*:") {
            Write-Host "[OK] haxelib '$name' already installed." -ForegroundColor Green
        } else {
            Write-Host "[INSTALL] Installing haxelib '$name' ($ver)..." -ForegroundColor Yellow
            & haxelib install $name $ver --always
            if ($LASTEXITCODE -ne 0) {
                Write-Host "[WARN] Version $ver failed, trying latest '$name'..." -ForegroundColor Yellow
                & haxelib install $name --always
                if ($LASTEXITCODE -ne 0) {
                    Write-Host "[ERROR] Failed to install haxelib '$name'!" -ForegroundColor Red
                    exit 1
                }
            }
            Write-Host "[OK] Installed '$name'." -ForegroundColor Green
        }
    }

    # 3. Locate HashLink runtime (hl.exe + native .hdll/.dll)
    $hlExe = $null
    $candidates = @()
    if ($env:HASHLINK) { $candidates += (Join-Path $env:HASHLINK "hl.exe") }
    $cmdHl = Get-Command hl -ErrorAction SilentlyContinue
    if ($cmdHl) { $candidates += $cmdHl.Source }
    $candidates += @(
        "C:\HaxeToolkit\hl\hl.exe",
        "$env:USERPROFILE\scoop\apps\hashlink\current\hl.exe",
        "$env:LOCALAPPDATA\Programs\HashLink\hl.exe"
    )
    foreach ($c in $candidates) {
        if ($c -and (Test-Path $c)) {
            $hlExe = (Resolve-Path $c).Path
            break
        }
    }

    if (-not $hlExe) {
        Write-Host "[ERROR] HashLink runtime (hl.exe) not found!" -ForegroundColor Red
        Write-Host "  Download HashLink 1.16 (Windows x64) from https://hashlink.haxe.org/" -ForegroundColor Yellow
        Write-Host "  Extract to C:\HaxeToolkit\hl or set `$env:HASHLINK and re-run." -ForegroundColor Yellow
        exit 1
    }

    $hlDir = Split-Path -Parent $hlExe
    Write-Host "[OK] HashLink runtime: $hlExe" -ForegroundColor Green

    # 4. Verify core HashLink DLLs
    $coreDlls = @("libhl.dll", "directx.hdll", "sdl.hdll", "openal.hdll", "OpenAL32.dll", "fmt.hdll", "ui.hdll", "uv.hdll")
    $missing = @()
    foreach ($dll in $coreDlls) {
        if (-not (Test-Path (Join-Path $hlDir $dll))) {
            $missing += $dll
        }
    }
    if ($missing.Count -gt 0) {
        Write-Host "[WARN] Missing runtime DLLs in ${hlDir}: $($missing -join ', ')" -ForegroundColor Yellow
    } else {
        Write-Host "[OK] All core HashLink runtime DLLs present in $hlDir" -ForegroundColor Green
    }

    # 5. Check optional Visual Studio / MSVC (for HL/C native C builds)
    $vswhere = "C:\Program Files (x86)\Microsoft Visual Studio\Installer\vswhere.exe"
    if (Test-Path $vswhere) {
        $vsPath = & $vswhere -latest -property installationPath 2>$null
        if ($vsPath) {
            Write-Host "[OK] Optional Visual Studio detected (HL/C ready): $vsPath" -ForegroundColor Cyan
        }
    }

    Write-Host ""
    Write-Host "Environment is READY! Next steps:" -ForegroundColor Green
    Write-Host "  Run game (Dev)      : .\run.bat"
    Write-Host "  Package Standalone  : .\package.bat  (or powershell -ExecutionPolicy Bypass -File tools\package_release.ps1)"
} finally {
    Pop-Location
}
