@echo off
chcp 65001 >nul
title Backend dat ve xe khach
cd /d "%~dp0backend"

where node >nul 2>nul || (echo [LOI] Chua cai Node.js. Tai ban LTS tai https://nodejs.org, cai xong mo lai file nay. & pause & exit /b 1)

if not exist ".env" (
  copy ".env.example" ".env" >nul
  echo Da tao file backend\.env tu .env.example.
  echo Hay dien PUBLIC_BASE_URL, DB_PASSWORD, JWT_SECRET, VNPAY_TMN_CODE, VNPAY_HASH_SECRET roi luu file.
  echo Xem buoc 5.1 trong HUONG_DAN_CHAY.md.
  notepad ".env"
  echo Luu xong thi bam dup lai file 1-chay-backend.bat.
  pause
  exit /b 1
)

if not exist "node_modules" (
  echo [1/3] Cai thu vien Node.js, lan dau mat khoang 1 phut...
  call npm.cmd install || (echo [LOI] npm install that bai. & pause & exit /b 1)
) else (
  echo [1/3] Da co thu vien Node.js.
)

echo [2/3] Tao hoac cap nhat CSDL XeKhachDB...
call npm.cmd run db:init || (echo [LOI] Khong ket noi duoc SQL Server. Xem bang Loi thuong gap trong HUONG_DAN_CHAY.md & pause & exit /b 1)

echo [3/3] Khoi dong backend. Giu cua so nay mo trong luc demo, bam Ctrl+C de dung.
call npm.cmd start
pause
