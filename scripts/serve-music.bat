@echo off
rem CDJDeck: share a music folder over Wi-Fi so the iPad can see it.
rem Double-click this file, or drag a folder onto it.
rem   serve-music.bat "D:\Music\dj" 8080
setlocal
chcp 65001 >nul
set "HERE=%~dp0"
set "MUSIC=%~1"
set "PORT=%~2"
if "%MUSIC%"=="" set "MUSIC=%USERPROFILE%\Music"
if "%PORT%"=="" set "PORT=8080"
powershell -NoProfile -ExecutionPolicy Bypass -File "%HERE%serve-music.ps1" -Folder "%MUSIC%" -Port %PORT%
echo.
pause
