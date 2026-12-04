@echo off
setlocal
cd /d "%~dp0"
powershell -ExecutionPolicy Bypass -File tools\package_release.ps1 -SmokeTest %*
if errorlevel 1 (
    echo.
    echo Packaging failed!
    pause
    exit /b 1
)
echo.
echo Standalone release ready in: dist\MVZ2_Windows\MVZ2.exe
echo Portable ZIP archive ready in: dist\MVZ2_HeapsPort_Windows.zip
pause
