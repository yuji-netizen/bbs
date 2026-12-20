@echo off
cd /d "%~dp0"
start "" http://localhost:3000
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0server.ps1"
pause
