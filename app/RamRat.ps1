# =====================================================================
#  RamRat - ponto de entrada unico.
#
#  Uso normal: duplo clique em RamRat.cmd
#    - se ainda nao estiver instalado, pede UAC uma vez, cria a tarefa
#      agendada (inicio elevado) e os atalhos, e ja abre o app
#    - se ja estiver instalado, apenas abre o app (sem UAC)
#
#  Opcoes (linha de comando):
#    -Instalar   forca reinstalar a tarefa e os atalhos
#    -Remover    remove a tarefa, os atalhos e fecha o app
# =====================================================================

param(
    [switch]$Instalar,
    [switch]$Remover
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms

$app      = $PSScriptRoot
$tarefa   = 'Auto Otimizador - Elliot'
$erro     = $false

function Mostrar-Erro([string]$texto) {
    [void][System.Windows.Forms.MessageBox]::Show($texto, 'RamRat', 'OK', 'Warning')
}

function Test-Tarefa {
    try { $null = Get-ScheduledTask -TaskName $tarefa -ErrorAction Stop; return $true }
    catch { return $false }
}

function Test-Admin {
    return ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Reiniciar-Elevado([string]$extra) {
    $argumentos = '-NoProfile -ExecutionPolicy Bypass -File "' + $PSCommandPath + '"'
    if ($extra) { $argumentos += ' ' + $extra }
    try {
        Start-Process -FilePath 'powershell.exe' -Verb RunAs -Wait -ArgumentList $argumentos
        return $true
    } catch {
        return $false
    }
}

function Iniciar-App {
    if (Test-Tarefa) {
        $rc = (Start-Process -FilePath 'schtasks.exe' -ArgumentList "/Run /TN `"$tarefa`"" -WindowStyle Hidden -PassThru -Wait).ExitCode
        if ($rc -eq 0) { return $true }
    }
    # Sem tarefa: abre direto (sem privilegios extras)
    try {
        Start-Process -FilePath 'wscript.exe' -ArgumentList ('"' + (Join-Path $app 'Iniciar.vbs') + '"') -WindowStyle Hidden
        return $true
    } catch {
        return $false
    }
}

# ---------------- Remover ----------------
if ($Remover) {
    if (-not (Test-Admin)) {
        if (-not (Reiniciar-Elevado '-Remover')) {
            Mostrar-Erro 'Permissao de administrador negada. Nada foi removido.'
            exit 1
        }
        exit 0
    }

    try {
        Get-Process powershell -ErrorAction SilentlyContinue |
            Where-Object { $_.MainWindowTitle -like '*Otimizador*' } |
            ForEach-Object { Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue }
    } catch { }

    try {
        if (Test-Tarefa) { Unregister-ScheduledTask -TaskName $tarefa -Confirm:$false -ErrorAction Stop }
    } catch { $erro = $true }

    $atalhos = @(
        (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Auto Otimizador.lnk'),
        (Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Auto Otimizador.lnk'),
        (Join-Path $app 'Auto Otimizador.lnk')
    )
    foreach ($a in $atalhos) {
        if ($a -and (Test-Path $a)) { Remove-Item $a -Force -ErrorAction SilentlyContinue }
    }

    if ($erro) {
        Mostrar-Erro 'Nao consegui remover a tarefa agendada.'
        exit 1
    }
    [void][System.Windows.Forms.MessageBox]::Show('RamRat removido do sistema. A pasta do app pode ser apagada.', 'RamRat', 'OK', 'Information')
    exit 0
}

# ---------------- Instalar (primeira vez ou forcado) ----------------
if ($Instalar -or -not (Test-Tarefa)) {
    if (-not (Test-Admin)) {
        if (-not (Reiniciar-Elevado '-Instalar')) {
            Mostrar-Erro ("Permissao de administrador negada.`n`nSem ela o app funciona, mas sem iniciar elevado e sem limpeza de cache.")
            exit 1
        }
        # A janela elevada instalou e ja abriu o app
        exit 0
    }

    try {
        & (Join-Path $app 'registrar-tarefa-admin.ps1')
    } catch {
        Mostrar-Erro ("Falha ao instalar: " + $_.Exception.Message)
        exit 1
    }
}

# ---------------- Abrir ----------------
if (-not (Iniciar-App)) {
    Mostrar-Erro 'Nao consegui abrir o app. Tente o atalho "Auto Otimizador" ou reinicie o PC.'
    exit 1
}
exit 0
