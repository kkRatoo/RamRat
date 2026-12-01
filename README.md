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

Tem **um único arquivo pra abrir: `RamRat.cmd`**.

1. Baixe o ZIP e extraia a pasta em qualquer lugar
2. Duplo clique em **`RamRat.cmd`** e aceite o UAC (só na primeira vez)
3. Pronto: ele cria a tarefa agendada (início elevado sem UAC), os atalhos
   (Área de Trabalho, Menu Iniciar e pasta) e já abre o app

Depois disso, abrir de novo é só clicar em `RamRat.cmd` (ou no atalho
**Auto Otimizador** da Área de Trabalho). Nessa hora **não pede UAC**: ele só
verifica que está instalado e abre.

### Opções (linha de comando)

| Comando | O que faz |
|---|---|
| `RamRat.cmd` | instala se precisar e abre o app |
| `RamRat.cmd -Instalar` | reinstala a tarefa e os atalhos (ex.: se o otimizador de sistema apagou) |
| `RamRat.cmd -Remover` | fecha o app e remove tarefa e atalhos (a pasta pode ser apagada depois) |

> Não quer tarefa agendada? Use `app\Iniciar.vbs`: abre sem janela preta e sem
> admin. Só que aí a limpeza de cache fica indisponível.

### Atalhos

| Ação | Como |
|---|---|
| Abrir a janela | clique no ratinho da bandeja |
| Esconder | **X** na janela (continua rodando) |
| Encerrar | botão direito no ratinho -> **Sair** |

## Configuração

O app lê `app\config.json` (criado sozinho na primeira execução). Modelo pronto em
[`app/config.example.json`](app/config.example.json).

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

Só um arquivo é pra você usar. O resto fica dentro de `app\`:

```
RamRat.cmd                   <- o unico que voce abre (instala/abre/remove)
app\
  RamRat.ps1                 logica do executor (decide instalar, abrir ou remover)
  AutoOtimizador.ps1         app principal (WPF)
  config.example.json        modelo de configuracao
  Iniciar.vbs                abre o app sem janela preta
  Abrir.vbs                  abre pela tarefa agendada (elevado)
  registrar-tarefa-admin.ps1 cria a tarefa agendada elevada
  registrar-identidade.ps1   grava AppUserModelID nos atalhos (nome/icone nas notificacoes)
  make-icon.ps1              gera icon.ico / icon.png a partir de uma imagem
  icon.ico / icon.png        icone do app
```

## O que ele NÃO faz

| Não faz | Por quê |
|---|---|
| Não mata processos | perderia dados e poderia quebrar programas |
| Não toca em jogos, bancos, navegador | lista de proteção + lista fixa de processos do sistema |
| Não limpa cache sem permissão | só com o switch ligado e com admin |
| Não reduz CPU | CPU alta é processo trabalhando; o app só exibe |

## Problemas comuns

**A janela preta pisca e não abre nada**
O `RamRat.cmd` grava tudo o que tentou em `app\launcher.log`. Se algo falhar, ele
mostra uma caixa de aviso em vez de fechar calado. Rode `RamRat.cmd -Instalar`
para recriar a tarefa e os atalhos.

**A janela não abre ao clicar no atalho**
A tarefa agendada pode ter sido removida (ou aponta para uma pasta que você moveu
ou apagou). Rode `RamRat.cmd -Instalar`.

**O app abre pedindo UAC toda vez**
A tarefa agendada sumiu. Rode `RamRat.cmd -Instalar` uma vez (aceite o UAC).

**O switch de cache não fica ligado**
Ele precisa de administrador. Ao ligar, o app oferece reiniciar elevado.

**A notificação aparece como "Windows PowerShell"**
Rode `RamRat.cmd -Instalar` para regravar os atalhos e a identidade do app.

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

There is **one file to open: `RamRat.cmd`**.

1. Download the ZIP and extract it anywhere
2. **Double-click `RamRat.cmd`** and accept the UAC prompt (first time only)
3. Done: it creates the scheduled task (elevated start without UAC), the shortcuts
   (Desktop, Start Menu, app folder) and opens the app

After that, `RamRat.cmd` (or the **Auto Otimizador** Desktop shortcut) just opens the
app — **no UAC prompt**, because it checks the install and starts the existing task.

### Command-line options

| Command | What it does |
|---|---|
| `RamRat.cmd` | installs if needed, then opens the app |
| `RamRat.cmd -Instalar` | reinstalls the task and shortcuts |
| `RamRat.cmd -Remover` | closes the app and removes the task and shortcuts |

Don't want the scheduled task? Run `app\Iniciar.vbs`: no console window, no admin
(but cache cleanup stays unavailable).

### Configuration

The app reads `app\config.json` (created on first run). A ready template is in
[`app/config.example.json`](app/config.example.json).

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
