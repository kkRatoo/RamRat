<#
  ============================================================
   Auto Otimizador - Elliot  (interface WPF)
  ============================================================
  - Libera RAM (working set) sem matar processos
  - NAO apaga cache
  - Nunca toca em jogos, bancos, estudos ou navegador
  - Limpa sozinho ao passar do limite configurado
  ============================================================
#>
#Requires -Version 5.1

Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$ErrorActionPreference = 'SilentlyContinue'

# ---------------- Caminhos ----------------
$script:BaseDir    = Split-Path -Parent $MyInvocation.MyCommand.Path
$script:ConfigPath = Join-Path $script:BaseDir 'config.json'
$script:LogPath    = Join-Path $script:BaseDir 'log.txt'
$script:IcoPath    = Join-Path $script:BaseDir 'icon.ico'
$script:PngPath    = Join-Path $script:BaseDir 'icon.png'
$script:Saindo     = $false

# ---------------- API do Windows ----------------
Add-Type @"
using System;
using System.Runtime.InteropServices;

public class MemAPI
{
    [StructLayout(LayoutKind.Sequential)]
    public class MEMORYSTATUSEX
    {
        public uint  dwLength;
        public uint  dwMemoryLoad;
        public ulong ullTotalPhys;
        public ulong ullAvailPhys;
        public ulong ullTotalPageFile;
        public ulong ullAvailPageFile;
        public ulong ullTotalVirtual;
        public ulong ullAvailVirtual;
        public ulong ullAvailExtendedVirtual;
        public MEMORYSTATUSEX() { this.dwLength = (uint)Marshal.SizeOf(typeof(MEMORYSTATUSEX)); }
    }

    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern bool GlobalMemoryStatusEx([In, Out] MEMORYSTATUSEX lpBuffer);

    [DllImport("psapi.dll", SetLastError = true)]
    public static extern bool EmptyWorkingSet(IntPtr hProcess);

    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern IntPtr OpenProcess(uint dwDesiredAccess, bool bInheritHandle, int dwProcessId);

    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern bool CloseHandle(IntPtr hObject);
}
"@

# ---------------- API de cache (estilo Mem Reduct) ----------------
Add-Type @"
using System;
using System.Runtime.InteropServices;

public class CacheAPI
{
    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern bool SetSystemFileCacheSize(IntPtr minimumFileCacheSize, IntPtr maximumFileCacheSize, uint flags);

    [DllImport("ntdll.dll")]
    public static extern uint NtSetSystemInformation(int SystemInformationClass, ref int SystemInformation, int SystemInformationLength);

    [DllImport("advapi32.dll", SetLastError = true)]
    static extern bool OpenProcessToken(IntPtr process, uint access, out IntPtr token);

    [DllImport("advapi32.dll", SetLastError = true)]
    static extern bool LookupPrivilegeValue(string system, string name, out long luid);

    [DllImport("advapi32.dll", SetLastError = true)]
    static extern bool AdjustTokenPrivileges(IntPtr token, bool disableAll, ref TOKEN_PRIVILEGES state, uint length, IntPtr previous, IntPtr returnLength);

    [DllImport("kernel32.dll")]
    static extern IntPtr GetCurrentProcess();

    [StructLayout(LayoutKind.Sequential, Pack = 1)]
    struct TOKEN_PRIVILEGES
    {
        public int Count;
        public long Luid;
        public int Attributes;
    }

    public static bool EnablePrivilege(string name)
    {
        IntPtr token;
        if (!OpenProcessToken(GetCurrentProcess(), 0x28, out token)) return false;
        long luid;
        if (!LookupPrivilegeValue(null, name, out luid)) return false;
        var tp = new TOKEN_PRIVILEGES();
        tp.Count = 1;
        tp.Luid = luid;
        tp.Attributes = 2;
        return AdjustTokenPrivileges(token, false, ref tp, 0, IntPtr.Zero, IntPtr.Zero);
    }
}
"@

