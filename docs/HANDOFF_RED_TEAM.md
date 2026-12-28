# Red Team e Blue Team: o que existe, onde fica e o que falta

> Mapa da área `arsenal`. O Red Team foi criado em 2026-12-28 pelo Opus 4.8;
> no mesmo dia o Opus 5.6 organizou, corrigiu e acrescentou o Blue Team.
> Para **usar**: guias do [Red Team](guias/19-red-team.md) e do
> [Blue Team](guias/20-blue-team.md).

## 1. Onde fica cada coisa

Tudo mora em `lua/custom/arsenal/`. O resto da config só tem a porta de entrada
(seção 3).

| Arquivo | Responsabilidade | Mexa aqui para… |
|---|---|---|
| `red_team.lua` | 60 ferramentas de ataque em 10 categorias. Só dados | acrescentar, tirar ou mudar de categoria |
| `blue_team.lua` | 43 ferramentas de defesa em 8 categorias. Só dados | idem |
| `catalogo.lua` | Lista de times, significado dos campos, percorrer e conferir | criar um time ou um campo novo |
| `instalacao.lua` | O que já está no PC e o comando oficial, por sistema | mudar a preferência entre apt, go, pipx… |
| `relatorio.lua` | Contagem e relatório em markdown | mudar o `:RedTeam report` |
| `init.lua` | O painel: tela e teclas | mudar aparência ou atalhos do painel |

## 2. Funções

| Função | O que faz |
|---|---|
| `catalogo.get(id)` | catálogo de um time: `id, title, key, accent, notice, sections, tools` |
| `catalogo.each(time, fn)` | percorre na ordem da tela: `fn(categoria, ferramenta, id)` |
| `catalogo.lint(time)` | problemas do catálogo (lista vazia = tudo certo) |
| `instalacao.find(t)` | caminho do executável (considera `alt` e `native`) |
| `instalacao.status(t)` | `installed`, `missing` ou `unsupported` |
| `instalacao.options(t)` | todos os jeitos de instalar aqui, do preferido ao último |
| `instalacao.install_cmd(t)` | o comando escolhido e o programa de que depende |
| `instalacao.run_cmd(t)` / `only_help(t)` | linha que abre / se só mostra a ajuda |
| `instalacao.repo_url(t)` | endereço do repositório no GitHub |
| `relatorio.counts(time)` | prontas, total e o mesmo por categoria |
| `relatorio.report(time)` / `show(time)` | linhas do relatório / numa janela |
| `init.open(id)` / `command(id, arg)` | abre o painel / comandos `:RedTeam` e `:BlueTeam` |

Em `base/sistema_operacional.lua` entraram `apt_has(pacote)`,
`apt_preload(cb)`/`apt_wait()` (a lista do apt é lida em segundo plano) e
`shell_and_stay(cmd)` (roda e deixa o shell aberto).

## 3. O que toca o resto da config

| Arquivo | O que tem |
|---|---|
| `lua/plugins/arsenal.lua` | atalhos `<leader>H` e `<leader>A` |
| `lua/custom/base/inicializacao.lua` | comandos `:RedTeam` e `:BlueTeam [report]` |
| `lua/custom/interface/atalhos/grupos.lua` | seção "Segurança" do menu de atalhos |
| `tests/arsenal.lua` | testes (área `arsenal` do `tests/run.lua`) |
| `docs/guias/19-*`, `docs/guias/20-*`, `README.md`, `docs/ARQUITETURA.md` | guias, cola de atalhos e resumo técnico |

## 4. Regras que não mudam

- **Só projetos conhecidos, de fonte oficial.** Nada de pacote de terceiro nem de
  `curl | sh`.
- **A pessoa confere antes**: `g` abre o repositório e `i` mostra o comando
  editável. Isso não é auditoria do código, e o usuário sabe disso.
- **Linux, macOS e Windows**: o que não tem instalação aparece com `◌`.
- Toda ferramenta fica em exatamente uma categoria (o teste cobra).

## 5. Erros corrigidos em 2026-12-28

- **SecLists sempre "instalado"**, com o nome `false` (o executável dele era o
  `false` do Linux).
- **Pacotes que o Debian 13 não tem**: Amass, ZAP, WPScan, Responder, SecLists,
  Impacket, mitmproxy e Evil-WinRM falhavam. Agora vale o primeiro caminho que
  funciona neste PC.
- **`httpx` do Python** contava como o da ProjectDiscovery.
- **Endereços quebrados**: Sliver (404), TruffleHog (`go install` recusa),
  enum4linux-ng e Wifite2 (não estão no PyPI), WhatWeb, WPScan e hcxdumptool no
  brew. O pacote npm do CyberChef não traz executável: agora ele abre no navegador.
- **Instalação no Windows**: a prévia inteira ia para o `cmd`, que não entende as
  linhas de comentário. Agora vai pelo PowerShell; o choco, como administrador.
- **`sudo` não achava** o que o `pipx`/`go` instala na pasta do usuário: agora vai
  o caminho completo.
- O instalador do Metasploit usava um nome fixo em `/tmp`: agora é `mktemp`.

## 6. Conferência de segurança dos pacotes (2026-12-28)

Foi feita só lendo, sem instalar nada. Vale para as versões daquele dia.

- **Banco de pacotes maliciosos (OSV)**: 65 entradas de `pipx`, `go`, `cargo` e
  `gem`, nenhuma marcada como maliciosa.
- **Dono do pacote**: confere com o repositório do catálogo.
- **Código Python publicado**: busca por código embaralhado, envio de dados a
  webhooks e arquivos `.pth`. Só apareceu o esperado: o NetExec embute programas
  de extração de senha (nanodump, handlekatz), que rodam no alvo e que o
  antivírus pode acusar.
- **Instaladores**: o do TruffleHog confere o checksum. O do Metasploit usa a chave
  da Rapid7, pede `sudo` e deixa o repositório apt deles no sistema.
- **Corrigido**: o Bettercap apontava para um módulo Go antigo, com falha conhecida
  (GO-2026-5003); agora é o `/v2`.
- **Sem conferência de assinatura**: Sliver e Chainsaw baixam o binário direto das
  releases do GitHub.
- **Limites**: não é leitura linha a linha, não cobre os binários e o código de Go,
  Rust e Ruby não foi varrido. Hydra está arquivado; hashID, termshark e
  waybackurls estão parados.

## 7. Em aberto

- **Nenhuma instalação foi rodada de verdade.** Foi conferido na internet que os
  pacotes e arquivos existem. Os que mais valem um teste, por serem caminhos
  novos: Amass, TruffleHog, Chainsaw, Sliver, Responder, enum4linux-ng, Wifite2,
  dnsrecon, WPScan e Evil-WinRM.
- **Windows e macOS** só foram testados com sistema simulado.
- **Fedora/Arch**: não há `dnf`/`pacman` no catálogo; valem `go`, `pipx`, `cargo`,
  `gem` e brew.
- **Ideias:** `tags` (`root`, `gpu`…) e instalar uma categoria inteira.

## 8. Ao mexer

```bash
nvim --headless -u NONE -l scripts/mapa.lua
nvim --headless -u NONE -l tests/run.lua arsenal
~/.local/share/nvim/mason/bin/stylua --check lua/custom/arsenal tests/arsenal.lua
```

O `plugin/tunel.lua` não é desta área e fica fora do git.
