@echo off
setlocal
cd /d "%~dp0"
set "ACTION=%~1"
if "%ACTION%"=="" set "ACTION=start"
if /i "%ACTION%"=="start" goto :run
if /i "%ACTION%"=="stop" goto :run
if /i "%ACTION%"=="status" goto :run
echo Usage: start-server.bat [start^|stop^|status]
exit /b 1

:run
title HypixelRecreation server - %ACTION%
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\server-control.ps1" -Action %ACTION%
set "RC=%ERRORLEVEL%"
echo.
if not "%RC%"=="0" echo Server control exited with code %RC%.
pause
exit /b %RC%
