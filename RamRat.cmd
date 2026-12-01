@echo off
setlocal
cd /d "%~dp0"
title RamRat

powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0app\RamRat.ps1" %*
if errorlevel 1 pause
