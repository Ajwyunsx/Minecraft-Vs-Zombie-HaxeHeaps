@echo off
setlocal
cd /d "%~dp0"
if not exist bin mkdir bin

set "HL_EXE=hl"
where hl >nul 2>nul
if errorlevel 1 (
    if exist "C:\HaxeToolkit\hl\hl.exe" set "HL_EXE=C:\HaxeToolkit\hl\hl.exe"
)

echo [1/2] Compiling MVZ2 Heaps Port (DirectX + OpenAL)...
haxe compile_hl_dx.hxml
if errorlevel 1 (
    echo.
    echo Build failed! If you just switched environments, run setup_env.bat first.
    pause
    exit /b 1
)
echo [2/2] Launching HashLink...
"%HL_EXE%" bin\mvz2_dx.hl