# ---------------- Identidade do app (taskbar) ----------------
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class AppId
{
    [DllImport("shell32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    public static extern int SetCurrentProcessExplicitAppUserModelID(string AppID);
}
"@
try { [void][AppId]::SetCurrentProcessExplicitAppUserModelID('Elliot.AutoOtimizador') } catch { }

# ---------------- Config padrao ----------------
$script:DefaultConfig = [ordered]@{
    Idioma              = 'pt'
    LimiteRAMPercent    = 80
    IntervaloSegundos   = 30
    CooldownSegundos    = 120
    OtimizarAutomatico  = $true
    LimparCache         = $false
    TamanhoMinimoMB     = 80
    ProcessosProtegidos = @(
        'brave', 'chrome', 'msedge', 'firefox', 'opera', 'vivaldi', 'thorium',
        'steam', 'steamwebhelper', 'steamservice', 'gameoverlayui', 'discord',
        'curseforge', 'blitz', 'epicgameslauncher', 'eadesktop', 'origin', 'eaapp',
        'battle.net', 'galaxyclient', 'ubisoftconnect', 'rockstarlauncher',
        'bio4', 're4', 'xboxapp', 'gamingservices', 'gameinput',
        'pbsvc', 'pbsvca', 'pnkbstra', 'easyanticheat', 'beservice',
        'razer synapse', 'razercentral', 'rzaction', 'cortex',
        'armoury', 'lightingservice',
        # Adicione aqui os modulos de seguranca do seu banco ou programa
        'core',
        'mysqld', 'mysql', 'wsl', 'wslhost', 'vmmem', 'w3wp', 'msmq', 'vmcompute',
        'opencode', 'node', 'code', 'wscript', 'cscript'
    )
}

$script:NuncaTocar = @(
    'system', 'idle', 'registry', 'memory compression', 'secure system',
    'csrss', 'wininit', 'winlogon', 'services', 'lsass', 'smss', 'svchost',
    'fontdrvhost', 'dwm', 'sihost', 'taskhostw', 'ctfmon', 'explorer',
    'runtimebroker', 'searchhost', 'startmenuexperiencehost',
    'shellexperiencehost', 'textinputhost', 'audiodg', 'conhost',
    'powershell', 'pwsh', 'msmpeng', 'nissrv', 'securityhealthservice'
)

# ---------------- Funcoes ----------------
function Get-Config {
    if (Test-Path $script:ConfigPath) {
        try {
            $c = Get-Content $script:ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($c.LimiteRAMPercent) {
                if ($null -eq $c.LimparCache) {
                    $c | Add-Member -NotePropertyName LimparCache -NotePropertyValue $false -Force
                }
                # Configs antigas nao tem o campo de idioma
                if (-not $c.PSObject.Properties.Match('Idioma').Count) {
                    $c | Add-Member -NotePropertyName Idioma -NotePropertyValue 'pt' -Force
                }
                return $c
            }
        } catch { }
    }
    $novo = [pscustomobject]$script:DefaultConfig
    try { $novo | ConvertTo-Json -Depth 5 | Set-Content $script:ConfigPath -Encoding UTF8 } catch { }
    return $novo
}

function Save-Config {
    try { $script:Config | ConvertTo-Json -Depth 5 | Set-Content $script:ConfigPath -Encoding UTF8 } catch { }
}

function Write-Log([string]$texto) {
    try {
        $linha = "[{0}] {1}" -f (Get-Date -Format 'dd/MM/yyyy HH:mm:ss'), $texto
        Add-Content -Path $script:LogPath -Value $linha -Encoding UTF8
        $l = @(Get-Content $script:LogPath -ErrorAction SilentlyContinue)
        if ($l.Count -gt 800) { $l | Select-Object -Last 500 | Set-Content $script:LogPath -Encoding UTF8 }
    } catch { }
}

# ---------------- Idioma ----------------
# 'pt' (padrao) ou 'en'. Definido em config.json -> "Idioma".
$script:Idioma = 'pt'

function L([string]$pt, [string]$en) {
    if ($script:Idioma -eq 'en') { return $en }
    return $pt
}

function Num([double]$valor, [string]$formato) {
    # Formata sempre igual, independente da cultura do Windows
    $s = [string]::Format([System.Globalization.CultureInfo]::InvariantCulture, $formato, $valor)
    if ($script:Idioma -eq 'en') { return $s }
    return $s.Replace('.', ',')
}

function Get-Ram {
    $m = [MemAPI+MEMORYSTATUSEX]::new()
    if (-not [MemAPI]::GlobalMemoryStatusEx($m)) { return $null }
    $total = [double]$m.ullTotalPhys
    $free  = [double]$m.ullAvailPhys
    $used  = $total - $free
    [pscustomobject]@{
        TotalGB = [math]::Round($total / 1GB, 2)
        LivreGB = [math]::Round($free  / 1GB, 2)
        UsadaGB = [math]::Round($used  / 1GB, 2)
        Percent = [math]::Round(($used / $total) * 100, 1)
    }
}

function Get-CpuPercent {
    try {
        $p = Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -ErrorAction Stop |
             Where-Object { $_.Name -eq '_Total' }
        return [int]$p.PercentProcessorTime
    } catch { return -1 }
}

function Invoke-LimpezaCache {
    if (-not $script:IsAdmin) { return $false }

    try {
        [void][CacheAPI]::EnablePrivilege('SeIncreaseQuotaPrivilege')
        [void][CacheAPI]::EnablePrivilege('SeProfileSingleProcessPrivilege')
    } catch { }

    $ok = $false

    # Cache de arquivos do sistema (SetSystemFileCacheSize -1,-1 = esvazia)
    try {
        if ([CacheAPI]::SetSystemFileCacheSize([IntPtr](-1), [IntPtr](-1), 0)) { $ok = $true }
    } catch { }

    # Lista standby (o "cache" que o Windows usa para acelerar leituras)
    try {
        $cmd = 4
        if ([CacheAPI]::NtSetSystemInformation(80, [ref]$cmd, 4) -eq 0) { $ok = $true }
    } catch { }

    # Lista modificada (paginas sujas em espera)
    try {
        $cmd = 3
        [void][CacheAPI]::NtSetSystemInformation(80, [ref]$cmd, 4)
    } catch { }

    return $ok
}

function Invoke-Limpeza {
    $antes = Get-Ram
    if (-not $antes) { return $null }

    $minimo = [double]$script:Config.TamanhoMinimoMB * 1MB
    $bloqueados = @($script:Config.ProcessosProtegidos) + $script:NuncaTocar

    $alvos = Get-Process -ErrorAction SilentlyContinue | Where-Object {
        $_.Id -ne $PID -and
        $_.WorkingSet64 -ge $minimo -and
        $bloqueados -notcontains $_.ProcessName.ToLower()
    }

    $ok = 0; $negado = 0
    foreach ($p in $alvos) {
        $h = [MemAPI]::OpenProcess(0x0500, $false, $p.Id)
        if ($h -eq [IntPtr]::Zero) { $negado++; continue }
        try {
            if ([MemAPI]::EmptyWorkingSet($h)) { $ok++ } else { $negado++ }
        } finally { [void][MemAPI]::CloseHandle($h) }
    }

    $cacheInfo = ''
    if ($script:Config.LimparCache) {
        if (Invoke-LimpezaCache) { $cacheInfo = (L ', cache limpo' ', cache cleaned') }
        elseif (-not $script:IsAdmin) { $cacheInfo = (L ', cache sem admin' ', cache skipped (no admin)') }
        else { $cacheInfo = (L ', cache falhou' ', cache failed') }
    }

    Start-Sleep -Milliseconds 1200
    $depois = Get-Ram
    $difPercent = [math]::Max(0, $antes.Percent - $depois.Percent)
    $liberado = [math]::Round(($difPercent / 100) * $depois.TotalGB, 2)

    $msg = ((L 'Limpeza: {0} processos, {1} GB liberados{2}' 'Cleanup: {0} processes, {1} GB freed{2}') -f $ok, (Num $liberado '{0:0.00}'), $cacheInfo)
    Write-Log ("{0} | RAM {1}% -> {2}%" -f $msg, $antes.Percent, $depois.Percent)

    [pscustomobject]@{ Ok = $ok; Negado = $negado; LiberadoGB = $liberado; Ram = $depois; Mensagem = $msg }
}

function Get-LinkStartup {
    Join-Path ([Environment]::GetFolderPath('Startup')) 'AutoOtimizador.lnk'
}

# Tarefa agendada (inicia elevado, sem UAC)
$script:TaskName = 'Auto Otimizador - Elliot'

function Test-Tarefa {
    try { $null = Get-ScheduledTask -TaskName $script:TaskName -ErrorAction Stop; return $true }
    catch { return $false }
}

function Get-StartupAtivo {
    if (Test-Tarefa) {
        try {
            $t = Get-ScheduledTask -TaskName $script:TaskName -ErrorAction Stop
            return ($t.State -ne 'Disabled')
        } catch { return $false }
    }
    return (Test-Path (Get-LinkStartup))
}

function Set-Startup([bool]$ativar) {
    # 1) Se a tarefa agendada existe, liga/desliga por ela
    if (Test-Tarefa) {
        try {
            if ($ativar) {
                Enable-ScheduledTask -TaskName $script:TaskName -ErrorAction Stop | Out-Null
                Write-Log 'Iniciar com o Windows: ATIVADO (tarefa agendada)'
            } else {
                Disable-ScheduledTask -TaskName $script:TaskName -ErrorAction Stop | Out-Null
                Write-Log 'Iniciar com o Windows: DESATIVADO (tarefa agendada)'
            }
            return
        } catch {
            Write-Log "Falha ao alterar a tarefa: $($_.Exception.Message)"
        }
    }

    # 2) Fallback: atalho na pasta Startup
    $lnk = Get-LinkStartup
    try {
        if ($ativar) {
            # Reaproveita o atalho principal (mantem AUMID + icone do rato)
            $baseLnk = Join-Path $script:BaseDir 'Auto Otimizador.lnk'
            if (Test-Path $baseLnk) {
                Copy-Item $baseLnk $lnk -Force
            } else {
                $ws = New-Object -ComObject WScript.Shell
                $s  = $ws.CreateShortcut($lnk)
                $s.TargetPath       = 'wscript.exe'
                $s.Arguments        = '"' + (Join-Path $script:BaseDir 'Iniciar.vbs') + '"'
                $s.WorkingDirectory = $script:BaseDir
                $s.WindowStyle      = 7
                $s.Description      = 'Auto Otimizador - Elliot'
                $s.IconLocation     = (Join-Path $script:BaseDir 'icon.ico') + ',0'
                $s.Save()
            }
            Write-Log 'Iniciar com o Windows: ATIVADO'
        } else {
            Remove-Item $lnk -Force -ErrorAction SilentlyContinue
            Write-Log 'Iniciar com o Windows: DESATIVADO'
        }
    } catch { }
}

function Sair-App {
    $script:Saindo = $true
    try { $tray.Visible = $false } catch { }
    try { $win.Close() } catch { }
    if ($script:App) { $script:App.Shutdown() }
}

function Esconder-Janela {
    $win.Hide()
    Write-Log 'Janela escondida (continua na bandeja)'
    if (-not $script:AvisouBandeja) {
        $script:AvisouBandeja = $true
        Notificar 'Auto Otimizador' (L 'Continua rodando na bandeja. Clique no ratinho para abrir.' 'Still running in the tray. Click the rat icon to open.') 'info'
    }
}

# ---------------- Estado ----------------
$script:IsAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
$script:Config = Get-Config

# Idioma da interface: config -> "Idioma": "pt" (padrao) ou "en"
if ("$($script:Config.Idioma)".ToLower().StartsWith('en')) { $script:Idioma = 'en' } else { $script:Idioma = 'pt' }

# ---------------- Instancia unica ----------------
$script:MutexName     = 'Global\Elliot.AutoOtimizador.Mutex'
$script:ShowEventName = 'Global\Elliot.AutoOtimizador.Show'
$script:Mutex = New-Object System.Threading.Mutex($false, $script:MutexName)

$adquiriu = $false
for ($i = 0; $i -lt 6; $i++) {
    try {
        if ($script:Mutex.WaitOne(250)) { $adquiriu = $true; break }
    } catch [System.Threading.AbandonedMutexException] {
        $adquiriu = $true; break
    } catch { }
}

if (-not $adquiriu) {
    # Ja existe uma instancia rodando: pede para ela mostrar a janela e sai
    try {
        $ev = [System.Threading.EventWaitHandle]::OpenExisting($script:ShowEventName)
        [void]$ev.Set()
        $ev.Dispose()
    } catch { }
    exit
}

# Auto-elevacao: cache ligado + sem admin -> reabre elevado sozinho (uma vez)
if ($script:Config.LimparCache -and -not $script:IsAdmin) {
    Write-Log 'Cache ligado e sem admin: reabrindo como administrador...'
    try {
        try { $script:Mutex.ReleaseMutex(); $script:Mutex.Dispose() } catch { }
        Start-Process -FilePath 'wscript.exe' `
            -ArgumentList ('"' + (Join-Path $script:BaseDir 'Iniciar.vbs') + '"') `
            -Verb RunAs -ErrorAction Stop
        exit
    } catch {
        Write-Log "Elevacao cancelada/falhou: $($_.Exception.Message)"
        try {
            $script:Mutex = New-Object System.Threading.Mutex($false, $script:MutexName)
            [void]$script:Mutex.WaitOne(1000)
        } catch { }
    }
}

# Evento usado por uma segunda instancia para pedir "mostrar janela"
$script:ShowEvt = New-Object System.Threading.EventWaitHandle(
    $false, [System.Threading.EventResetMode]::AutoReset, $script:ShowEventName)

$script:UltimaVerificacao = Get-Date
$script:ProximaAuto = Get-Date
$script:Tick = 0
$script:App = $null
$script:AvisouBandeja = $false
Write-Log "Iniciado (WPF). Admin=$($script:IsAdmin) Limite=$($script:Config.LimiteRAMPercent)% Cache=$($script:Config.LimparCache) Intervalo=$($script:Config.IntervaloSegundos)s"

# ---------------- XAML ----------------
$xamlTexto = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Auto Otimizador" Width="480" Height="675"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        ResizeMode="NoResize" WindowStartupLocation="CenterScreen"
        FontFamily="Segoe UI" UseLayoutRounding="True"
        TextOptions.TextFormattingMode="Display">

  <Window.Resources>

    <Style x:Key="WinBtn" TargetType="Button">
      <Setter Property="Width" Value="30"/>
      <Setter Property="Height" Value="26"/>
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Foreground" Value="#8A8FA3"/>
      <Setter Property="BorderThickness" Value="0"/>
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="{TemplateBinding Background}" CornerRadius="7">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="b" Property="Background" Value="#20233A"/>
                <Setter Property="Foreground" Value="#F2F3F7"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="WinBtnClose" TargetType="Button" BasedOn="{StaticResource WinBtn}">
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="{TemplateBinding Background}" CornerRadius="7">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="b" Property="Background" Value="#FF3B5C"/>
                <Setter Property="Foreground" Value="White"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="StepBtn" TargetType="Button">
      <Setter Property="Width" Value="30"/>
      <Setter Property="Height" Value="30"/>
      <Setter Property="Background" Value="#1E2233"/>
      <Setter Property="Foreground" Value="#C9CCDA"/>
      <Setter Property="BorderThickness" Value="0"/>
      <Setter Property="FontSize" Value="15"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="{TemplateBinding Background}" CornerRadius="9">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="b" Property="Background" Value="#2A2E42"/>
                <Setter Property="Foreground" Value="White"/>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Setter TargetName="b" Property="Background" Value="#343A55"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="LangBtn" TargetType="Button">
      <Setter Property="Width" Value="28"/>
      <Setter Property="Height" Value="20"/>
      <Setter Property="Background" Value="#1E2233"/>
      <Setter Property="Foreground" Value="#6E7387"/>
      <Setter Property="BorderThickness" Value="0"/>
      <Setter Property="FontSize" Value="10"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="{TemplateBinding Background}" CornerRadius="6">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="b" Property="Background" Value="#2A2E42"/>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Setter TargetName="b" Property="Background" Value="#343A55"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="MainBtn" TargetType="Button">
      <Setter Property="Foreground" Value="White"/>
      <Setter Property="FontSize" Value="14"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" CornerRadius="12">
              <Border.Background>
                <LinearGradientBrush StartPoint="0,0" EndPoint="1,0">
                  <GradientStop Color="#4F7CFF" Offset="0"/>
                  <GradientStop Color="#8A5CF6" Offset="1"/>
                </LinearGradientBrush>
              </Border.Background>
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="b" Property="Opacity" Value="0.87"/>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Setter TargetName="b" Property="Opacity" Value="0.68"/>
              </Trigger>
              <Trigger Property="IsEnabled" Value="False">
                <Setter TargetName="b" Property="Opacity" Value="0.45"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Switch" TargetType="CheckBox">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="CheckBox">
            <Grid Width="44" Height="24" Background="Transparent">
              <Border x:Name="track" CornerRadius="12" Background="#2A2E42"/>
              <Ellipse x:Name="thumb" Width="18" Height="18" Fill="#8A8FA3"
                       HorizontalAlignment="Left" Margin="3,0,0,0"/>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="track" Property="Background" Value="#4F7CFF"/>
                <Setter TargetName="thumb" Property="Fill" Value="White"/>
                <Setter TargetName="thumb" Property="HorizontalAlignment" Value="Right"/>
                <Setter TargetName="thumb" Property="Margin" Value="0,0,3,0"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

  </Window.Resources>

  <Border Margin="14" CornerRadius="18" Background="#0F1015"
          BorderBrush="#23263A" BorderThickness="1">
    <Border.Effect>
      <DropShadowEffect BlurRadius="26" ShadowDepth="0" Opacity="0.55" Color="Black"/>
    </Border.Effect>

    <Grid Margin="20,16,20,18">
      <Grid.RowDefinitions>
        <RowDefinition Height="Auto"/>
        <RowDefinition Height="Auto"/>
        <RowDefinition Height="Auto"/>
        <RowDefinition Height="Auto"/>
        <RowDefinition Height="Auto"/>
        <RowDefinition Height="Auto"/>
        <RowDefinition Height="*"/>
      </Grid.RowDefinitions>

      <!-- Cabecalho -->
      <Grid x:Name="header" Grid.Row="0" Height="34" Background="Transparent">
        <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
          <Border Width="30" Height="30" CornerRadius="15" Background="#F2F3F7" Margin="0,0,10,0">
            <Image x:Name="imgIcon" Width="22" Height="22"/>
          </Border>
          <TextBlock Text="Auto Otimizador" FontSize="14" FontWeight="SemiBold"
                     Foreground="#F2F3F7" VerticalAlignment="Center"/>
          <TextBlock Text="Elliot" FontSize="11" Foreground="#6E7387"
                     Margin="8,1,0,0" VerticalAlignment="Center"/>
        </StackPanel>
        <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center">
          <Button x:Name="btnMin" Content="&#8212;" Style="{StaticResource WinBtn}"/>
          <Button x:Name="btnClose" Content="&#10005;" Style="{StaticResource WinBtnClose}" Margin="4,0,0,0"/>
        </StackPanel>
      </Grid>

      <!-- Cartao principal -->
      <Border Grid.Row="1" Margin="0,16,0,0" CornerRadius="16" Background="#151722"
              BorderBrush="#20233A" BorderThickness="1" Padding="20,18,20,18">
        <StackPanel>
          <Grid>
            <StackPanel Orientation="Horizontal" VerticalAlignment="Bottom">
              <TextBlock x:Name="txtPercent" Text="--" FontSize="50" FontWeight="Bold" Foreground="#F2F3F7"/>
              <TextBlock Text="%" FontSize="19" Foreground="#6E7387" Margin="3,0,0,8" VerticalAlignment="Bottom"/>
            </StackPanel>
            <StackPanel HorizontalAlignment="Right" VerticalAlignment="Center">
              <TextBlock Text="RAM em uso" FontSize="11" Foreground="#6E7387" HorizontalAlignment="Right"/>
              <TextBlock x:Name="txtRam" Text="-- / -- GB" FontSize="13" Foreground="#C9CCDA"
                         HorizontalAlignment="Right" Margin="0,3,0,0"/>
            </StackPanel>
          </Grid>

          <Border x:Name="barTrack" Height="10" CornerRadius="5" Background="#22263A" Margin="0,14,0,0">
            <Border x:Name="barFill" HorizontalAlignment="Left" CornerRadius="5" Width="0">
              <Border.Background>
                <LinearGradientBrush StartPoint="0,0" EndPoint="1,0">
                  <GradientStop Color="#4F7CFF" Offset="0"/>
                  <GradientStop Color="#8A5CF6" Offset="1"/>
                </LinearGradientBrush>
              </Border.Background>
            </Border>
          </Border>

          <StackPanel Orientation="Horizontal" Margin="0,14,0,0">
            <Border Background="#1E2233" CornerRadius="8" Padding="10,5" Margin="0,0,8,0">
              <StackPanel Orientation="Horizontal">
                <TextBlock Text="CPU " Foreground="#6E7387" FontSize="11"/>
                <TextBlock x:Name="txtCpu" Text="--" Foreground="#C9CCDA" FontSize="11" FontWeight="SemiBold"/>
              </StackPanel>
            </Border>
            <Border Background="#1E2233" CornerRadius="8" Padding="10,5">
              <StackPanel Orientation="Horizontal">
                <TextBlock Text="Processos " Foreground="#6E7387" FontSize="11"/>
                <TextBlock x:Name="txtProc" Text="--" Foreground="#C9CCDA" FontSize="11" FontWeight="SemiBold"/>
              </StackPanel>
            </Border>
          </StackPanel>
        </StackPanel>
      </Border>

      <TextBlock Grid.Row="2" Text="LIMPEZA AUTOM&#193;TICA" FontSize="10" FontWeight="SemiBold"
                 Foreground="#5C6175" Margin="3,18,0,8"/>

      <!-- Configuracoes -->
      <Border Grid.Row="3" CornerRadius="16" Background="#151722"
              BorderBrush="#20233A" BorderThickness="1" Padding="18,14,18,14">
        <StackPanel>

          <Grid>
            <TextBlock Text="Limpar acima de" Foreground="#C9CCDA" FontSize="13" VerticalAlignment="Center"/>
            <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
              <Button x:Name="btnMenos" Content="&#8722;" Style="{StaticResource StepBtn}"/>
              <TextBlock x:Name="txtLimite" Text="80%" Foreground="#F2F3F7" FontSize="14"
                         FontWeight="SemiBold" Width="54" TextAlignment="Center" VerticalAlignment="Center"/>
              <Button x:Name="btnMais" Content="+" Style="{StaticResource StepBtn}"/>
            </StackPanel>
          </Grid>

          <Border Height="1" Background="#20233A" Margin="0,13"/>

          <Grid>
            <StackPanel>
              <TextBlock Text="Limpeza automatica" Foreground="#F2F3F7" FontSize="13"/>
              <TextBlock Text="Age quando a RAM passar do limite" Foreground="#6E7387" FontSize="10.5" Margin="0,2,0,0"/>
            </StackPanel>
            <CheckBox x:Name="chkAuto" Style="{StaticResource Switch}"
                      HorizontalAlignment="Right" VerticalAlignment="Center" IsChecked="True"/>
          </Grid>

          <Border Height="1" Background="#20233A" Margin="0,13"/>

          <Grid>
            <StackPanel>
              <TextBlock Text="Limpar cache do sistema" Foreground="#F2F3F7" FontSize="13"/>
              <TextBlock Text="Cache de arquivos + lista standby (admin)" Foreground="#6E7387" FontSize="10.5" Margin="0,2,0,0"/>
            </StackPanel>
            <CheckBox x:Name="chkCache" Style="{StaticResource Switch}"
                      HorizontalAlignment="Right" VerticalAlignment="Center"/>
          </Grid>

          <Border Height="1" Background="#20233A" Margin="0,13"/>

          <Grid>
            <StackPanel>
              <TextBlock Text="Iniciar com o Windows" Foreground="#F2F3F7" FontSize="13"/>
              <TextBlock Text="Abre junto com o sistema" Foreground="#6E7387" FontSize="10.5" Margin="0,2,0,0"/>
            </StackPanel>
            <CheckBox x:Name="chkStartup" Style="{StaticResource Switch}"
                      HorizontalAlignment="Right" VerticalAlignment="Center"/>
          </Grid>

        </StackPanel>
      </Border>

      <!-- Botao principal -->
      <Button x:Name="btnOtimizar" Grid.Row="4" Content="Otimizar agora" Height="48"
              Margin="0,16,0,0" Style="{StaticResource MainBtn}"/>

      <!-- Rodape -->
      <Grid Grid.Row="5" Margin="0,14,0,0">
        <StackPanel>
          <TextBlock x:Name="txtStatus" Text="Pronto." Foreground="#5FD08A" FontSize="12"/>
          <TextBlock x:Name="txtUltima" Text="Ultima limpeza: --" Foreground="#5C6175" FontSize="10.5" Margin="0,4,0,0"/>
        </StackPanel>
        <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Bottom">
          <Button x:Name="btnPt" Content="PT" Style="{StaticResource LangBtn}"/>
          <Button x:Name="btnEn" Content="EN" Style="{StaticResource LangBtn}" Margin="4,0,0,0"/>
        </StackPanel>
      </Grid>

    </Grid>
  </Border>
</Window>
'@

$xmlReader = New-Object System.Xml.XmlNodeReader ([xml]$xamlTexto)
$win = [System.Windows.Markup.XamlReader]::Load($xmlReader)

# ---------------- Controles ----------------
$header     = $win.FindName('header')
$imgIcon    = $win.FindName('imgIcon')
$btnMin     = $win.FindName('btnMin')
$btnClose   = $win.FindName('btnClose')
$txtPercent = $win.FindName('txtPercent')
$txtRam     = $win.FindName('txtRam')
$barTrack   = $win.FindName('barTrack')
$barFill    = $win.FindName('barFill')
$txtCpu     = $win.FindName('txtCpu')
$txtProc    = $win.FindName('txtProc')
$btnMenos   = $win.FindName('btnMenos')
$btnMais    = $win.FindName('btnMais')
$txtLimite  = $win.FindName('txtLimite')
$chkAuto    = $win.FindName('chkAuto')
$chkCache   = $win.FindName('chkCache')
$chkStartup = $win.FindName('chkStartup')
$btnOtimizar= $win.FindName('btnOtimizar')
$txtStatus  = $win.FindName('txtStatus')
$txtUltima  = $win.FindName('txtUltima')
$btnPt      = $win.FindName('btnPt')
$btnEn      = $win.FindName('btnEn')

# ---------------- Idioma: rotulos fixos da janela ----------------
$script:MapaTexto = @{}
$script:MapaTexto['RAM em uso']                                    = 'RAM in use'
$script:MapaTexto['Limpar acima de']                               = 'Clean up above'
$script:MapaTexto['Limpeza automatica']                            = 'Automatic cleanup'
$script:MapaTexto['Age quando a RAM passar do limite']              = 'Acts when RAM goes above the limit'
$script:MapaTexto['Limpar cache do sistema']                       = 'Clean system cache'
$script:MapaTexto['Cache de arquivos + lista standby (admin)']     = 'File cache + standby list (admin)'
$script:MapaTexto['Iniciar com o Windows']                         = 'Start with Windows'
$script:MapaTexto['Abre junto com o sistema']                      = 'Runs together with the system'
$script:MapaTexto['Otimizar agora']                                = 'Optimize now'
$script:MapaTexto['Pronto.']                                       = 'Ready.'
$script:MapaTexto['Ultima limpeza: --']                            = 'Last cleanup: --'
$script:MapaTexto['CPU ']                                          = 'CPU '
$script:MapaTexto['Processos ']                                    = 'Processes '
$script:MapaTexto[('LIMPEZA AUTOM' + [char]0xC1 + 'TICA')]         = 'AUTOMATIC CLEANUP'

# Guarda o texto original (PT) de cada rotulo: permite alternar nos dois sentidos
$script:Rotulos = New-Object System.Collections.ArrayList
$script:IgnorarRotulos = @('txtPercent','txtRam','txtCpu','txtProc','txtLimite',
                           'txtStatus','txtUltima','btnOtimizar','btnPt','btnEn')

function Coletar-Rotulos($el) {
    if ($null -eq $el) { return }
    try {
        $nome = ''
        if ($el -is [System.Windows.FrameworkElement]) { $nome = [string]$el.Name }
        if (-not $script:IgnorarRotulos.Contains($nome)) {
            if ($el -is [System.Windows.Controls.TextBlock]) {
                $t = [string]$el.Text
                if ($t) { [void]$script:Rotulos.Add([pscustomobject]@{ Obj = $el; Tipo = 'Text'; Pt = $t }) }
            } elseif ($el -is [System.Windows.Controls.ContentControl]) {
                $c = $el.Content
                if ($c -is [string] -and $c) {
                    [void]$script:Rotulos.Add([pscustomobject]@{ Obj = $el; Tipo = 'Content'; Pt = $c })
                }
            }
        }
    } catch { }

    try {
        foreach ($filho in [System.Windows.LogicalTreeHelper]::GetChildren($el)) {
            Coletar-Rotulos $filho
        }
    } catch { }
}

function Aplicar-Rotulos {
    foreach ($r in $script:Rotulos) {
        $texto = $r.Pt
        if ($script:Idioma -eq 'en' -and $script:MapaTexto.ContainsKey($r.Pt)) {
            $texto = $script:MapaTexto[$r.Pt]
        }
        try {
            if ($r.Tipo -eq 'Text') { $r.Obj.Text = $texto } else { $r.Obj.Content = $texto }
        } catch { }
    }

    # Destaque do idioma ativo (PT / EN no rodape)
    try {
        if ($script:Idioma -eq 'en') {
            $btnEn.Foreground = $corBranco; $btnEn.FontWeight = 'SemiBold'
            $btnPt.Foreground = $corCinza;  $btnPt.FontWeight = 'Normal'
        } else {
            $btnPt.Foreground = $corBranco; $btnPt.FontWeight = 'SemiBold'
            $btnEn.Foreground = $corCinza;  $btnEn.FontWeight = 'Normal'
        }
    } catch { }
}

function Aplicar-Idioma {
    Aplicar-Rotulos

    try {
        $miAbrir.Text = (L 'Abrir' 'Open')
        $miOtim.Text  = (L 'Otimizar agora' 'Optimize now')
        $miSair.Text  = (L 'Sair' 'Exit')
    } catch { }

    try { $btnOtimizar.Content = (L 'Otimizar agora' 'Optimize now') } catch { }

    if ($script:UltimaData) {
        $txtUltima.Text = (L 'Ultima limpeza: ' 'Last cleanup: ') + $script:UltimaData.ToString('dd/MM/yyyy HH:mm:ss')
    } else {
        $txtUltima.Text = (L 'Ultima limpeza: --' 'Last cleanup: --')
    }
    $txtStatus.Text = (L 'Pronto.' 'Ready.')
}

function Mudar-Idioma([string]$novo) {
    $script:Idioma = $novo
    try {
        $script:Config | Add-Member -NotePropertyName Idioma -NotePropertyValue $novo -Force
        Save-Config
    } catch { }
    Aplicar-Idioma
    Write-Log "Idioma alterado para: $novo"
}

Coletar-Rotulos $win

# ---------------- Icones ----------------
# Janela/taskbar: usa o PNG (o ICO com frames PNG pode falhar no WPF do .NET 4.8)
if (Test-Path $script:PngPath) {
    try { $win.Icon = New-Object System.Windows.Media.Imaging.BitmapImage ((New-Object Uri $script:PngPath)) } catch { }
}
if (-not $win.Icon -and (Test-Path $script:IcoPath)) {
    try { $win.Icon = [System.Windows.Media.Imaging.BitmapFrame]::Create((New-Object Uri $script:IcoPath)) } catch { }
}
if (Test-Path $script:PngPath) {
    try { $imgIcon.Source = New-Object System.Windows.Media.Imaging.BitmapImage ((New-Object Uri $script:PngPath)) } catch { }
}

# ---------------- Cores ----------------
$corNormal  = $barFill.Background
$corAlerta  = New-Object System.Windows.Media.SolidColorBrush ([System.Windows.Media.Color]::FromRgb(255, 92, 122))
$corBranco  = New-Object System.Windows.Media.SolidColorBrush ([System.Windows.Media.Color]::FromRgb(242, 243, 247))
$corAmarelo = New-Object System.Windows.Media.SolidColorBrush ([System.Windows.Media.Color]::FromRgb(240, 190, 90))
$corVerde   = New-Object System.Windows.Media.SolidColorBrush ([System.Windows.Media.Color]::FromRgb(95, 208, 138))
$corCinza   = New-Object System.Windows.Media.SolidColorBrush ([System.Windows.Media.Color]::FromRgb(92, 97, 117))

# ---------------- Estado da UI ----------------
$script:ValorLimite = [int]$script:Config.LimiteRAMPercent
$script:UltimaData = $null
$txtLimite.Text = "$($script:ValorLimite)%"
$chkAuto.IsChecked = [bool]$script:Config.OtimizarAutomatico
$chkCache.IsChecked = [bool]$script:Config.LimparCache
$chkStartup.IsChecked = Get-StartupAtivo

if ($script:Config.LimparCache -and -not $script:IsAdmin) {
    $txtStatus.Text = (L 'Cache ligado, mas sem admin. Clique no switch para reiniciar elevado.' 'Cache enabled but no admin rights. Click the switch to restart elevated.')
    $txtStatus.Foreground = $corAmarelo
    Write-Log 'Aviso: LimparCache ligado, mas sem privilegios de admin'
}

# ---------------- Atualizacao da tela ----------------
function AtualizarUI {
    $ram = Get-Ram
    if (-not $ram) { return }

    $txtPercent.Text = Num $ram.Percent '{0:0.0}'
    $txtRam.Text     = (Num $ram.UsadaGB '{0:0.00}') + ' / ' + (Num $ram.TotalGB '{0:0.00}') + ' GB'

    $largura = $barTrack.ActualWidth
    if ($largura -gt 0) {
        $barFill.Width = [math]::Max(0, ($largura * $ram.Percent / 100))
    }

    if ($ram.Percent -ge 85) {
        $barFill.Background = $corAlerta
        $txtPercent.Foreground = $corAlerta
    } elseif ($ram.Percent -ge $script:ValorLimite) {
        $barFill.Background = $corNormal
        $txtPercent.Foreground = $corAmarelo
    } else {
        $barFill.Background = $corNormal
        $txtPercent.Foreground = $corBranco
    }

    $script:Tick++
    if ($script:Tick % 3 -eq 0) {
        $cpu = Get-CpuPercent
        $txtCpu.Text  = if ($cpu -ge 0) { "$cpu%" } else { '--' }
        $txtProc.Text = "$((Get-Process).Count)"
    }

    # Verificacao automatica
    if (((Get-Date) - $script:UltimaVerificacao).TotalSeconds -ge [int]$script:Config.IntervaloSegundos) {
        $script:UltimaVerificacao = Get-Date

        if ($script:Config.OtimizarAutomatico -and
            $ram.Percent -ge $script:ValorLimite -and
            (Get-Date) -ge $script:ProximaAuto) {

            $txtStatus.Text = (L 'Limite atingido. Limpando...' 'Limit reached. Cleaning up...')
            $txtStatus.Foreground = $corAmarelo

            $r = Invoke-Limpeza
            if ($r) {
                $txtStatus.Text = $r.Mensagem
                $txtStatus.Foreground = $corVerde
                $script:UltimaData = Get-Date
                $txtUltima.Text = (L 'Ultima limpeza: ' 'Last cleanup: ') + $script:UltimaData.ToString('dd/MM/yyyy HH:mm:ss')
                $corpo = (("{0}`n" + (L 'RAM agora: {1}%' 'RAM now: {1}%')) -f $r.Mensagem, (Num $r.Ram.Percent '{0:0.0}'))
                Notificar (L 'Limite de RAM atingido' 'RAM limit reached') $corpo 'aviso'
            }
            $script:ProximaAuto = (Get-Date).AddSeconds([int]$script:Config.CooldownSegundos)
        }
    }
}

# ---------------- Eventos ----------------
$header.Add_MouseLeftButtonDown({
    try { $win.DragMove() } catch { }
})

$btnMin.Add_Click({ $win.WindowState = 'Minimized' })
$btnClose.Add_Click({ Esconder-Janela })

$btnOtimizar.Add_Click({
    $btnOtimizar.IsEnabled = $false
    $btnOtimizar.Content = (L 'Limpando...' 'Cleaning up...')
    $r = Invoke-Limpeza
    if ($r) {
        $txtStatus.Text = $r.Mensagem
        $txtStatus.Foreground = $corVerde
        $script:UltimaData = Get-Date
        $txtUltima.Text = (L 'Ultima limpeza: ' 'Last cleanup: ') + $script:UltimaData.ToString('dd/MM/yyyy HH:mm:ss')
        Notificar (L 'Otimizacao concluida' 'Optimization complete') $r.Mensagem 'info'
    } else {
        $txtStatus.Text = (L 'Nao foi possivel ler a memoria.' 'Could not read memory usage.')
        $txtStatus.Foreground = $corAlerta
    }
    $btnOtimizar.Content = (L 'Otimizar agora' 'Optimize now')
    $btnOtimizar.IsEnabled = $true
})

$btnMenos.Add_Click({
    if ($script:ValorLimite -gt 50) { $script:ValorLimite -= 5 }
    $txtLimite.Text = "$($script:ValorLimite)%"
    $script:Config.LimiteRAMPercent = $script:ValorLimite
    Save-Config
})

$btnMais.Add_Click({
    if ($script:ValorLimite -lt 95) { $script:ValorLimite += 5 }
    $txtLimite.Text = "$($script:ValorLimite)%"
    $script:Config.LimiteRAMPercent = $script:ValorLimite
    Save-Config
})

$chkAuto.Add_Click({
    $script:Config.OtimizarAutomatico = [bool]$chkAuto.IsChecked
    Save-Config
    Write-Log "Automatico: $($script:Config.OtimizarAutomatico)"
})

$chkCache.Add_Click({
    if ($chkCache.IsChecked -and -not $script:IsAdmin) {
        $res = [System.Windows.Forms.MessageBox]::Show(
            (L "Limpar o cache do sistema exige privilegios de administrador.`n`nReiniciar o app como administrador agora?" "Cleaning the system cache requires administrator rights.`n`nRestart the app as administrator now?"),
            'Auto Otimizador', 'YesNo', 'Question')
        if ($res -eq 'Yes') {
            # ja deixa ligado no config: ao reiniciar elevado o switch volta marcado
            $script:Config.LimparCache = $true
            Save-Config
            $chkCache.IsChecked = $false
            try {
                Start-Process -FilePath 'wscript.exe' `
                    -ArgumentList ('"' + (Join-Path $script:BaseDir 'Iniciar.vbs') + '"') `
                    -Verb RunAs
                Sair-App
            } catch {
                $script:Saindo = $false
                $tray.Visible = $true
                $script:Config.LimparCache = $false
                Save-Config
                [System.Windows.Forms.MessageBox]::Show((L 'Nao foi possivel reiniciar como administrador.' 'Could not restart as administrator.'), 'Auto Otimizador')
            }
        } else {
            $chkCache.IsChecked = $false
        }
        return
    }

    $script:Config.LimparCache = [bool]$chkCache.IsChecked
    Save-Config
    Write-Log "Limpar cache: $($script:Config.LimparCache)"
})

$chkStartup.Add_Click({
    Set-Startup ([bool]$chkStartup.IsChecked)
})

# ---------------- Botoes de idioma ----------------
$btnPt.Add_Click({
    if ($script:Idioma -ne 'pt') { Mudar-Idioma 'pt' }
})
$btnEn.Add_Click({
    if ($script:Idioma -ne 'en') { Mudar-Idioma 'en' }
})

$win.Add_Closing({
    param($s, $e)
    if (-not $script:Saindo) {
        $e.Cancel = $true
        Esconder-Janela
    }
})

$win.Add_StateChanged({
    if ($win.WindowState -eq 'Minimized') { Esconder-Janela }
})

# ---------------- Bandeja ----------------
$tray = New-Object System.Windows.Forms.NotifyIcon
try { $tray.Icon = New-Object System.Drawing.Icon($script:IcoPath) }
catch { $tray.Icon = [System.Drawing.SystemIcons]::Shield }
$tray.Text = 'Auto Otimizador - Elliot'
$tray.Visible = $true

# ---------------- Notificacoes ----------------
function Notificar([string]$titulo, [string]$texto, [string]$tipo) {
    try {
        $icone = [System.Windows.Forms.ToolTipIcon]::Info
        switch ($tipo) {
            'aviso' { $icone = [System.Windows.Forms.ToolTipIcon]::Warning }
            'erro'  { $icone = [System.Windows.Forms.ToolTipIcon]::Error }
        }
        $tray.BalloonTipTitle = $titulo
        $tray.BalloonTipText  = $texto
        $tray.BalloonTipIcon  = $icone
        $tray.ShowBalloonTip(6000)
        Write-Log "Notificacao: $titulo"
    } catch { Write-Log "Notificacao falhou: $($_.Exception.Message)" }
}

$menu = New-Object System.Windows.Forms.ContextMenuStrip
$miAbrir = $menu.Items.Add((L 'Abrir' 'Open'))
$miOtim  = $menu.Items.Add((L 'Otimizar agora' 'Optimize now'))
$miSair  = $menu.Items.Add((L 'Sair' 'Exit'))
$tray.ContextMenuStrip = $menu

function Mostrar-Janela {
    $win.Show()
    $win.WindowState = 'Normal'
    $win.Activate()
    try { $win.Topmost = $true; $win.Topmost = $false } catch { }
}

$tray.Add_DoubleClick({ Mostrar-Janela })
$tray.Add_MouseClick({
    param($s, $e)
    if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) { Mostrar-Janela }
})
$miAbrir.Add_Click({ Mostrar-Janela })
$miOtim.Add_Click({
    $r = Invoke-Limpeza
    if ($r) {
        $txtStatus.Text = $r.Mensagem
        $txtStatus.Foreground = $corVerde
        $script:UltimaData = Get-Date
        $txtUltima.Text = (L 'Ultima limpeza: ' 'Last cleanup: ') + $script:UltimaData.ToString('dd/MM/yyyy HH:mm:ss')
    }
})
$miSair.Add_Click({
    Sair-App
})

# ---------------- Timer ----------------
$timer = New-Object System.Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromSeconds(1)
$timer.Add_Tick({ AtualizarUI })
$timer.Start()

# Segunda instancia pediu para mostrar a janela?
$timerShow = New-Object System.Windows.Threading.DispatcherTimer
$timerShow.Interval = [TimeSpan]::FromMilliseconds(600)
$timerShow.Add_Tick({
    try { if ($script:ShowEvt.WaitOne(0)) { Mostrar-Janela } } catch { }
})
$timerShow.Start()

# ---------------- Inicia ----------------
# Application com OnExplicitShutdown: fechar/esconder a janela NAO encerra o app
$script:App = New-Object System.Windows.Application
$script:App.ShutdownMode = [System.Windows.ShutdownMode]::OnExplicitShutdown
Aplicar-Idioma
AtualizarUI
[void]$script:App.Run($win)

$timer.Stop()
$timerShow.Stop()
$tray.Visible = $false
$tray.Dispose()
try { $script:ShowEvt.Dispose() } catch { }
try { $script:Mutex.ReleaseMutex(); $script:Mutex.Dispose() } catch { }
Write-Log 'Encerrado.'
