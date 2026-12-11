@echo off
rem CDJDeck: stop the music server and free the port.
rem   stop-music.bat          -- port 8080
rem   stop-music.bat 8090     -- another port
setlocal
chcp 65001 >nul
set "HERE=%~dp0"
set "PORT=%~1"
if "%PORT%"=="" set "PORT=8080"
powershell -NoProfile -ExecutionPolicy Bypass -File "%HERE%serve-music.ps1" -Stop -Port %PORT%
