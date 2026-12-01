# Instalador do Auto Otimizador (RamRat)
# Cria a tarefa agendada elevada e os atalhos. Pede UAC uma vez.

$ErrorActionPreference = 'Stop'
$dir   = $PSScriptRoot
$alvo  = Join-Path $dir 'registrar-tarefa-admin.ps1'

if (-not (Test-Path $alvo)) {
    Write-Host "Nao encontrei $alvo" -ForegroundColor Red
    exit 1
}

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

if (-not $admin) {
    Write-Host ''
    Write-Host 'Pedindo permissao de administrador...' -ForegroundColor Cyan
    $argumentos = '-NoProfile -ExecutionPolicy Bypass -File "' + $alvo + '"'
    try {
        Start-Process -FilePath 'powershell.exe' -Verb RunAs -Wait -ArgumentList $argumentos
    } catch {
        Write-Host ''
        Write-Host 'Permissao negada. O app continua funcionando por Iniciar.vbs,' -ForegroundColor Yellow
        Write-Host 'mas sem limpeza de cache (que exige administrador).' -ForegroundColor Yellow
        exit 1
    }
    Write-Host ''
    Write-Host 'Pronto. Use o atalho "Auto Otimizador" na Area de Trabalho.' -ForegroundColor Green
    Write-Host 'Ele ja inicia como administrador, sem pedir UAC.' -ForegroundColor Green
    exit 0
}

# Ja elevado: roda o registro de verdade
& $alvo
