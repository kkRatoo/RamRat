@echo off
setlocal
cd /d "%~dp0"
title RamRat - instalacao

echo ==========================================================
echo   RamRat - instalacao
echo ==========================================================
echo.
echo Vai abrir uma janela pedindo permissao de administrador.
echo Aceite: ela cria a tarefa agendada (inicio elevado sem UAC)
echo e os atalhos na Area de Trabalho, Menu Iniciar e na pasta.
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Instalar.ps1"
if errorlevel 1 echo.
echo.
pause
