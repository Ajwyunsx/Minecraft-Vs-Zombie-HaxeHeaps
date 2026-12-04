# MVZ2 Heaps Port - Standalone Release Packager (Windows Portable .exe + Optional Web/JS + ZIP)
# Usage:
#   powershell -ExecutionPolicy Bypass -File tools\package_release.ps1
#   powershell -ExecutionPolicy Bypass -File tools\package_release.ps1 -Target all -SmokeTest
#   powershell -ExecutionPolicy Bypass -File tools\package_release.ps1 -Renderer sdl -SkipTests
param(
    [ValidateSet("windows", "web", "all")]
    [string]$Target = "windows",
    [ValidateSet("dx", "sdl")]
    [string]$Renderer = "dx",
    [switch]$SkipTests,
    [switch]$NoZip,
    [switch]$SmokeTest,
    [switch]$RebuildFont
)

$ErrorActionPreference = "Stop"
$PortRoot = Split-Path -Parent $PSScriptRoot
Push-Location $PortRoot

function Resolve-Tool {
    param([string]$Name, [string[]]$ExtraPaths)
    $cmd = Get-Command $Name -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    foreach ($p in $ExtraPaths) {
        if ($p -and (Test-Path $p)) { return (Resolve-Path $p).Path }
    }
    return $null
}

