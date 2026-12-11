@echo off
rem CDJDeck: show this PC's address for the iPad.
rem   ip-music.bat           -- with port 8080
rem   ip-music.bat 8090      -- with another port
setlocal
chcp 65001 >nul
set "HERE=%~dp0"
set "PORT=%~1"
if "%PORT%"=="" set "PORT=8080"
powershell -NoProfile -ExecutionPolicy Bypass -File "%HERE%serve-music.ps1" -ShowIp -Port %PORT%
