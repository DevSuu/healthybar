@echo off
chcp 65001 >nul
title HealthyBar Local Server (Port 3456)
cd /d "%~dp0"
start "" "http://localhost:3456"
node server\server.js
pause
