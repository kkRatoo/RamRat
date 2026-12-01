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
#
#  Diagnostico: tudo fica registrado em app\launcher.log
# =====================================================================

param(
    [switch]$Instalar,
    [switch]$Remover
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms

$app    = $PSScriptRoot
$tarefa = 'Auto Otimizador - Elliot'
$log    = Join-Path $app 'launcher.log'

function Write-Diag([string]$texto) {
    try {
        $linha = "[{0}] {1}" -f (Get-Date -Format 'dd/MM/yyyy HH:mm:ss'), $texto
        Add-Content -Path $log -Value $linha -Encoding UTF8
    } catch { }
}

function Mostrar-Erro([string]$texto) {
    [void][System.Windows.Forms.MessageBox]::Show($texto, 'RamRat', 'OK', 'Warning')
}

function Mostrar-Aviso([string]$texto) {
    [void][System.Windows.Forms.MessageBox]::Show($texto, 'RamRat', 'OK', 'Information')
}

function Test-Admin {
    return ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# Pasta onde a tarefa agendada manda abrir o app ('' se nao der pra descobrir)
function Get-PastaTarefa {
    try {
        $t = Get-ScheduledTask -TaskName $tarefa -ErrorAction Stop
        $args = "$($t.Actions[0].Arguments)"
        if (-not $args) { return '' }
        $m = [regex]::Match($args, '"([^"]+\.(vbs|ps1|exe))"')
        if (-not $m.Success) { return '' }
        return (Split-Path -Parent $m.Groups[1].Value)
    } catch { return '' }
}

function Test-Tarefa {
    try { $null = Get-ScheduledTask -TaskName $tarefa -ErrorAction Stop; return $true }
    catch { return $false }
}

# Tarefa existe E aponta para uma pasta que ainda existe
function Test-TarefaBoa {
    if (-not (Test-Tarefa)) { return $false }
    $pasta = Get-PastaTarefa
    if (-not $pasta) { return $false }
    return (Test-Path $pasta)
}

function Reiniciar-Elevado([string]$extra) {
    $argumentos = '-NoProfile -ExecutionPolicy Bypass -File "' + $PSCommandPath + '"'
    if ($extra) { $argumentos += ' ' + $extra }
    try {
        Start-Process -FilePath 'powershell.exe' -Verb RunAs -Wait -ArgumentList $argumentos
        return $true
    } catch {
        Write-Diag "Elevacao recusada/falhou: $($_.Exception.Message)"
        return $false
    }
}

function Get-JanelaApp {
    return @(Get-Process powershell -ErrorAction SilentlyContinue |
             Where-Object { $_.MainWindowTitle -like '*Otimizador*' })
}

function Aguardar-Janela([int]$segundos) {
    $limite = (Get-Date).AddSeconds($segundos)
    while ((Get-Date) -lt $limite) {
        if ((Get-JanelaApp).Count -gt 0) { return $true }
        Start-Sleep -Milliseconds 400
    }
    return $false
}

# Tenta abrir o app. Retorna o caminho usado, ou '' se nao conseguiu.
function Iniciar-App {
    # 1) Caminho normal: tarefa agendada (abre ja elevado, sem UAC)
    if (Test-TarefaBoa) {
        for ($tentativa = 1; $tentativa -le 2; $tentativa++) {
            $rc = (Start-Process -FilePath 'schtasks.exe' -ArgumentList "/Run /TN `"$tarefa`"" -WindowStyle Hidden -PassThru -Wait).ExitCode
            Write-Diag "schtasks /Run (tentativa $tentativa) -> codigo $rc"
            if ($rc -eq 0 -and (Aguardar-Janela 6)) {
                Write-Diag 'Janela apareceu (via tarefa)'
                return 'tarefa'
            }
            try {
                $i = Get-ScheduledTaskInfo -TaskName $tarefa -ErrorAction Stop
                Write-Diag ("Tarefa sem efeito | ultima execucao=" + $i.LastRunTime + " | resultado=0x" + ('{0:X}' -f $i.LastTaskResult))
            } catch { Write-Diag "Nao consegui ler o estado da tarefa: $($_.Exception.Message)" }
            Start-Sleep -Milliseconds 800
        }
    } elseif (Test-Tarefa) {
        Write-Diag 'Tarefa existe mas aponta para uma pasta que nao existe mais'
    } else {
        Write-Diag 'Tarefa agendada nao existe'
    }

    # 2) Reserva: abre direto desta pasta (sem privilegios extras)
    $vbs = Join-Path $app 'Iniciar.vbs'
    if (Test-Path $vbs) {
        try {
            Start-Process -FilePath 'wscript.exe' -ArgumentList ('"' + $vbs + '"') -WindowStyle Hidden
            Write-Diag 'Aberto por Iniciar.vbs (sem tarefa)'
            if (Aguardar-Janela 8) {
                Write-Diag 'Janela apareceu (via Iniciar.vbs)'
                return 'iniciar.vbs'
            }
            Write-Diag 'Iniciar.vbs rodou mas nenhuma janela apareceu'
        } catch {
            Write-Diag "Falha no Iniciar.vbs: $($_.Exception.Message)"
        }
    } else {
        Write-Diag 'Iniciar.vbs nao encontrado na pasta app'
    }

    return ''
}

Write-Diag ('--- inicio | pasta=' + $app + ' | admin=' + (Test-Admin) + ' | tarefa=' + (Test-Tarefa) + ' | tarefaBoa=' + (Test-TarefaBoa) + ' | args=' + ($Instalar.IsPresent) + '/' + ($Remover.IsPresent))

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
        Get-JanelaApp | ForEach-Object { Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue }
    } catch { }

    $erro = $false
    try {
        if (Test-Tarefa) { Unregister-ScheduledTask -TaskName $tarefa -Confirm:$false -ErrorAction Stop }
        Write-Diag 'Tarefa removida'
    } catch { $erro = $true; Write-Diag "Falha ao remover tarefa: $($_.Exception.Message)" }

    $atalhos = @(
        (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Auto Otimizador.lnk'),
        (Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Auto Otimizador.lnk'),
        (Join-Path $app 'Auto Otimizador.lnk')
    )
    foreach ($a in $atalhos) {
        if ($a -and (Test-Path $a)) {
            Remove-Item $a -Force -ErrorAction SilentlyContinue
            Write-Diag "Atalho removido: $a"
        }
    }

    if ($erro) {
        Mostrar-Erro 'Nao consegui remover a tarefa agendada.'
        exit 1
    }
    Mostrar-Aviso 'RamRat removido do sistema. A pasta do app pode ser apagada.'
    exit 0
}

# ---------------- Instalar (primeira vez, forcado ou tarefa quebrada) ----------------
if ($Instalar -or -not (Test-TarefaBoa)) {
    if (-not (Test-Admin)) {
        if (-not (Reiniciar-Elevado '-Instalar')) {
            Mostrar-Erro ("Permissao de administrador negada.`n`nSem ela o app funciona, mas sem iniciar elevado e sem limpeza de cache.")
            exit 1
        }
        # A janela elevada instalou e ja abriu o app
        exit 0
    }

    try {
        Write-Diag 'Instalando (registrar-tarefa-admin.ps1)...'
        & (Join-Path $app 'registrar-tarefa-admin.ps1')
        Write-Diag ('Instalacao concluida | pasta da tarefa=' + (Get-PastaTarefa))
    } catch {
        Write-Diag "Falha na instalacao: $($_.Exception.Message)"
        Mostrar-Erro ("Falha ao instalar: " + $_.Exception.Message)
        exit 1
    }
}

# ---------------- Abrir ----------------
$via = Iniciar-App
if (-not $via) {
    Mostrar-Erro ("Nao consegui abrir a janela do app.`n`nSe o ratinho ja estiver na bandeja (perto do relogio), clique nele que a janela volta.`n`nCaso contrario, tente:`n  RamRat.cmd -Instalar`n`nLog com os detalhes:`n$log")
    exit 1
}

Write-Diag 'Concluido com sucesso.'
exit 0
