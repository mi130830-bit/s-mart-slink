@echo off
chcp 65001 >nul
title Building S-Link AAB (Android App Bundle)
cd /d "C:\s_link"

echo ========================================================
echo   Building S-Link Android App Bundle (AAB)
echo ========================================================
echo.

echo [1/2] Running Flutter Build AppBundle (Release)...
call flutter build appbundle --release
if %ERRORLEVEL% NEQ 0 (
    echo.
    echo [ERROR] Flutter build appbundle failed!
    pause
    exit /b %ERRORLEVEL%
)

echo.
echo [2/2] Flutter build appbundle finished successfully!
echo [INFO] Copying .aab file to All Desktop locations...

set "D1=%USERPROFILE%\Desktop\SmartPOS_Builds"
set "D2=%USERPROFILE%\OneDrive\Desktop\SmartPOS_Builds"
if not exist "%D1%" mkdir "%D1%"
if exist "%USERPROFILE%\OneDrive\Desktop" if not exist "%D2%" mkdir "%D2%"
set "SOURCE_AAB=C:\s_link\build\app\outputs\bundle\release\app-release.aab"

set "APP_VERSION="
for /f "tokens=2 delims=: " %%a in ('findstr /r "^version:" pubspec.yaml') do set "APP_VERSION=%%a"

if defined APP_VERSION (
    set "TARGET_NAME=SLink_v%APP_VERSION%.aab"
) else (
    set "TARGET_NAME=SLink_release.aab"
)

copy /y "%SOURCE_AAB%" "%D1%\%TARGET_NAME%" >nul
if exist "%D2%" copy /y "%SOURCE_AAB%" "%D2%\%TARGET_NAME%" >nul

echo ========================================================
echo   SUCCESS! S-Link AAB file is ready on Desktop:
echo   %D1%\%TARGET_NAME%
echo ========================================================
explorer.exe /select,"%D1%\%TARGET_NAME%"
pause
