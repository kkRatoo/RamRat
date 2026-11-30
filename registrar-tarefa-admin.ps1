# =====================================================================
#  Registra o Auto Otimizador como TAREFA AGENDADA com privilegios
#  elevados. Assim ele inicia como administrador sem pedir UAC.
#  Precisa rodar como administrador (o chamador pede o UAC uma vez).
# =====================================================================

$ErrorActionPreference = 'Stop'
$dir      = $PSScriptRoot
$taskName = 'Auto Otimizador - Elliot'
$vbs      = Join-Path $dir 'Iniciar.vbs'
$ws       = Join-Path $dir 'Abrir.vbs'

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) { throw 'Precisa rodar como administrador.' }

Start-Transcript -Path (Join-Path $dir 'registro-tarefa.txt') -Force | Out-Null

# --- 1) Tarefa agendada (logon do usuario, privilegios maximos) ---
$usuario = "$env:USERDOMAIN\$env:USERNAME"

$acao = New-ScheduledTaskAction -Execute 'wscript.exe' -Argument ('"' + $vbs + '"') -WorkingDirectory $dir
$gatilho = New-ScheduledTaskTrigger -AtLogOn -User $usuario
$config = New-ScheduledTaskSettingsSet `
    -AllowStartIfOnBatteries `
    -DontStopIfGoingOnBatteries `
    -StartWhenAvailable `
    -ExecutionTimeLimit ([TimeSpan]::Zero) `
    -MultipleInstances IgnoreNew
$principal = New-ScheduledTaskPrincipal -UserId $usuario -LogonType Interactive -RunLevel Highest

Register-ScheduledTask -TaskName $taskName -Action $acao -Trigger $gatilho `
    -Settings $config -Principal $principal -Force `
    -Description 'Inicia o Auto Otimizador elevado (sem UAC) quando o usuario entra.' | Out-Null

"Tarefa registrada: $taskName"

# --- 2) Remove o atalho antigo da pasta Startup (evita abrir 2x) ---
$startupLnk = Join-Path ([Environment]::GetFolderPath('Startup')) 'AutoOtimizador.lnk'
if (Test-Path $startupLnk) {
    Remove-Item $startupLnk -Force
    "Atalho antigo da pasta Startup removido."
}

# --- 3) Recria atalhos com AppUserModelID apontando para Abrir.vbs ---
$regScript = Join-Path $dir 'registrar-identidade.ps1'
if (Test-Path $regScript) {
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $regScript
}

# --- 4) Conferencia ---
""
"--- Tarefa ---"
$t = Get-ScheduledTask -TaskName $taskName
[pscustomobject]@{
    Nome    = $t.TaskName
    Estado  = $t.State
    Usuario = $t.Principal.UserId
    Nivel   = $t.Principal.RunLevel
    Logon   = $t.Principal.LogonType
} | Format-List

"--- Gatilhos ---"
$t.Triggers | ForEach-Object { $_.CimClass.CimClassName }

"--- Acao ---"
$t.Actions | ForEach-Object { "$($_.Execute) $($_.Arguments)" }

Stop-Transcript | Out-Null
