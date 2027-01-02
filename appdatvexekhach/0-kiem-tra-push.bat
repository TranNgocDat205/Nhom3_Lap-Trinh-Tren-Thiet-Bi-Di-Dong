@echo off
chcp 65001 >nul
title Kiem tra cau hinh Firebase va OneSignal
cd /d "%~dp0"
where node >nul 2>nul || (echo [LOI] Chua cai Node.js. & pause & exit /b 1)
node tools\chay_flutter.js --check
set "RESULT=%errorlevel%"
pause
exit /b %RESULT%
