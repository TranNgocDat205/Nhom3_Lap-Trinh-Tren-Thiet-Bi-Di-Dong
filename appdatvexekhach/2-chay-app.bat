@echo off
chcp 65001 >nul
title Flutter XeKhach - Firebase va OneSignal
cd /d "%~dp0"
where node >nul 2>nul || (echo [LOI] Chua cai Node.js. & pause & exit /b 1)
where flutter >nul 2>nul || (echo [LOI] Chua cai Flutter SDK hoac chua them Flutter vao PATH. & pause & exit /b 1)
node tools\chay_flutter.js
set "RESULT=%errorlevel%"
pause
exit /b %RESULT%
