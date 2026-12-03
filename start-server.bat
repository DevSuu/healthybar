@echo off
chcp 65001 >nul
title HealthyBar Docker Manager
cd /d "%~dp0"
docker compose up -d --build
start "" "http://localhost:3456"
echo Server HealthyBar đang chạy 24/7 trên Docker (Cổng 3456)!
pause
