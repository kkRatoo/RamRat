# RamRat

Otimizador de RAM para Windows em um app de bandeja: libera memória automaticamente quando o uso passa de um limite definido — sem matar processos e sem tocar nos programas que você escolher proteger.

O executável e a janela se chamam **Auto Otimizador**.

Interface escura em **WPF**, ícone na bandeja, limpeza de cache opcional e notificações do Windows.

![Interface do RamRat](docs/screenshot.png)

## Recursos

- **Libera RAM** usando `EmptyWorkingSet` nos processos que estouraram o working set
- **Limite configurável** (padrão 75%) com cooldown entre limpezas
- **Limpeza de cache opcional** (cache de arquivos + lista standby + lista modificada), no estilo do Mem Reduct
- **Notificação** no Windows toda vez que o limite é atingido
- **Lista de proteção**: nunca mexe em jogos, bancos, navegador ou processos do sistema
- **Inicia com o Windows** como administrador, sem pedir UAC (tarefa agendada)
- **Instância única**: abrir de novo só traz a janela de volta
- Fechar a janela **não encerra** o app — ele continua na bandeja

## Requisitos

- Windows 10 ou 11
- Windows PowerShell 5.1 (já vem no Windows)
- Administrador **apenas** para a limpeza de cache

## Como usar

1. Baixe ou clone o projeto e coloque a pasta em qualquer lugar
2. Instale a inicialização elevada (cria a tarefa agendada **e** o atalho `Auto Otimizador.lnk`):

   ```powershell
   # botão direito no arquivo -> Executar com PowerShell (aceite o UAC)
   .\registrar-tarefa-admin.ps1
   ```

3. Duplo clique em **`Auto Otimizador.lnk`** — o ratinho aparece na bandeja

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
| `LimiteRAMPercent` | `75` | Limpa quando a RAM passar disso (%) |
| `IntervaloSegundos` | `30` | De quanto em quanto tempo verifica |
| `CooldownSegundos` | `120` | Espera mínima entre limpezas automáticas |
| `OtimizarAutomatico` | `true` | Liga/desliga a limpeza automática |
| `LimparCache` | `false` | Também limpa o cache do sistema (precisa de admin) |
| `TamanhoMinimoMB` | `80` | Ignora processos menores que isso |
| `ProcessosProtegidos` | lista | Nomes de processos que nunca serão tocados |

Também dá para mudar limite, automático, cache e inicialização direto na janela.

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

## Licença

[MIT](LICENSE)