try {
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host "  MVZ2 Heaps Port - Release Packager (Target=$Target, Default=$Renderer)" -ForegroundColor Cyan
    Write-Host "============================================================" -ForegroundColor Cyan

    # 1. Resolve Haxe & HashLink
    $haxeExe = Resolve-Tool "haxe" @("C:\HaxeToolkit\haxe\haxe.exe")
    if (-not $haxeExe) {
        Write-Host "[ERROR] haxe.exe not found! Run tools\setup_env.ps1 first." -ForegroundColor Red
        exit 1
    }
    $haxeDir = Split-Path -Parent $haxeExe
    if ($env:PATH -notlike "*$haxeDir*") { $env:PATH = "$haxeDir;$env:PATH" }

    $hlCandidates = @()
    if ($env:HASHLINK) { $hlCandidates += (Join-Path $env:HASHLINK "hl.exe") }
    $hlCandidates += @(
        "C:\HaxeToolkit\hl\hl.exe",
        "$env:USERPROFILE\scoop\apps\hashlink\current\hl.exe",
        "$env:LOCALAPPDATA\Programs\HashLink\hl.exe"
    )
    $hlExe = Resolve-Tool "hl" $hlCandidates
    if (-not $hlExe) {
        Write-Host "[ERROR] hl.exe not found! Run tools\setup_env.ps1 first." -ForegroundColor Red
        exit 1
    }
    $hlDir = Split-Path -Parent $hlExe
    Write-Host "[INFO] Haxe     : $haxeExe ($(& $haxeExe --version))"
    Write-Host "[INFO] HashLink : $hlExe"

    # Ensure required haxelibs exist
    $hlibList = (& haxelib list 2>&1) -join "`n"
    foreach ($req in @("heaps", "hldx", "hlsdl", "hlopenal")) {
        if ($hlibList -notmatch "(?m)^$req\s*:") {
            Write-Host "[WARN] Missing haxelib '$req' - running tools\setup_env.ps1..." -ForegroundColor Yellow
            & powershell -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot "setup_env.ps1")
            if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
            break
        }
    }

    # Optional font rebuild
    if ($RebuildFont) {
        Write-Host "`n[STEP] Re-baking 24px HD Chinese BMFont..." -ForegroundColor Cyan
        & powershell -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot "bake_cn_font.ps1")
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    }

    if (-not (Test-Path "bin")) { New-Item -ItemType Directory -Path "bin" | Out-Null }
    if (-not (Test-Path "dist")) { New-Item -ItemType Directory -Path "dist" | Out-Null }

    # 2. Headless verification
    if (-not $SkipTests) {
        Write-Host "`n[STEP] Running HeadlessVerify regression suite..." -ForegroundColor Cyan
        Remove-Item -ErrorAction SilentlyContinue "bin\headless_verify.hl"
        & $haxeExe compile_test.hxml
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
        & $hlExe "bin\headless_verify.hl"
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    }

    # 3. Package Windows Standalone Portable Distribution
    if ($Target -eq "windows" -or $Target -eq "all") {
        Write-Host "`n[STEP] Compiling HashLink DirectX & SDL/OpenGL targets..." -ForegroundColor Cyan
        Remove-Item -ErrorAction SilentlyContinue "bin\mvz2_dx.hl", "bin\mvz2_sdl.hl"

        & $haxeExe compile_hl_dx.hxml
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

        & $haxeExe compile_hl_sdl.hxml
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

        $winDist = Join-Path $PortRoot "dist\MVZ2_Windows"
        if (Test-Path $winDist) { Remove-Item -Recurse -Force $winDist }
        New-Item -ItemType Directory -Path $winDist | Out-Null

        Write-Host "[STEP] Assembling self-contained Windows bundle at $winDist ..." -ForegroundColor Cyan

        # Official HashLink standalone convention: rename hl.exe -> MVZ2.exe + bytecode -> hlboot.dat!
        Copy-Item $hlExe (Join-Path $winDist "MVZ2.exe")
        Copy-Item "bin\mvz2_dx.hl" (Join-Path $winDist "mvz2_dx.hl")
        Copy-Item "bin\mvz2_sdl.hl" (Join-Path $winDist "mvz2_sdl.hl")
        $bootSrc = if ($Renderer -eq "sdl") { "bin\mvz2_sdl.hl" } else { "bin\mvz2_dx.hl" }
        Copy-Item $bootSrc (Join-Path $winDist "hlboot.dat")

        # Copy all required HashLink runtime DLLs & HDLLs
        $runtimeFiles = @(
            "libhl.dll",
            "directx.hdll",
            "dx12.hdll",
            "dxcompiler.dll",
            "dxil.dll",
            "sdl.hdll",
            "SDL3.dll",
            "SDL2.dll",
            "openal.hdll",
            "OpenAL32.dll",
            "fmt.hdll",
            "ui.hdll",
            "uv.hdll",
            "heaps.hdll",
            "vcruntime140.dll"
        )
        $copiedDlls = 0
        foreach ($rf in $runtimeFiles) {
            $src = Join-Path $hlDir $rf
            if (Test-Path $src) {
                Copy-Item $src (Join-Path $winDist $rf)
                $copiedDlls++
            }
        }
        Write-Host "  Copied $copiedDlls HashLink runtime DLL/HDLL files."

        # Copy complete res/ asset directory
        Copy-Item -Recurse "res" (Join-Path $winDist "res")
        Write-Host "  Copied res/ assets."

        # Create fallback launcher batch scripts for DirectX & OpenGL/SDL
        $batDx = "@echo off`r`ncd /d `"%~dp0`"`r`nMVZ2.exe mvz2_dx.hl`r`n"
        $batSdl = "@echo off`r`ncd /d `"%~dp0`"`r`nMVZ2.exe mvz2_sdl.hl`r`n"
        [System.IO.File]::WriteAllText((Join-Path $winDist "启动游戏_DirectX.bat"), $batDx, [System.Text.Encoding]::Default)
        [System.IO.File]::WriteAllText((Join-Path $winDist "启动游戏_OpenGL.bat"), $batSdl, [System.Text.Encoding]::Default)

        $readme = @"
============================================================
  Minecraft Vs Zombies 2 - Heaps + HashLink 独立打包版
============================================================

【快速运行】
  1. 直接双击 MVZ2.exe 即可启动游戏（默认使用 DirectX 渲染，无需安装 Haxe/HashLink）。
  2. 如果个别显卡环境下 DirectX 异常，可双击「启动游戏_OpenGL.bat」切换至 SDL/OpenGL 渲染。
  3. 游戏存档自动保存在同目录的 mvz2_save.json 中。

【常用快捷键】
  · 1~8 / 鼠标左键 ：选择器械蓝图并放置 / 拾取红石
  · Q              ：铁镐挖除器械
  · E              ：使用星之碎片激发大招
  · F              ：切换 2 倍速
  · A              ：自动拾取红石开关
  · L              ：切换昼夜 2D 光照模式
  · M              ：静音开关
  · Space / Esc    ：暂停 / 返回 / 跳过剧情
  · 大地图操作     ：按住鼠标右键拖动视图，滚轮缩放，WASD/方向键平移
"@
        [System.IO.File]::WriteAllText((Join-Path $winDist "运行说明.txt"), $readme, [System.Text.Encoding]::UTF8)

        # Optional standalone smoke test on the ACTUAL packaged MVZ2.exe (zero PATH dependency!)
        if ($SmokeTest) {
            Write-Host "`n[STEP] Smoke-testing packaged standalone MVZ2.exe (DirectX + SDL)..." -ForegroundColor Cyan
            $oldPath = $env:PATH
            try {
                # Strip HaxeToolkit from PATH temporarily to prove 100% self-contained portability!
                $env:PATH = ($env:PATH -split ';' | Where-Object { $_ -notmatch 'HaxeToolkit|hashlink' }) -join ';'
                foreach ($mode in @(
                    @{ Label = "Standalone MVZ2.exe (hlboot.dat)"; Args = $null },
                    @{ Label = "Standalone MVZ2.exe mvz2_sdl.hl";  Args = "mvz2_sdl.hl" }
                )) {
                    $out = "$env:TEMP\mvz2_pkg_out.txt"
                    $err = "$env:TEMP\mvz2_pkg_err.txt"
                    Remove-Item -ErrorAction SilentlyContinue $out, $err
                    $exePath = Join-Path $winDist "MVZ2.exe"
                    $p = if ($mode.Args) {
                        Start-Process -FilePath $exePath -ArgumentList $mode.Args -WorkingDirectory $winDist -RedirectStandardOutput $out -RedirectStandardError $err -PassThru
                    } else {
                        Start-Process -FilePath $exePath -WorkingDirectory $winDist -RedirectStandardOutput $out -RedirectStandardError $err -PassThru
                    }
                    Start-Sleep -Seconds 3
                    $alive = -not $p.HasExited
                    if ($alive) { Stop-Process -Id $p.Id -Force }
                    $errTxt = if (Test-Path $err) { Get-Content $err -Raw } else { "" }
                    Write-Host "  [SMOKE] $($mode.Label): Alive=$alive | StderrLen=$(if ($errTxt) { $errTxt.Length } else { 0 })"
                    if ($errTxt -or -not $alive) {
                        Write-Host "[ERROR] Standalone smoke test failed: $errTxt" -ForegroundColor Red
                        exit 1
                    }
                }
            } finally {
                $env:PATH = $oldPath
            }
        }

        if (-not $NoZip) {
            $zipPath = Join-Path $PortRoot "dist\MVZ2_HeapsPort_Windows.zip"
            Remove-Item -ErrorAction SilentlyContinue $zipPath
            Write-Host "`n[STEP] Compressing release archive -> $zipPath ..." -ForegroundColor Cyan
            Compress-Archive -Path (Join-Path $winDist "*") -DestinationPath $zipPath -CompressionLevel Optimal
            $zipSizeMb = [Math]::Round((Get-Item $zipPath).Length / 1MB, 2)
            Write-Host "[OK] Created $zipPath ($zipSizeMb MB)" -ForegroundColor Green
        }
    }

    # 4. Optional HTML5 / WebGL Build
    if ($Target -eq "web" -or $Target -eq "all") {
        Write-Host "`n[STEP] Compiling HTML5 / WebGL build (compile_js.hxml)..." -ForegroundColor Cyan
        Remove-Item -ErrorAction SilentlyContinue "bin\mvz2.js"
        & $haxeExe compile_js.hxml
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

        $webDist = Join-Path $PortRoot "dist\MVZ2_Web"
        if (Test-Path $webDist) { Remove-Item -Recurse -Force $webDist }
        New-Item -ItemType Directory -Path $webDist | Out-Null
        Copy-Item "bin\mvz2.js" (Join-Path $webDist "mvz2.js")
        $html = @"
<!DOCTYPE html>
<html lang="zh-CN">
<head>
  <meta charset="utf-8" />
  <title>MVZ2 Heaps Port (WebGL)</title>
  <style>
    html, body { margin: 0; padding: 0; width: 100%; height: 100%; background: #000; overflow: hidden; display: flex; align-items: center; justify-content: center; }
    canvas#webgl { width: 100vw; height: 100vh; max-width: 1024px; max-height: 600px; display: block; image-rendering: pixelated; }
  </style>
</head>
<body>
  <canvas id="webgl" width="1024" height="600"></canvas>
  <script src="mvz2.js"></script>
</body>
</html>
"@
        [System.IO.File]::WriteAllText((Join-Path $webDist "index.html"), $html, [System.Text.Encoding]::UTF8)
        Write-Host "[OK] WebGL bundle ready at $webDist (serve via local HTTP server)" -ForegroundColor Green
    }

    Write-Host "`n============================================================" -ForegroundColor Green
    Write-Host "  PACKAGING COMPLETE!" -ForegroundColor Green
    Write-Host "============================================================" -ForegroundColor Green
} finally {
    Pop-Location
}
