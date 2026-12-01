# RamRat

Otimizador de RAM para Windows em um app de bandeja: libera memória automaticamente quando o uso passa de um limite definido — sem matar processos e sem tocar nos programas que você escolher proteger.

O executável e a janela se chamam **Auto Otimizador**.

Interface escura em **WPF**, ícone na bandeja, limpeza de cache opcional e notificações do Windows.

![Interface do RamRat](docs/screenshot.png)

**Idioma:** Português (abaixo) · [English](#english)

## Recursos

- **Libera RAM** usando `EmptyWorkingSet` nos processos que estouraram o working set
- **Limite configurável** (padrão 75%) com cooldown entre limpezas
- **Limpeza de cache opcional** (cache de arquivos + lista standby + lista modificada), no estilo do Mem Reduct
- **Notificação** no Windows toda vez que o limite é atingido
- **Lista de proteção**: nunca mexe em jogos, bancos, navegador ou processos do sistema
- **Interface em português ou inglês**: botões **PT / EN** na janela, troca na hora
- **Inicia com o Windows** como administrador, sem pedir UAC (tarefa agendada)
- **Instância única**: abrir de novo só traz a janela de volta
- Fechar a janela **não encerra** o app — ele continua na bandeja

## Requisitos

- Windows 10 ou 11
- Windows PowerShell 5.1 (já vem no Windows)
- Administrador **apenas** para a limpeza de cache

## Como usar

1. Baixe ou clone o projeto e coloque a pasta em qualquer lugar
2. **Duplo clique em `Instalar.cmd`** e aceite o UAC — ele cria a tarefa agendada
   (início elevado sem UAC) e os atalhos: Área de Trabalho, Menu Iniciar e pasta do app
3. Duplo clique em **`Auto Otimizador.lnk`** — o ratinho aparece na bandeja

Se preferir fazer na mão, o `Instalar.cmd` só roda isto:

```powershell
# botão direito no arquivo -> Executar com PowerShell (aceite o UAC)
.\registrar-tarefa-admin.ps1
```

> Não quer tarefa agendada? Rode `Iniciar.vbs` (abre sem janela preta, sem admin).
> Sem admin, a limpeza de cache fica indisponível.

### Atalhos

| Ação | Como |
|---|---|
| Abrir a janela | clique no ratinho da bandeja |
| Esconder | **X** na janela (continua rodando) |
| Encerrar | botão direito no ratinho -> **Sair** |

## Configuração

O app lê `config.json` (criado sozinho na primeira execução). Modelo pronto em
[`config.example.json`](config.example.json).

| Campo | Padrão | O que faz |
|---|---|---|
| `Idioma` | `pt` | Idioma da interface: `pt` ou `en` (também muda números, ex.: `61,9` vs `62.2`) |
| `LimiteRAMPercent` | `75` | Limpa quando a RAM passar disso (%) |
| `IntervaloSegundos` | `30` | De quanto em quanto tempo verifica |
| `CooldownSegundos` | `120` | Espera mínima entre limpezas automáticas |
| `OtimizarAutomatico` | `true` | Liga/desliga a limpeza automática |
| `LimparCache` | `false` | Também limpa o cache do sistema (precisa de admin) |
| `TamanhoMinimoMB` | `80` | Ignora processos menores que isso |
| `ProcessosProtegidos` | lista | Nomes de processos que nunca serão tocados |

Também dá para mudar limite, automático, cache e inicialização direto na janela.

### Idioma

A interface sai em **português** por padrão. No canto inferior direito da janela
tem dois botões — **PT** e **EN** — e a troca é na hora, sem reiniciar: muda a janela,
o menu do ratinho, as notificações, o formato dos números (`63,0` ↔ `63.0`) e fica
salvo para a próxima vez.

Também dá para fixar direto no `config.json`:

```json
"Idioma": "en"
```

## Como funciona

**RAM (working set)**
Para cada processo acima do tamanho mínimo e fora da lista de proteção, o app abre
um handle com `OpenProcess(PROCESS_QUERY_INFORMATION | PROCESS_SET_QUOTA)` e chama
`EmptyWorkingSet`. Isso devolve para o sistema as páginas que o processo reservou
mas não está usando. **Nenhum processo é encerrado.**

**Cache do sistema (opcional)**
Mesmas chamadas usadas pelo Mem Reduct:

| Chamada | Efeito |
|---|---|
| `SetSystemFileCacheSize(-1, -1, 0)` | esvazia o cache de arquivos |
| `NtSetSystemInformation(80, 4)` | libera a lista standby |
| `NtSetSystemInformation(80, 3)` | libera a lista modificada |

Exige privilégios `SeIncreaseQuotaPrivilege` e `SeProfileSingleProcessPrivilege`.

**Administrador sem UAC**
Uma tarefa agendada (`Auto Otimizador - Elliot`) com `RunLevel = Highest` e gatilho
de logon inicia o app já elevado. Os atalhos chamam `Abrir.vbs`, que dispara a
tarefa via `schtasks /Run`.

## Estrutura

```
AutoOtimizador.ps1           app principal (WPF)
config.example.json          modelo de configuracao
Instalar.cmd                 instalacao em um clique (tarefa agendada + atalhos)
Instalar.ps1                 parte elevada do instalador
Iniciar.vbs                  abre o app sem janela preta
Abrir.vbs                    abre pela tarefa agendada (elevado)
registrar-tarefa-admin.ps1   cria a tarefa agendada elevada
registrar-identidade.ps1     grava AppUserModelID nos atalhos (nome/icone nas notificacoes)
make-icon.ps1                gera icon.ico / icon.png a partir de uma imagem
icon.ico / icon.png          icone do app
```

## O que ele NÃO faz

| Não faz | Por quê |
|---|---|
| Não mata processos | perderia dados e poderia quebrar programas |
| Não toca em jogos, bancos, navegador | lista de proteção + lista fixa de processos do sistema |
| Não limpa cache sem permissão | só com o switch ligado e com admin |
| Não reduz CPU | CPU alta é processo trabalhando; o app só exibe |

## Problemas comuns

**A janela não abre ao clicar no atalho**
A tarefa agendada pode ter sido removida. Rode `registrar-tarefa-admin.ps1` de novo.

**O switch de cache não fica ligado**
Ele precisa de administrador. Ao ligar, o app oferece reiniciar elevado.

**A notificação aparece como "Windows PowerShell"**
Rode `registrar-identidade.ps1` para regravar a identidade do app nos atalhos.

## English

Windows tray app that frees RAM automatically when memory usage crosses a configurable
threshold — without killing processes and without touching the programs you protect.
Written in **WPF** (Windows PowerShell 5.1 + .NET), with a tray icon, optional system
cache cleanup and Windows notifications.

The executable and window are named **Auto Otimizador**.

![RamRat UI](docs/screenshot-en.png)

### Features

- **Frees RAM** with `EmptyWorkingSet` on processes above a minimum working set
- **Configurable threshold** (default 75%) with a cooldown between cleanups
- **Optional system cache cleanup** (file cache + standby list + modified list), in the style of Mem Reduct
- **Windows notification** every time the threshold is hit
- **Protection list**: never touches games, banking software, browsers or system processes
- **Portuguese or English interface**: **PT / EN** buttons in the window, switched live
- **Starts with Windows as administrator** without a UAC prompt (scheduled task)
- **Single instance**: opening it again just brings the window back
- Closing the window **does not quit** — the app keeps running in the tray

### Requirements

- Windows 10 or 11
- Windows PowerShell 5.1 (ships with Windows)
- Administrator **only** for the cache cleanup

### Quick start

1. Clone or download the project anywhere
2. **Double-click `Instalar.cmd`** and accept the UAC prompt — it creates the scheduled
   task (elevated start without UAC) and the shortcuts: Desktop, Start Menu and app folder
3. Double-click **`Auto Otimizador.lnk`** — the rat icon shows up in the tray

Doing it by hand is the same thing:

```powershell
# right-click the file -> Run with PowerShell (accept the UAC once)
.\registrar-tarefa-admin.ps1
```

Don't want the scheduled task? Run `Iniciar.vbs` instead: no console window, no admin
(but cache cleanup stays unavailable).

### Configuration

The app reads `config.json` (created on first run). A ready template is in
[`config.example.json`](config.example.json).

| Field | Default | Meaning |
|---|---|---|
| `Idioma` | `pt` | Interface language: `pt` or `en` (also switches number format) |
| `LimiteRAMPercent` | `75` | Clean up when RAM usage goes above this (%) |
| `IntervaloSegundos` | `30` | How often it checks |
| `CooldownSegundos` | `120` | Minimum wait between automatic cleanups |
| `OtimizarAutomatico` | `true` | Enables/disables automatic cleanup |
| `LimparCache` | `false` | Also cleans the system cache (requires admin) |
| `TamanhoMinimoMB` | `80` | Skips processes smaller than this |
| `ProcessosProtegidos` | list | Process names that are never touched |

Threshold, automatic mode, cache and autostart can also be changed from the window.

**Language:** the interface is **Portuguese by default**. The **PT** and **EN** buttons
in the bottom-right corner switch it instantly — window, tray menu, notifications,
number format (`63,0` ↔ `63.0`) — and the choice is saved for the next run.

To pin it in advance, edit `config.json`: `"Idioma": "en"`.

### How it works

**RAM (working set)** — for every process above the minimum size and outside the
protection list, the app opens a handle with
`OpenProcess(PROCESS_QUERY_INFORMATION | PROCESS_SET_QUOTA)` and calls
`EmptyWorkingSet`. The system gets back the pages the process reserved but is not
using. **No process is ever terminated.**

**System cache (optional)** — the same calls Mem Reduct uses:

| Call | Effect |
|---|---|
| `SetSystemFileCacheSize(-1, -1, 0)` | empties the file cache |
| `NtSetSystemInformation(80, 4)` | releases the standby list |
| `NtSetSystemInformation(80, 3)` | releases the modified list |

Needs the `SeIncreaseQuotaPrivilege` and `SeProfileSingleProcessPrivilege` privileges.

**Administrator without UAC** — a scheduled task (`Auto Otimizador - Elliot`) with
`RunLevel = Highest` and a logon trigger starts the app already elevated. The
shortcuts call `Abrir.vbs`, which fires the task through `schtasks /Run`.

### Not on the roadmap

| It does not | Why |
|---|---|
| Kill processes | would lose data and could break programs |
| Touch games, banking or browsers | protection list + fixed system process list |
| Clean the cache without permission | only with the switch on and admin rights |
| Lower CPU usage | high CPU means a process is working; the app only reports it |

## Licença

[MIT](LICENSE)
