@echo off
rem CDJDeck: allow inbound connections on the music port (private network).
rem Windows will ask for administrator rights.
rem   allow-firewall.bat          -- port 8080
rem   allow-firewall.bat 8090     -- another port
setlocal
chcp 65001 >nul
set "HERE=%~dp0"
set "PORT=%~1"
if "%PORT%"=="" set "PORT=8080"
powershell -NoProfile -ExecutionPolicy Bypass -File "%HERE%serve-music.ps1" -OpenFirewall -Port %PORT%
