@echo off
rem CDJDeck: share a music folder over Wi-Fi so the iPad can see it.
rem
rem By default it shares the folder this file sits in, including every
rem subfolder: put both files into your music folder and double-click.
rem
rem   serve-music.bat                 -- share this folder
rem   drag a folder onto this file    -- share that folder instead
rem   serve-music.bat 8090            -- this folder, another port
rem   serve-music.bat "D:\Music" 8090 -- folder and port
setlocal
chcp 65001 >nul
set "HERE=%~dp0"
set "MUSIC=%~1"
set "PORT=%~2"

rem First argument: a folder if it exists, otherwise it is the port.
if "%MUSIC%"=="" goto :ready
if exist "%MUSIC%\" goto :ready
set "PORT=%MUSIC%"
set "MUSIC="

:ready
if "%PORT%"=="" set "PORT=8080"
if "%MUSIC%"=="" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%HERE%serve-music.ps1" -Port %PORT%
) else (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%HERE%serve-music.ps1" -Folder "%MUSIC%" -Port %PORT%
)
echo.
pause
