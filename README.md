# Configuração do Neovim (LazyVim) — Draedon

Configuração pessoal do Neovim em cima do [LazyVim](https://www.lazyvim.org/). Ela reúne:

- **Linguagens:** C/C++, Java/Spring, Go, web (React, Angular, Vue, Svelte, Node, PHP/Laravel) e cloud (Docker, Kubernetes, Terraform).
- **Fluxo de trabalho:** executar, compilar e testar com um atalho, CMake sem plugin, templates de projeto, snippets, live server, requisições HTTP, refatoração e Claude Code.
- **Servidores:** portas, rede, SSH, monitor, túneis, preparação de VPS, containers, deploy e publicação na internet.

Tudo foi escrito para ser **descoberto pela tela de atalhos**: aperte `Espaço` e espere, e o painel do which-key mostra o que existe. Este README explica cada parte em detalhe.

> **Tecla líder (`<leader>`) = Espaço.** Em todo lugar deste documento, `<leader>rr` significa: aperte `Espaço`, depois `r`, depois `r`.

> **Guias por objetivo** (pasta [`guias/`](guias/00-indice.md)): "quero publicar um site", "quero entender um binário", do zero ao resultado e com ideias de como mostrar o que foi feito. Abra com `:Guias`, `<leader>Ug` ou `h` na tela inicial. Este README é o manual de referência; os guias são o caminho.

---

## Índice

1. [Instalação (Linux, macOS, Windows)](#1-instalação-numa-máquina-nova) · [portabilidade](#16-portabilidade-levar-para-outra-máquina-ou-compartilhar) · [o que funciona em cada sistema](#17-o-que-funciona-em-cada-sistema)
2. [Primeiros passos e onde fica cada coisa](#2-primeiros-passos-e-onde-fica-cada-coisa)
3. [Interface: which-key, dashboard, tema, barra de status](#3-interface)
4. [Plugins desligados e seus substitutos](#4-plugins-desligados-e-seus-substitutos)
5. [Linguagens: o que liga sozinho](#5-linguagens-o-que-liga-sozinho)
6. [Executar, compilar e testar: painel do projeto — `<leader>r`](#6-executar-compilar-e-testar--leaderr)
7. [C e C++](#7-c-e-c) · [Placas: ESP32, Arduino… (PlatformIO) — `<leader>E`](#71-placas-esp32-arduino-platformio--leadere)
8. [CMake sem plugin — `<leader>m`](#8-cmake-sem-plugin--leaderm)
9. [Java e Spring — `<leader>j`](#9-java-e-spring--leaderj)
10. [Web: live server, debug no navegador, Tailwind — `<leader>W`](#10-web--leaderw)
11. [Requisições HTTP — `<leader>R`](#11-requisições-http--leaderr)
12. [Refatoração — `<leader>cx`](#12-refatoração--leadercx)
13. [IA: Claude Code — `<leader>a`](#13-ia-claude-code--leadera) · [aprender um assunto do zero](#131-aprender-um-assunto-do-zero--leaderal--aprender)
14. [Templates de arquivo e de projeto — `<leader>T`](#14-templates--leadert)
15. [Snippets](#15-snippets)
16. [Úteis — `<leader>U`](#16-úteis--leaderu)
17. [Kubernetes e Docker — `<leader>k`](#17-kubernetes-e-docker)
18. [Servidores e rede — `<leader>k`](#18-servidores-e-rede)
19. [Preparar servidor, containers, deploy e publicação](#19-preparar-servidor-containers-deploy-e-publicação)
20. [Oracle Cloud (Free Tier)](#20-oracle-cloud-free-tier)
21. [DevCheck: dependências fora do Neovim](#21-devcheck-dependências-fora-do-neovim)
22. [Desempenho: o que foi otimizado e como medir](#22-desempenho)
23. [Arquivos de dados (fora do git)](#23-arquivos-de-dados-fora-do-git)
24. [Como desfazer ou mudar cada personalização](#24-como-desfazer-ou-mudar-cada-personalização)
25. [Solução de problemas](#25-solução-de-problemas)
26. [Mapa de pastas do repositório](#26-mapa-de-pastas-do-repositório)
27. [Cola de atalhos](#27-cola-de-atalhos)
28. [Testes e CI (Linux, macOS e Windows)](#28-testes-e-ci)

---

## 1. Instalação numa máquina nova
Funciona em **Linux, macOS e Windows**. As diferenças entre os sistemas ficam num único arquivo, `lua/custom/base/os.lua`, e o que muda para você está na [tabela de suporte](#17-o-que-funciona-em-cada-sistema).

### 1.1 Neovim
É preciso o **Neovim 0.11 ou mais novo**; a config foi feita no 0.12.

| Sistema | Como instalar |
|---|---|
| **Linux** | pelo gerenciador (`sudo apt install neovim` pode ser antigo), pelo tarball oficial ou pelo AppImage (veja abaixo) |
| **macOS** | `brew install neovim git` ([Homebrew](https://brew.sh)) |
| **Windows** | `winget install Neovim.Neovim Git.Git` (PowerShell) |

**Linux com AppImage:** extraia-o. Rodar o AppImage direto monta um sistema de arquivos a cada abertura e deixa o início ~100ms mais lento:

```bash
cd /tmp && ./nvim.appimage --appimage-extract          # ou: nvim --appimage-extract
sudo mv /tmp/squashfs-root /opt/nvim-0.12.5
sudo ln -sf /opt/nvim-0.12.5/usr/bin/nvim /usr/local/bin/nvim
nvim --version
```

### 1.2 Baixar a configuração
A pasta da configuração muda por sistema:

**Linux / macOS** (`~/.config/nvim`):
```bash
mv ~/.config/nvim ~/.config/nvim.bak 2>/dev/null        # guarda a antiga, se existir
git clone git@github.com:josemariano12/neovim_save.git ~/.config/nvim
```

**Windows** (`%LOCALAPPDATA%\nvim`, no PowerShell):
```powershell
if (Test-Path $env:LOCALAPPDATA\nvim) { Rename-Item $env:LOCALAPPDATA\nvim nvim.bak }
git clone git@github.com:josemariano12/neovim_save.git $env:LOCALAPPDATA\nvim
```

Sem chave SSH no GitHub, troque o endereço por `https://github.com/josemariano12/neovim_save.git`.

### 1.3 Instalar as dependências do sistema (DevCheck)
Antes de abrir o Neovim pela primeira vez, rode o verificador. Ele funciona sem nenhum plugin instalado:

```bash
# Linux / macOS
nvim -l ~/.config/nvim/lua/custom/devcheck.lua          # interativo: mostra o que falta e pergunta
nvim -l ~/.config/nvim/lua/custom/devcheck.lua --list   # só lista
nvim -l ~/.config/nvim/lua/custom/devcheck.lua --yes    # instala tudo sem perguntar
```
```powershell
# Windows
nvim -l $env:LOCALAPPDATA\nvim\lua\custom\devcheck.lua
```

Ele usa o gerenciador de pacotes do sistema e instala o que falta (compiladores, ripgrep, fd, lazygit, Nerd Font, JDK, Go, Node, kubectl, oci, cloudflared…):

| Sistema | Gerenciador | Observação |
|---|---|---|
| Linux | apt, dnf, pacman ou zypper | o que não tem pacote vai para `~/.local/bin`, sem sudo |
| macOS | **Homebrew** | instale antes: https://brew.sh. Compiladores: `xcode-select --install` |
| Windows | **winget** (já vem no Windows 10/11) | depois de instalar, **abra um terminal novo** (o PATH atualiza) |

O que não tiver pacote aparece com a instrução manual. Exemplo: no Windows, Maven e Gradle usam o `mvnw.cmd`/`gradlew.bat` do próprio projeto.

No fim, ele oferece restaurar os plugins nas versões exatas do `lazy-lock.json`. Detalhes na [seção 21](#21-devcheck-dependências-fora-do-neovim).

### 1.4 Primeira abertura
```bash
nvim
```
Na primeira vez, o lazy.nvim baixa os plugins. O Mason instala LSPs e formatadores, e o tree-sitter compila os parsers. **Espere terminar e reabra.**

Depois, `:checkhealth` mostra se algo ficou faltando.

**No Windows**, o tree-sitter precisa de um compilador C: o DevCheck instala o **WinLibs** (gcc/make/gdb).

### 1.5 Terminal e fonte
- **Fonte:** use uma **Nerd Font** (o DevCheck instala a *JetBrainsMono Nerd Font*) e escolha-a nas preferências do terminal. Sem ela, os ícones viram quadrados.
- **Terminais indicados:**
  - Windows: **Windows Terminal**;
  - macOS: **iTerm2**, **WezTerm** ou **Ghostty**;
  - Linux: qualquer um moderno.
- **Tema:** é transparente e usa o fundo do terminal. Um terminal com fundo escuro, ou com imagem/blur, fica melhor.
- **Clipboard:** no Linux usa xclip/wl-clipboard; no macOS, o `pbcopy` nativo; no Windows, o `win32yank`. O DevCheck instala o que faltar.

### 1.6 Portabilidade: levar para outra máquina ou compartilhar
**Tudo o que a configuração precisa para funcionar está no repositório ou é instalado sozinho.** Nada precisa ser copiado à mão de fora da pasta da config.

| Parte | Onde fica | Como chega numa máquina nova |
|---|---|---|
| Configuração (Lua, templates, snippets, consultas) | este repositório | `git clone` |
| Plugins (versões exatas) | `lazy-lock.json` (no repositório) | baixados na 1ª abertura (`:Lazy restore` volta às versões do lock) |
| LSPs, formatadores, parsers | Mason / tree-sitter | instalados na 1ª abertura |
| Programas do sistema (compiladores, rg, lazygit, Nerd Font, oci…) | fora do repositório | **DevCheck** instala (apt/dnf/pacman/zypper · Homebrew · winget) |
| Neovim extraído em `/opt` (Linux) | fora do repositório | **opcional** (só acelera a abertura): seção 1.1 |

**Dados pessoais** ficam fora do repositório **de propósito** e não são necessários para a config funcionar:

| Dado | Onde | Para levar |
|---|---|---|
| Servidores, checagens, túneis, deploys | `servers.json` na pasta de dados do Neovim¹ | `:Servers exportar` → `:Servers importar` (abaixo) |
| Alvo/tipo de build por projeto CMake | `cmake.json` na pasta de estado do Neovim¹ | não precisa (é refeito ao usar `<leader>m`) |
| Senhas dos servidores | `~/stack/.env` e `~/apps/*/.env` **no servidor** | ficam lá; nada a levar |

¹ Pastas de dados/estado:
- **Linux:** `~/.local/share/nvim` e `~/.local/state/nvim`;
- **macOS:** as mesmas;
- **Windows:** `%LOCALAPPDATA%\nvim-data`.

`:echo stdpath("data")` mostra a pasta exata.

**Exportar / importar servidores:**
- `:Servers exportar` (ou `m` no Painel → Exportar) oferece duas opções:
  - **Sem IPs:** modelo para compartilhar. Mantém nomes, usuários, deploys e checagens; troca os IPs por `IP`.
  - **Completo:** com IPs, para levar para **outra máquina sua**. Não publique esse arquivo.
- `:Servers importar` soma o arquivo ao que já existe. **Nunca sobrescreve**: itens com o mesmo nome são mantidos como estão. No fim, avisa quais servidores estão sem IP (`:Servers editar` para preencher).

**GitHub bloqueando a porta 22 (git push/pull por SSH):** algumas redes (empresa, faculdade, Wi-Fi público) bloqueiam o SSH na porta 22. O `:DevCheck` mostra **"✗ GitHub SSH"** quando isso acontece. Isso não afeta o Neovim, só o `git push`. O GitHub aceita o mesmo SSH, com a mesma chave, na porta 443. Adicione ao **`~/.ssh/config`** da máquina (fora do repositório, porque depende da rede e não da config):

```text
Host github.com
  Hostname ssh.github.com
  Port 443
```

Teste com `ssh -T git@github.com` ("Hi <usuário>! You've successfully authenticated"). Para um push avulso, sem mexer em nada:
`git push ssh://git@ssh.github.com:443/josemariano12/neovim_save.git main`.

### 1.7 O que funciona em cada sistema
✔ = funciona igual · ◐ = funciona com diferença (explicada) · — = não se aplica.

| Funcionalidade | Linux | macOS | Windows |
|---|---|---|---|
| Editor, LSPs, which-key, dashboard, templates, snippets, refatoração, Claude, HTTP | ✔ | ✔ | ✔ |
| Painel do projeto: executar/compilar/testar (`<leader>r`) | ✔ | ✔ | ✔ `.exe`, `python`/`py`; `mvn.cmd`/`gradle.bat`/`mvnw.cmd` rodam via `cmd.exe` |
| Maven e Gradle (erros na quickfix, argumentos, entrada) | ✔ | ✔ | ✔ |
| Sanitizers C/C++ (`<leader>rx`/`rX`) | ✔ gcc/clang | ✔ clang (libc++) | ◐ MinGW não tem ASan/TSan: roda com as checagens da STL e avisa; ASan com clang/MSVC |
| CMake (`<leader>m`), kits e presets | ✔ | ✔ | ✔ o alvo roda como `build\app.exe`; o `compile_commands.json` da raiz é **cópia** (link simbólico exige admin) |
| Placas: ESP32, Arduino… / PlatformIO (`<leader>E`) | ✔ | ✔ bash 3.2 e `sed` do sistema | ◐ o script `esp` é bash: roda pelo bash do **Git para Windows**, que o Neovim acha sozinho (o `bash.exe` do WSL não serve); portas `COM` pelo `pio` |
| Live Server, debug no navegador | ✔ | ✔ acha o Chrome/Firefox em /Applications | ✔ acha em Arquivos de Programas |
| Úteis: zip/unzip | ✔ zip/unzip | ✔ | ✔ pelo `tar` do Windows |
| Portas abertas, rede, Painel, Segurança | ✔ `ss` | ✔ `lsof` | ✔ `netstat`/`tasklist` |
| Serviços deste PC | ✔ systemd | ✔ launchd | ✔ serviços do Windows |
| Firewall deste PC | ✔ ufw | ◐ firewall por app: explica/permite programas | ✔ Firewall do Windows (janela de administrador) |
| SSH deste PC (`<leader>kh`) | ✔ | ✔ Login Remoto | ✔ OpenSSH Server (janela de administrador) |
| Compartilhar pasta/app (`<leader>ke`) | ✔ | ✔ | ✔ |
| Servidores remotos, túneis, executar comando | ✔ | ✔ | ✔ (OpenSSH do Windows) |
| Deploy (`<leader>kw`) | ✔ rsync | ✔ rsync | ✔ `tar` + `ssh` (sem rsync) |
| Preparar servidor, stack, VPS Oracle | ✔ | ✔ | ✔ |
| DevCheck | ✔ apt/dnf/pacman/zypper/apk/xbps | ✔ Homebrew + instaladores | ✔ winget + instaladores (`nvim-tools`) |

**O servidor** (VPS) que recebe o deploy precisa ser **Linux**, qualquer que seja o sistema do seu PC.

**Como isso é garantido:** os testes automáticos rodam no Linux, macOS e Windows a cada mudança ([seção 28](#28-testes-e-ci)). **Situação atual: os três sistemas passam** no CI do GitHub.

---

## 2. Primeiros passos e onde fica cada coisa

| O que | Como |
|---|---|
| Ver todos os atalhos | `Espaço` e espere ~150ms (which-key) |
| Atalhos só do arquivo atual | `<leader>?` |
| Procurar um atalho pelo nome | `<leader>sk` |
| Tela inicial | abrir `nvim` sem arquivo |
| Plugins | `:Lazy` (ou `<leader>l`) |
| LSPs/formatadores | `:Mason` (ou `<leader>cm`) |
| Extras do LazyVim | `:LazyExtras` (ou `x` na tela inicial) |
| Dependências do sistema | `:DevCheck` |
| Espaço em disco (remover ferramentas, caches, imagens) | `:Espaco` |
| Arquivos desta config | `c` na tela inicial, ou `<leader>fc` |

**Como a config é organizada:**
- `lua/config/`: arquivos padrão do LazyVim (opções, atalhos, autocmds, bootstrap do lazy).
- `lua/plugins/`: specs de plugins, ou seja, **quais** plugins e **quais atalhos**. Só descrevem; a lógica fica em `lua/custom/`.
- `lua/custom/`: módulos próprios. Cada um só é carregado (`require`) quando você usa um atalho ou comando dele, por isso não pesam no início.
- `templates/`, `snippets/`: conteúdo seu, editável à mão.
- `ts/`, `queries/`: consultas do tree-sitter (desempenho e refatoração em Go).

---

## 3. Interface

### 3.1 which-key (painel de atalhos)
Arquivos: `lua/plugins/ui.lua` e `lua/custom/interface/wk_labels.lua`.

- **Layout "modern":** painel largo embaixo, várias colunas de largura fixa. Nada vaza da caixa, e os rótulos longos são encurtados.
- **Ordem e aparência:** os **grupos aparecem primeiro** (com `+` e ícone colorido), depois os atalhos soltos.
- **Título:** mostra o caminho já digitado, por exemplo `󱁐 » +Código`.
- **Rótulos em português:** vêm de `wk_labels.lua`. Ele só troca o **texto exibido**; a descrição original continua valendo no picker de atalhos (`<leader>sk`).
- **Toggles:** aparecem como "Ligar …" / "Desligar …" (ex: `<leader>uw` = Ligar Quebra de Linha).

**Grupos:**

| Tecla | Grupo | Tecla | Grupo |
|---|---|---|---|
| `<leader>a` | IA/Claude | `<leader>m` | CMake |
| `<leader>b` | Buffers | `<leader>q` | Sair/Sessão |
| `<leader>c` | Código | `<leader>r` | Painel do projeto (executar/compilar) |
| `<leader>cx` | Refatorar | `<leader>R` | HTTP (Rest) |
| `<leader>d` | Depurar | `<leader>s` | Pesquisar |
| `<leader>E` | Placas: ESP32, Arduino… (PlatformIO) | | |
| `<leader>f` | Arquivos | `<leader>t` | Testes |
| `<leader>g` | Git | `<leader>T` | Templates/Snippets |
| `<leader>j` | Java (só em .java) | `<leader>u` | Interface (toggles) |
| `<leader>k` | Cloud/Servidores | `<leader>U` | Úteis |
| `<leader><tab>` | Abas | `<leader>w` | Janelas |
| `<leader>x` | Diagnósticos | `<leader>W` | Web |

**Para mudar:**
- nome, ícone ou cor de um grupo: tabela `groups` em `lua/plugins/ui.lua` (cores: azure, blue, cyan, green, grey, orange, purple, red, yellow);
- texto de um atalho: `lua/custom/interface/wk_labels.lua`, mantendo **até ~29 colunas** para caber sem cortar.

### 3.2 Tela inicial (dashboard)
Arquivo: `lua/custom/interface/dashboard.lua`.

A tela é dividida em **seções sem moldura** (título + régua fina) em dois painéis lado a lado. Em janela com menos de 116 colunas, o painel da direita vai para baixo do da esquerda.

| Seção | Painel | Mostra |
|---|---|---|
| Projeto | esquerda | **Pasta** e tipo de projeto (CMake, Node, Python, Rust, Docker…; até dois, ou "pasta comum"); **Ramo** com arquivos modificados, novos e preparados; **Commit**: hash, idade e mensagem do último; **Remoto**: "em dia" e o endereço (sem usuário nem senha), ou quantos commits há a receber/enviar e em que commit o remoto está. A data de hoje fica na régua |
| Menu | esquerda | os atalhos da tabela abaixo |
| Recentes | direita | últimos 5 arquivos, teclas `1`–`5` |
| Projetos | direita | últimos 4 projetos, teclas seguintes (`6`–`9`) |
| Máquina | direita | **Memória** e **Disco** com barra, % usado e livre/total; **Rede**: IP local e interface; **Portas**: só as que outros aparelhos alcançam, com o programa quando é seu (lista completa em `:Servers`); **Docker**: contêineres rodando com as portas publicadas (some se o Docker não está instalado) |

Regras do desenho:
- o que serve para agir (menu, recentes, projetos) tem ícone e tecla; o que é só leitura é "rótulo valor" alinhado, com o rótulo apagado;
- amarelo só para o que pede atenção: memória abaixo de 15% livre, disco abaixo de 10%, commits a receber;
- **Bateria** só aparece fora da tomada e **Carga** só quando passa do número de CPUs;
- o remoto vale o que o último `fetch`/`pull` trouxe (a tela não acessa a rede); caminho longo é cortado pelo começo e texto longo pelo fim, com `…`; o que não cabe numa lista vira `+N`.

| Tecla | Ação | Tecla | Ação |
|---|---|---|---|
| `f` | Buscar arquivo | `s` | Servidores e rede |
| `n` | Novo arquivo | `d` | DevCheck |
| `t` | Novo de template | `c` | Arquivos da configuração |
| `g` | Buscar texto (grep) | `x` | Extras do LazyVim |
| `r` | Recentes | `l` | Lazy (plugins) |
| `p` | Projetos | `q` | Sair |

**Para mudar:** cada seção é uma função (`M.project`, `M.menu`, `M.recent`, `M.projects`, `M.machine`) montada com `card()`; os dados vêm de `collect()` e os atalhos de `M.keys()`. A ordem das seções é a lista `sections` em `lua/plugins/ui.lua`, e a largura de cada painel é `M.WIDTH`.

### 3.3 Tema
**tokyonight moon com fundo transparente** (`lua/plugins/ui.lua`).
- As janelas flutuantes (which-key, pickers) **continuam com fundo escuro**, para o texto não se misturar com o código atrás.
- **Fundo sólido:** `transparent = false`.
- **Trocar de tema na hora:** `<leader>uC`.

### 3.4 Barra de status (lualine)
Além do padrão do LazyVim (modo, branch, diagnósticos, caminho, git, posição, relógio), ela mostra:
- `󰒋 clangd, …`: LSPs ativos no buffer. Somem em janelas com menos de 100 colunas.
- `󱌢 alvo · Debug`: alvo e tipo de build do CMake, em arquivos C/C++/CMake dentro de um projeto CMake.
- `󰖟 5500`: porta do Live Server, quando ligado.
- `󰒍 N fora`: quantas checagens do monitor de servidores estão fora do ar.

### 3.5 Contador de busca flutuante
Ao buscar (`/`, `?`, `n`, `N`, `*`, `#`), aparece uma etiqueta `3/10` **em cima do resultado**, no lugar do canto da tela (`lua/custom/interface/searchcount.lua`).

**Tabelas markdown em comentários** de qualquer linguagem (`//`, `#`, `--`, ` * `, docstrings) aparecem desenhadas com bordas e colunas alinhadas (`lua/custom/interface/tabelas.lua`). Precisa da linha separadora (`|---|`; `---:` alinha à direita, `:---:` centraliza). Só a tela muda; com o cursor dentro, a tabela volta ao texto cru para editar.

**Links markdown** (`lua/custom/interface/links.lua`): com o cursor em cima, `<CR>` ou `gf` (nos `.md`) e `gx` (em qualquer arquivo, inclusive em comentários) seguem `[x](#secao)` (título do próprio arquivo, âncora no padrão do GitHub), `[x](outra.md#secao)`, `[x](main.cpp#L42)` ou `main.cpp:42`, pastas e URLs. `<C-o>` volta.
- Some ao mover o cursor, entrar no modo inserção ou limpar a busca (`<Esc>`).
- Tem limite de 100ms, para não travar em arquivos gigantes.

---

## 4. Plugins desligados e seus substitutos
Arquivo: `lua/plugins/disable.lua`. **Para reativar qualquer um, apague a linha dele.**

| Plugin desligado | Substituto |
|---|---|
| trouble.nvim | `<leader>xx` diagnósticos do buffer, `<leader>xX` do projeto (picker do snacks) |
| grug-far.nvim | `<leader>sr` buscar e substituir no projeto (rg → quickfix → `:cdo s///gc`, confirma cada troca) |
| flash.nvim | busca nativa `/` e `f`/`t` |
| cmake-tools.nvim | `<leader>m*` (CMake próprio, [seção 8](#8-cmake-sem-plugin--leaderm)) |
| mini.ai | text objects nativos + tree-sitter |
| todo-comments.nvim | — |
| persistence.nvim (sessões) | — (desligado a pedido) |
| catppuccin | o tema usado é o tokyonight |
| treesitter-context | breadcrumbs (navic) na barra |

`<leader>cs` abre os símbolos do LSP no picker.

---

## 5. Linguagens: o que liga sozinho

**Sempre ligados** (`lazyvim.json`, gerenciado por `:LazyExtras`):
- clangd (C/C++), CMake;
- TypeScript, Angular, Svelte, Tailwind;
- JSON, YAML, SQL;
- ESLint, Prettier;
- debug (dap), testes (neotest);
- navic, mini-hipatterns;
- REST (kulala), Claude Code.

**Condicionais** (`lua/config/lazy.lua`): só carregam, e o Mason só instala as ferramentas deles, **se o programa existir no PATH**.

| Stack | Liga quando existe |
|---|---|
| Java (jdtls, Spring Boot tools) | `java` |
| Go (gopls, delve) | `go` |
| PHP / Laravel (Blade) | `php` |
| Docker | `docker` ou `podman` |
| Helm | `helm` |
| Terraform / OpenTofu | `terraform` ou `tofu` |

Instalou o JDK? Na próxima abertura, o suporte a Java aparece sozinho.

---

**Formatação (`<leader>cf`, e ao salvar):** além do que o LazyVim já traz (stylua, shfmt, prettier, gofumpt, sqlfluff), `lua/plugins/formatacao.lua` liga o `ruff` (ou `black`) para Python, `rustfmt`, `zig fmt` e `gersemi`/`cmake-format`; o que não estiver instalado é ignorado. C e C++ são formatados pelo clangd, que segue o `.clang-format` da pasta do projeto (sem ele, estilo LLVM). Modelos prontos em `<leader>T`, categoria `formato/`: `.clang-format` (LLVM, Allman de 4 espaços ou Google), `.editorconfig`, `rustfmt.toml` e `ruff.toml`.

## 6. Executar, compilar e testar — `<leader>r`
Arquivos: `lua/custom/codigo/painel.lua` (a tela) e `lua/custom/codigo/runner.lua` (a lógica). Também: `:Projeto`.

**`<leader>r` abre o painel do projeto.** Ele mostra que projeto é, a pasta, a classe ou o alvo, os argumentos, o arquivo de entrada e o resultado da última compilação/execução. Cada ação é uma letra — as mesmas de antes, então `<leader>rr` continua sendo "executar":

| Letra (`<leader>r` + …) | O que faz |
|---|---|
| `r` | Executar (projeto ou arquivo) |
| `b` | Compilar (erros vão para a quickfix) |
| `t` / `T` | Testar o projeto / só o arquivo ou classe atual |
| `f` | Executar **só este arquivo** (mesmo dentro de um projeto) |
| `i` | Executar com arquivo de entrada (veja abaixo) |
| `x` / `X` | Executar com **sanitizers** (ASan + UBSan + STL) / **ThreadSanitizer** (C/C++) |
| `d` | Depurar este arquivo (C/C++, com codelldb) |
| `P` | **Perfil de compilação** do arquivo C/C++ avulso: Padrão (`-g`), Release (`-O2`), Pequeno (`-Os -s`) ou Análise (`-O0`, sem PIE nem canário, para estudar o binário no `<leader>B`). Fica salvo por arquivo e vale para `f`, `i` e `A` |
| `A` | **Ver o assembly** que o compilador gera para o arquivo (sintaxe Intel em x86), aberto ao lado |
| `s` | Tarefas do projeto (scripts npm, goals do Maven/Gradle, artisan, alvos do make, go…) |
| `c` | Digitar um comando personalizado (roda na raiz do projeto) |
| `l` | Repetir o último (C/C++, CMake, Maven, Gradle e Go recompilam antes) |
| `a` | **Argumentos** do programa (salvos por projeto) |
| `I` | **Arquivo de entrada** do programa (`< arquivo`, salvo por projeto) |
| `e` | Abrir os erros da última compilação (quickfix; `]q` vai para o próximo) |
| `m` | Maven: escolher a classe principal |
| `o` `B` `k` `p` `g` `D` | CMake: alvo, tipo de build, kit, preset, configurar, depurar alvo |

**Projetos reconhecidos:** CMake, Maven, Gradle, Laravel, Go, Rust (Cargo), Zig, Julia (`Project.toml`), Node (npm/pnpm/yarn), PlatformIO, Terraform, Docker Compose e Make. Os templates de Python (IA, dados, simulação) e de Assembly trazem um `Makefile`, então `<leader>rr` = `make run` e `<leader>rt` = `make test`.

**Maven e Gradle:** compilam primeiro fora do terminal (erros do `javac`/Kotlin na quickfix) e só depois rodam (`exec:java` / `run`, ou `spring-boot:run` / `bootRun` no Spring). Projeto Maven sem `exec.mainClass` no `pom.xml`: o painel acha a classe com `main()` sozinho (se houver várias, pergunta uma vez e salva; troque com a letra `m`). Argumentos viram `-Dexec.args` / `--args`. No Gradle, a entrada pelo teclado exige `standardInput = System.in` na tarefa `run` (o template já tem).

**Compilar e rodar são dois passos.** C/C++, CMake, Maven, Gradle e Go compilam **fora do terminal**; se der erro, a quickfix abre com arquivo e linha (`]q` / `[q` navegam) e nada roda. Se compilar, abre **um** terminal embaixo (o anterior é fechado) só com o programa:
- **Programa de console** (lê do teclado): o terminal fica com o teclado enquanto ele roda. Quando termina, o foco volta sozinho para o código, e os atalhos funcionam na hora. Para sair do terminal com o programa ainda rodando: `Esc` `Esc`.
- **Programa com janela** (liga glfw, OpenGL, SDL, raylib, SFML, Qt, Vulkan…): o teclado fica no código desde o início, então os atalhos funcionam com o jogo aberto.

**Arquivo sozinho:** C, C++ (g++ `-std=c++20`), Java (`java Arquivo.java`), Python, JavaScript, TypeScript, Go, PHP, Shell, Lua, Julia, R (`Rscript`), Rust (`rustc`), Zig (`zig run`) e Assembly (NASM, só Linux x86-64). Num `.cpp` que faz parte de um projeto CMake, a letra `f` pergunta se é para rodar o alvo do projeto ou compilar só o arquivo (sozinho, ele não tem as bibliotecas do projeto). Em `.c`/`.cpp` avulso, o clangd usa as mesmas flags do runner (C++20), sem criar arquivo nenhum na pasta.

**Entrada para programas:**
- **Letra `I` (qualquer projeto):** escolhe um arquivo (`*.in`, `*.txt`) que vira a entrada toda vez que rodar; fica salvo por projeto. "Nenhuma" volta para o teclado.
- **Letra `i` (arquivo C/C++ avulso):** procura, na pasta do arquivo, `<nome>.in`, `<nome>.txt`, `input.txt`, `in.txt` ou `entrada.txt`; se não achar, cria `input.txt` e abre ao lado. Ótimo para programação competitiva.

**Sanitizers (`<leader>rx`):** compilam com `-fsanitize=address,undefined -D_GLIBCXX_DEBUG`. Pegam acesso fora do vetor, vazamento de memória, overflow, uso após `free`, etc. O `<leader>rX` usa `-fsanitize=thread`; em kernels 6.x roda via `setarch -R`, que é necessário para o TSan funcionar.

**Por sistema:**
- **Linux:** gcc ou clang, como acima.
- **macOS:** clang; as checagens da STL usam o modo "hardening" da libc++.
- **Windows (MinGW):** não existe ASan/TSan. O `<leader>rx` roda com as checagens da STL (`_GLIBCXX_DEBUG`) e avisa; para ASan, use clang ou MSVC. Os executáveis ganham `.exe`, Python usa `python`/`py`, e Maven/Gradle usam `mvnw.cmd`/`gradlew.bat` (ou `mvn.cmd`/`gradle.bat`), chamados via `cmd.exe`.

---

## 7. C e C++

- **clangd:** usa `-j` = número de núcleos detectado. Com 1 ou 2 núcleos usa todos; com mais, deixa 1 livre para o editor. Na primeira vez que sobe, avisa: "clangd indexando com 2 de 2 núcleo(s)". Opções: clang-tidy, completar com placeholders, header-insertion=iwyu.
- **Cores:** as do tree-sitter foram enxutas para abrir `.cpp` ~300ms mais rápido. Nomes como `std::ranges::sort()` são coloridos pelo clangd (semantic tokens) meio segundo depois.

| Atalho (em .c/.cpp) | O que faz |
|---|---|
| `<leader>ci` | **Implementar no .cpp**: com o cursor numa declaração do header, cria a definição no `.cpp` (qualifica com `Classe::`, tira `virtual`/`override`/valores padrão; se já existe, pula até ela) |
| `<leader>ch` | Alternar `.h` ↔ `.cpp` |
| `<leader>cH` | Abrir o par `.h`/`.cpp` em split |
| `<leader>cT` | Hierarquia de tipos |
| `<leader>cI` | Info do símbolo |
| `<leader>cX` | Árvore sintática (AST) |
| `<leader>cM` | Uso de memória do clangd |

**Testes GoogleTest:** reconhecidos pelo neotest (`<leader>tt` arquivo, `<leader>tr` o mais próximo, `<leader>ts` resumo).

**Snippets de programação competitiva:** `cpmain`, `fastio`, `cpvec`, `cpbfs`, `cpdfs`, `cpgraph`, `forr` ([seção 15](#15-snippets)).

### 7.0 Engenharia reversa — `<leader>B` / `:Reverso [arquivo]`
Arquivos: `lua/custom/reverso/` (um por funcionalidade; o índice está no `init.lua`).

`<leader>B` abre um painel como o do `<leader>r`: mostra o arquivo em análise (tipo descoberto pelos primeiros bytes, tamanho, saída do `file` e as proteções) e uma letra para cada ação. O alvo é o arquivo aberto, se for um binário; com um `.c`/`.cpp` aberto, é o programa que o `<leader>r` compilou dele; senão o painel pergunta. `o` troca o arquivo.

| Letra | Programa **parado** (nada aqui executa o arquivo) |
|---|---|
| `i` | Resumo: tipo, sha256 e cada proteção explicada (PIE, NX, RELRO, canário, fortify, símbolos) |
| `d` / `D` | Desmontar uma função (escolhe na lista, `main` primeiro) / o programa inteiro (`objdump`, sintaxe Intel) |
| `c` | Descompilar (tabela abaixo) |
| `s` | Strings: textos dentro do arquivo, com o offset |
| `y` `S` `b` | Símbolos (`nm`) · seções (`readelf`) · bibliotecas pedidas (lidas do arquivo; o `ldd` não é usado porque executa o carregador) |
| `x` | Editor hexadecimal (`xxd`): edite os bytes e salve com `:w`. Pergunta antes e guarda o original em `<arquivo>.bak` (o `.bak` nunca é trocado depois). Arquivo grande: pede o trecho |
| `p` | `patchelf`: ver ou trocar o interpretador (`ld.so`) e o rpath de um ELF, também com `.bak` |

| Letra | Programa **rodando** (Linux) |
|---|---|
| `g` `t` `l` `v` | Iniciar o programa no `gdb` (sintaxe Intel; com o GEF, se instalado) · com `strace` · com `ltrace` · com `valgrind` (vazamentos). O registro abre ao lado quando o programa termina. **Sem a ferramenta neste sistema** (macOS/Windows, ou Linux sem ela), o rótulo ganha "(lab Linux)" e roda no laboratório, abaixo |
| `P` | Escolher um processo seu e: anexar o `gdb`, anexar o debugger do Neovim (breakpoints no fonte), `strace`, `ltrace`, ver memória/bibliotecas/arquivos abertos (`/proc`), copiar uma região da memória para o editor hex, core dump (`gcore`), variáveis de ambiente |

**Descompiladores** (o painel oferece os que servem para o tipo do arquivo e estão instalados):

| Tipo | Opções |
|---|---|
| Código de máquina (ELF, PE, Mach-O) | **radare2**: uma função por vez, na hora (usa o r2ghidra se você tiver). **Ghidra**: o programa inteiro em C, bem mais legível; leva de dezenas de segundos a minutos e o resultado fica guardado enquanto o arquivo não mudar |
| Java `.class` / `.jar` | **CFR** (fonte Java) · `javap` (bytecode, já vem com o JDK) |
| Python `.pyc` | `pycdc`, se estiver no PATH · `dis` (bytecode; só com a mesma versão do Python que gerou) |
| Android `.apk` / `.dex` | **jadx** |
| WebAssembly | `wasm-decompile` / `wasm2wat` (wabt) |

**Cuidados que o painel toma:**
- Iniciar um programa (`g`, `t`, `l`) **executa** o arquivo. Se ele não saiu do `<leader>r` desta config, o painel pergunta antes, com "Não" na frente: binário de origem duvidosa se roda num container.
- Anexar a um processo que o Neovim não iniciou é barrado pelo kernel no Ubuntu/Mint (`ptrace_scope=1`). O painel explica e deixa escolher: `sudo` só naquele comando, ou liberar até reiniciar (o comando aparece numa prévia antes de rodar). Nada no sistema muda sozinho.
- O `ltrace` só enxerga programa com ligação tardia: compile com `-no-pie -Wl,-z,lazy`.

**Laboratório Linux** (`lua/custom/reverso/lab.lua`): valgrind, strace, ltrace e gdb+GEF leem o kernel e o formato do Linux e não existem no macOS nem no Windows. Lá, `g`/`t`/`l`/`v` rodam o programa num container Debian que já traz essas ferramentas:
- **fonte `.c`/`.cpp`:** compilado dentro do container, no perfil Análise (`-O0`, sem PIE nem canário, `-z lazy`);
- **ELF:** roda direto;
- **Mach-O/PE** (o binário do próprio sistema): o laboratório procura o fonte com o mesmo nome (o que o runner compilou) nos buffers abertos e na pasta atual. Se não achar, pergunta.

A pasta do arquivo é montada no container, e o registro volta para o mesmo lugar do Linux. Precisa do Docker ou do Podman (o `:DevCheck` instala). A imagem é construída na primeira vez (alguns minutos, num terminal); a etiqueta acompanha a receita, então mudar o Dockerfile reconstrói. Anexar a um processo que já está rodando (`P`) continua só no Linux: o processo está fora do container.

**Dependências:** grupo "Engenharia reversa" do `:DevCheck`. Ghidra (~1 GB, precisa do JDK 21), jadx, wabt e Frida são **opcionais** (○): não entram no "instalar o que falta"; veja a [seção 21](#21-devcheck-dependências-fora-do-neovim).

### 7.1 Placas: ESP32, Arduino… (PlatformIO) — `<leader>E`
Arquivos: `lua/custom/codigo/esp.lua` (só pergunta e abre o terminal) e o script `bin/esp` desta config (a lógica; `~/.local/bin/esp` é um link para ele, então também funciona direto no terminal: `esp ajuda`). Também: `:Esp <subcomando>`.

**Dependências** (o `:DevCheck` confere e instala, grupo "Placas"): PlatformIO CLI (Linux: ambiente próprio em `~/.local/platformio`, sem sudo; macOS: `brew install platformio`; Windows: ambiente próprio em `%LOCALAPPDATA%\nvim-tools\platformio`, com atalhos `pio`/`platformio`), Python, e por sistema: no Linux o grupo `dialout` (`uucp` no Arch) para abrir a porta serial; no Windows o Git (traz o bash).

**Placas:** ao criar o projeto a placa é escolhida numa lista — ESP32 (DevKit, S3, C3, CAM), ESP8266 (NodeMCU, D1 mini, ESP-01), Arduino (Uno, Nano, Mega, Leonardo, Micro, Pro Mini, Due), Raspberry Pi Pico / Pico W, STM32 (Blue Pill, Nucleo) e Teensy 4.x. "Outra…" aceita qualquer placa do PlatformIO que tenha o framework Arduino (`:Esp placas stm32` procura o nome). O `platformio.ini`, o `main.cpp` e o `.clangd` saem certos para cada família; na primeira vez o PlatformIO baixa o compilador da placa.

| Atalho | `:Esp` | O que faz |
|---|---|---|
| `<leader>En` | `novo [nome] [placa]` | Novo projeto na pasta atual (placa escolhida na lista; padrão `esp32dev`) |
| `<leader>Ei` | `importar [sketch.ino] [placa]` | Sketch da Arduino IDE vira projeto: põe o `#include <Arduino.h>`, leva os outros arquivos do sketch e a pasta `data/` |
| `<leader>EN` | `renomear` | Renomear o projeto: leva junto os buffers abertos e o `:cd` |
| `<leader>Eb` | `build` | Compilar |
| `<leader>Eu` | `upload` | Gravar na placa |
| `<leader>Em` | `monitor` | Monitor serial |
| `<leader>Eg` | `up` | Gravar e abrir o monitor |
| `<leader>Eq` | `parar` | Fechar o monitor serial (do `Em`/`Eg`) e liberar a porta para outro programa |
| `<leader>Ee` | `ambiente [nome]` | Projeto com várias placas (`[env:...]`): qual compilar e gravar |
| `<leader>Ea` | `placa [id]` | Acrescentar outra placa ao projeto (o mesmo código em duas placas) |
| `<leader>Eo` | `porta [porta\|auto]` | Fixar a porta serial do projeto (duas placas ligadas ao mesmo tempo) |
| `<leader>El` | `lib [buscar\|instalar\|remover\|listar]` | Bibliotecas: busca no registro, instala (grava no `lib_deps`) e remove |
| `<leader>Ef` | `fs` | Gravar a pasta `data/` na placa (LittleFS/SPIFFS) |
| `<leader>Es` | `tamanho` | Quanto de flash e RAM o programa ocupa |
| `<leader>Et` | `teste` | Testes da pasta `test/` |
| `<leader>Ex` | `limpar` | Apagar o que foi compilado |
| `<leader>EX` | `apagar` | Apagar **toda** a flash da placa (pergunta antes; "Não" vem primeiro) |
| `<leader>EU` | `atualizar` | Atualizar plataforma e bibliotecas do projeto |
| `<leader>Ep` | `portas` | Portas seriais e qual placa está em cada uma (a placa não aparece? começa por aqui) |
| `<leader>EP` | `placas [filtro]` | Placas mais usadas; com filtro, todas as do PlatformIO |
| `<leader>Ec` | `clangd` | Gerar o `compile_commands.json` para o clangd |

A placa (`<leader>Ee`) e a porta (`<leader>Eo`) escolhidas ficam guardadas por projeto e valem para compilar, gravar, monitor, arquivos, tamanho e testes. No terminal: `esp up -e uno --porta /dev/ttyUSB0`.

O painel do projeto (`<leader>r`) também reconhece o `platformio.ini`: `r` grava e abre o monitor, `b` compila, `t` testa, `s` lista as tarefas do `pio`. O clangd acha os headers do compilador de cada placa (xtensa, riscv, avr, arm) pelo `--query-driver`.

---

## 8. CMake sem plugin — `<leader>m`
Arquivo: `lua/custom/codigo/cmake.lua`. Só aparece se `cmake` estiver instalado.

- **Raiz do projeto:** o `CMakeLists.txt` **mais externo** acima do arquivo atual.
- **Pasta de build:** `<raiz>/build`, ou a do preset escolhido.
- **Compilar:** fora do terminal, com os erros do compilador (e do `CMakeLists.txt`) na quickfix. O `<leader>mr` só abre o terminal para rodar o programa, com os argumentos (`<leader>ma`) e o arquivo de entrada do painel (`<leader>r` → `I`).
- **clangd:** o `compile_commands.json` é gerado a cada configuração. Se a raiz tem um link **velho** para outra pasta (ex.: `out/Debug` do cmake-tools), ele é trocado; um arquivo comum na raiz nunca é apagado (só avisa). O clangd reinicia sempre que a pasta de build muda.
- **Projeto copiado ou movido:** o `CMakeCache.txt` guarda a pasta antiga e o CMake não compila mais. Ao notar isso, pergunta se pode apagar a pasta de build e configurar de novo.

| Atalho | O que faz |
|---|---|
| `<leader>mg` | Configurar (gera o build) |
| `<leader>mG` | Apagar `build/` e configurar do zero |
| `<leader>mb` | Compilar tudo (usa os núcleos detectados) |
| `<leader>mr` | Compilar (erros na quickfix) e executar o **alvo** escolhido |
| `<leader>md` | Depurar o alvo (codelldb, com os argumentos) |
| `<leader>mt` | Testes (CTest) |
| `<leader>ms` | **Escolher o alvo** (lista os `add_executable` de verdade, via CMake File API) |
| `<leader>mB` | Tipo de build (Debug / Release / RelWithDebInfo / MinSizeRel) |
| `<leader>mk` | **Kit** = compilador (g++, g++-13, clang++, cross…). Trocar apaga `build/` (pede confirmação) |
| `<leader>mp` | **Preset** do `CMakePresets.json` |
| `<leader>ma` | Argumentos do programa |
| `<leader>mC` | Limpar (clean) |
| `<leader>mi` | Info: raiz, pasta, preset, gerador, kit, compilador, tipo, alvo, argumentos, núcleos |
| `<leader>mR` / `<leader>mD` | Executar / depurar **só o arquivo atual** (fora do CMake) |

**Kit ou preset?**
- **Kit:** escolhe o compilador para projetos **sem** presets.
- **Preset:** usa configurações prontas do `CMakePresets.json`, como `debug`, `release` e `asan`. O template "C++ biblioteca" já traz presets. Com um preset ativo, tipo de build e kit vêm dele (os atalhos avisam).

O tipo, o kit, o preset, o alvo e os argumentos ficam salvos **por projeto** em `~/.local/state/nvim/cmake.json`.

---

## 9. Java e Spring — `<leader>j`
Só com `java` instalado. Os atalhos existem em arquivos `.java`.

| Atalho | O que faz |
|---|---|
| `<leader>jo` | Organizar imports |
| `<leader>jv` | Extrair variável (normal ou seleção) |
| `<leader>jc` | Extrair constante |
| `<leader>jm` | Extrair método (seleção) |
| `<leader>jg` | Gerar código (getters/setters, construtor, toString…) |
| `<leader>jt` / `<leader>jn` | Testar a classe / o método atual |
| `<leader>jp` | Alternar classe ↔ teste |
| `<leader>jb` | Compilar o workspace |
| `<leader>ju` | Atualizar projeto (depois de mudar pom.xml/build.gradle) |
| `<leader>jr` / `<leader>jW` | Reiniciar o jdtls / limpar o cache do jdtls |
| `<leader>jB` / `<leader>je` | Spring: listar **Beans** / **Endpoints** (rotas) |

O **Spring Boot tools** completa e valida o `application.yml`/`.properties`. Rodar: `<leader>rr` (`spring-boot:run`); testes: `<leader>rt`.

**Rodar projetos Maven e Gradle:** pelo painel do projeto (`<leader>r`, [seção 6](#6-executar-compilar-e-testar--leaderr)). Os erros do `javac` vão para a quickfix antes de rodar; a classe principal, os argumentos e o arquivo de entrada ficam salvos por projeto. O jdtls grava `.class` "com erro dentro" em `target/classes`; antes de compilar, o painel apaga esses arquivos para o Maven não achar que está tudo em dia.

---

## 10. Web — `<leader>W`

| Atalho | O que faz |
|---|---|
| `<leader>Ws` | **Live Server** liga/desliga (`:LiveServer`) |
| `<leader>Wo` | Abrir no navegador (`:LiveServerOpen`) |
| `<leader>Wl` | Live Server **na rede local**, para abrir no celular/notebook do mesmo Wi-Fi (`:LiveServerRede`; de novo tira da rede) |
| `<leader>Wn` | Scripts npm / tarefas |
| `<leader>Wi` | `npm install` na raiz do projeto |

**Live Server** (`lua/custom/web/liveserver.lua`): um clone do Live Server do VS Code, escrito em Lua, **sem npm**.
- Serve a pasta do projeto em `http://localhost:5500` (ou a próxima porta livre até 5520).
- Ao **salvar**: arquivos `.css` trocam só o estilo, sem recarregar; qualquer outro arquivo recarrega a página.
- **Rede local (`<leader>Wl`):** por padrão só este PC abre o site. Com `<leader>Wl`, o site também abre em `http://<IP do Wi-Fi>:5500`:
  - fica aberto pelo prazo que você escolher e aparece em `<leader>kz`;
  - os outros aparelhos **não veem arquivos ocultos** (`.env`, `.git`) nem saem da pasta, nem por link simbólico;
  - com o ufw ligado, a porta é liberada só para a rede local, depois de pedir o sudo, e fechada ao terminar.

**Debug no navegador:** num arquivo JS/TS/HTML/Svelte/Vue, `F5` ou `<leader>dc` oferece:
- **Chrome/Chromium**, com o site aberto e parando nos breakpoints;
- **anexar** a um Chrome já aberto na porta 9222;
- **Firefox**.

Em HTML puro, sobe o Live Server sozinho.

**Também disponível:**
- **Emmet:** `div.card>ul>li*3` + completar, em HTML, CSS, JSX/TSX, Svelte, Vue, Angular, Blade e PHP.
- **Fechar/renomear tags:** automático (autotag), só nesses tipos de arquivo.
- **Cores:** `#hex`, `rgb()`, `hsl()` e classes do Tailwind (`bg-red-500`) aparecem coloridas; o Tailwind também vale em Angular, Blade/PHP e markdown.
- **Angular:** o LSP só sobe dentro de projetos Angular (com `angular.json`).

---

## 11. Requisições HTTP — `<leader>R`
Arquivo: `lua/custom/web/requests.lua`, sobre o plugin kulala. As coleções ficam em `<projeto>/http/*.http`.

| Atalho | O que faz |
|---|---|
| `<leader>Ro` | Abrir/criar um arquivo da coleção |
| `<leader>Ra` | **Gerar requisições a partir das rotas do código** (acrescenta só as novas em `http/api.http`; o que você editou fica) |
| `<CR>` ou `<leader>Rs` (no .http) | Enviar a requisição sob o cursor |

**Rotas reconhecidas:**
- Spring: `@GetMapping`… + `@RequestMapping` da classe.
- NestJS: `@Get`… + `@Controller`.
- Express/Fastify/Hono: `app.get('/x')`.
- Laravel: `Route::get`, `apiResource`.
- Go: `HandleFunc("GET /x")`, gin/echo/chi.

Exemplo de `.http`:
```http
@baseUrl = http://localhost:8080

### Criar
POST {{baseUrl}}/api/tarefas
Content-Type: application/json

{ "titulo": "Estudar" }
```

---

## 12. Refatoração — `<leader>cx`
Plugin refactoring.nvim. Funciona em C/C++, Go, JS/TS, Java, PHP, Lua, Python…

**Os atalhos são operadores:**
- no modo **visual**, agem sobre a seleção;
- no **normal**, esperam um movimento (ex: `<leader>cxf` + `ip` = extrair o parágrafo numa função).

| Atalho | O que faz |
|---|---|
| `<leader>cxf` / `<leader>cxF` | Extrair função / extrair para outro arquivo |
| `<leader>cxv` | Extrair variável |
| `<leader>cxi` / `<leader>cxI` | Inline variável / inline função |
| `<leader>cxs` | Escolher a refatoração numa lista |
| `<leader>cxp` | **Print debug** da variável sob o cursor (ou das selecionadas) |
| `<leader>cxe` | Print da expressão (linha ou seleção) |
| `<leader>cxl` | Print da localização ("passou aqui") |
| `<leader>cxc` | **Remover todos os prints de debug** do arquivo |

Em Java, prefira os do jdtls (`<leader>jv/jc/jm`). O print-debug não existe para Java no plugin.

---

## 13. IA: Claude Code — `<leader>a`
Integra o Claude Code (terminal) ao Neovim: o Claude vê o arquivo, a seleção e os diagnósticos, e propõe mudanças como diff. Os atalhos do extra do LazyVim são:

| Atalho | O que faz |
|---|---|
| `<leader>ac` | Abrir/fechar o Claude |
| `<leader>af` | Focar o Claude |
| `<leader>ar` / `<leader>aC` | Retomar / continuar a conversa |
| `<leader>ab` | Adicionar o buffer atual ao contexto |
| `<leader>as` | Enviar a seleção (no explorer: adicionar arquivos) |
| `<leader>aa` / `<leader>ad` | Aceitar / recusar o diff proposto |

**Pedidos prontos** (em português; funcionam com seleção ou no arquivo inteiro), de `lua/custom/codigo/ai.lua`:

| Atalho | Pedido |
|---|---|
| `<leader>ae` | Explicar o código |
| `<leader>aR` | Revisar (bugs, riscos, melhorias) |
| `<leader>aT` | Gerar testes |
| `<leader>aD` | Documentar |
| `<leader>ax` | **Corrigir os erros** (manda os diagnósticos da linha/seleção) |
| `<leader>ap` | Pedido livre sobre o trecho |
| `<leader>am` | Escolher o modelo |
| `<leader>aq` | Fechar diffs pendentes |

Se o Claude não estiver aberto, ele abre sozinho, espera conectar e então envia.

### 13.1 Aprender um assunto do zero — `<leader>aL` / `:Aprender`
Arquivo: `lua/custom/codigo/aprender.lua`. Um **curso completo** com o Claude como professor: você diz o assunto (C++, Java, Docker, OpenGL, redes…) e ele ensina desde as bases até o estado da arte, em ordem de dependência. Exemplo com C++: como o computador funciona e o binário, depois compilador e árvore de sintaxe, tipos, operadores, memória, pré-processador, orientação a objetos, estruturas de dados, C++ moderno, arquivos, threads e otimização lendo o assembly.

- **`:Aprender C++`** (ou `<leader>aL`, que lista os cursos começados e oferece um novo) abre o curso numa **aba própria**, com a aula em cima e o professor embaixo.
- **Primeira sessão:** um diagnóstico do que você já sabe, depois o `PLANO.md`. O plano começa do zero e **não pula nenhum tópico**; o diagnóstico muda a profundidade e o nível dos exercícios.
- **Aulas longas e densas**, uma por arquivo, sempre com a mesma estrutura:
  - por que o conceito existe;
  - o conceito completo;
  - o que a máquina faz por dentro, com algo que você observa (assembly, endereços, bytes);
  - exemplos que compilam;
  - erros comuns, com a mensagem de erro real;
  - exercícios **sem resposta** e perguntas de fixação;
  - referências primárias (padrão da linguagem, documentação oficial).
- **O professor não faz os exercícios por você:** dá dicas em níveis e corrige quando você pede (`corrigir 3`). Os exemplos rodam com o painel do projeto (`<leader>r`).
- **Dá para parar e voltar dias depois:** tudo fica em arquivos, e a sessão seguinte lê o `PROGRESSO.md` e continua de onde parou.

Cada assunto fica em `<Área de trabalho>/aprender/<assunto>/` (no macOS, `~/Desktop/aprender/`; no Windows, a Área de Trabalho que o sistema informa, inclusive quando ela foi movida para o OneDrive):

| Arquivo | Para quê |
|---|---|
| `CLAUDE.md` | regras do professor (o Claude Code lê sozinho a cada sessão; pode editar para mudar o estilo). Quando as regras desta config mudam, o curso pergunta ao abrir se quer **atualizar** (o anterior fica em `CLAUDE.md.bak`) ou **manter o seu**; quem mantém só é perguntado de novo na próxima mudança |
| `PLANO.md` / `PROGRESSO.md` / `diagnostico.md` | plano com checkboxes · onde parou e dificuldades · respostas do diagnóstico |
| `aulas/NN-tema.md` | as aulas (a de número mais alto abre em cima) |
| `exercicios/NN-tema/` | exemplos e exercícios de cada aula, e a correção (`CORRECAO.md`) |
| `.claude/settings.json` | deixa o professor escrever aulas **só nesta pasta** sem pedir licença; comandos (compilar, rodar) continuam pedindo |

Na conversa você pode digitar: `próxima aula`, `corrigir N`, `explica de novo X`, `mais exercícios`, `prova do módulo`, `onde parei?`, `refazer o plano`. Só existe uma conversa com o Claude aberta por vez; se houver outra, ele pergunta antes de fechá-la (responder não também não cria a pasta do assunto novo). Pedir um curso que já está aberto volta para a aba dele em vez de abrir outra.

As aulas (e qualquer `.md`) abrem **renderizadas** (`lua/plugins/markdown.lua`, render-markdown.nvim): tabelas com bordas e colunas alinhadas, títulos com fundo, código emoldurado e checkboxes desenhados. O arquivo não muda; a linha do cursor e o modo de inserção mostram o texto cru. `<leader>um` liga/desliga. Links entre aulas e para seções (`[x](02-tipos.md#ponteiros)`) abrem com `<CR>`.

O curso é achado pelo título, pelo nome da pasta ou pelo nome original (`:Aprender cpp` e `:Aprender C++` abrem o mesmo), então editar o título no `CLAUDE.md` não cria um curso duplicado. Um nome sem letra nem número (`...`) é recusado com um aviso.

---

## 14. Templates — `<leader>T`
Arquivos: `lua/custom/projetos/templates.lua`; conteúdo em `templates/<categoria>/`.

| Atalho / comando | O que faz |
|---|---|
| `<leader>Tn` ou `:Template` (ou `t` na tela inicial) | **Novo a partir de template**: escolhe o template e onde criar |
| `<leader>Ta` ou `:TemplateApply` | Aplicar um template de arquivo no buffer atual |
| `<leader>Te` ou `:TemplateExport` | **Exportar pastas/arquivos existentes como template** |
| `T` no explorador | Marque pastas/arquivos com `<Tab>` e aperte `T` para exportar |
| `<leader>To` | Abrir a pasta de templates |

### 14.1 Dois tipos de template
- **Arquivo comum** (ex: `templates/cpp/classe.hpp`): vira um arquivo novo. Se o buffer atual for novo e vazio, é aplicado nele.
- **`.tree` (estrutura):** cria pastas, arquivos e roda comandos.

### 14.2 Templates de projeto disponíveis

| Categoria | Template | O que cria |
|---|---|---|
| C++ | `projeto-cmake` | CMake + GoogleTest + compile_commands |
| C++ | `projeto-biblioteca` | biblioteca (lógica) + executável + testes + **CMakePresets** (debug/release/asan) |
| C++ | `jogo-raylib` | jogo 2D com raylib 6.0 (baixada pelo CMake; usa o GLFW do sistema, que o `:DevCheck` instala no grupo Gráficos) |
| C++ | `jogo-raylib-raygui` | raylib + raygui: menu com botões, slider e caixa de seleção |
| C++ | `opengl-glfw` | OpenGL 3.3 core: GLFW + glad (vem com o GLFW, sem Python) + glm; shaders em arquivos |
| C++ | `vulkan-triangulo` | Vulkan 1.3 com *dynamic rendering*, validação em Debug, shaders pelo `glslc` (o `:DevCheck` instala o Vulkan de desenvolvimento, a validação e o `glslc`) |
| Java | `projeto-maven` / `projeto-gradle` | Java 21 + JUnit 5 |
| Java | `projeto-spring-boot` | Spring Boot 3 + JPA + H2 + testes |
| Java | `projeto-spring-postgres` | Spring completo: Postgres + Flyway + DTOs + erros RFC 9457 + Actuator + Compose + Testcontainers |
| Go | `api-http` / `api-gin` | API só com a biblioteca padrão / com Gin |
| Go | `api-postgres` | chi + pgx + migrations embutidas + desligamento limpo + Compose |
| Node | `api-express-ts` / `api-fastify-ts` / `api-nestjs` | APIs em TypeScript |
| Node | `api-express-prisma` | Express + Prisma + Postgres + zod; testes sem banco |
| Full-stack | `fullstack/monorepo` | `apps/web` (React) + `apps/api` (Express+Prisma) + Postgres; `npm run dev` sobe os dois |
| React | `projeto-vite-react-ts` / `projeto-next` | Vite+React+TS / Next.js App Router |
| Vue | `projeto-vue` | Vue 3 + Router + TS + testes |
| Svelte | `projeto-sveltekit` | SvelteKit 2 + Svelte 5 + rota de API + testes |
| Angular | `projeto-angular` | Angular 19 (standalone, signals, rotas, lazy loading) |
| PHP | `projeto-laravel` | `composer create-project laravel/laravel` |
| HTML | `site-basico` | HTML/CSS/JS para o Live Server |
| Rust | `projeto-cli` | Cargo + clap (argumentos) + anyhow (erros) + testes de unidade e de ponta a ponta |
| Zig | `projeto-zig` | `build.zig` + executável + módulo com testes (Zig 0.17+) |
| Julia | `projeto-julia` | módulo em `src/`, `main.jl` e `test/runtests.jl`, sem pacotes externos |
| Julia | `simulacao-edo` | equações diferenciais (presa-predador) sem pacotes externos: integrador RK4, gráfico no terminal e CSV |
| Assembly | `hello-nasm` | x86-64 Linux com NASM, chamadas de sistema diretas (sem libc) + `Makefile` |
| Assembly | `asm-com-c` | funções em assembly chamadas de C (convenção System V) + testes |
| R | `analise-estatistica` | só R base: descritiva, teste t de Welch, regressão e gráfico em PNG |
| Terraform | `modulo` | módulo com variables/main/outputs/versions + exemplo |
| K8s | `app.yaml`, `ingress.yaml` | Deployment+Service, Ingress |
| Docker | `Dockerfile.{node,spring,go,python,cpp,estatico,vite,laravel}`, `dockerignore`, `compose.yaml` | arquivos soltos: multi-stage, sem root e com `HEALTHCHECK` |

**Servidores prontos (`servidor/`):** cada um sobe inteiro com `docker compose up --build`. Todos trazem:
- Dockerfile, `compose.yaml` com o banco (healthcheck e volume) e `/health`;
- um **`.env` com senha aleatória** (fora do git e da imagem);
- porta aberta **só neste PC** (`127.0.0.1`).

**O banco é escolhido na criação.** Antes do nome do projeto, o template pergunta "Banco de dados" (tecla do número, ou Enter para o primeiro) e gera só o código daquele banco: driver, `compose.yaml` e um arquivo com todo o acesso ao banco (`app/db.py`, `banco.go`, `src/banco.ts`...). As rotas são as mesmas em qualquer banco.

Para publicar num servidor, use `<leader>kw` e marque o mesmo banco para a app ([seção 19.3](#193-publicar--deploy-de-um-projeto-leaderkw)).

| Template | O que cria | Bancos |
|---|---|---|
| `python-api` | FastAPI; documentação em `/docs` | Postgres, MySQL, MongoDB, Cassandra, Oracle, SQL Server |
| `go-api` | Go `net/http` (sem framework), desligamento limpo | Postgres, MySQL, MongoDB, Cassandra, SQL Server (sem Oracle: o driver Go sem cgo não entra no Oracle 26ai) |
| `node-api-redis` | Express 5 + TypeScript + Redis 8 (contador em `/api/visitas`) | os seis do `python-api` |
| `spring-api` | Spring Boot 4.1 (Java 25) + Actuator (`/health`); JPA nos relacionais, Spring Data no MongoDB e no Cassandra | os seis do `python-api` |
| `rust-api` | axum + tokio; imagem final só com o executável | Postgres, MySQL, MongoDB |
| `next` | Next.js 16 (App Router, saída `standalone`) + React 19; página com *server action* | Postgres, MySQL, MongoDB |
| `django` | Django 6 + gunicorn + WhiteNoise; migrations ao subir, admin pronto | Postgres, MySQL, Oracle |
| `laravel` | Laravel (PHP 8.4-FPM + Caddy). Cria o Laravel com o Composer do PC ou, sem PHP, com o do Docker | MySQL, Postgres |
| `ia-api-modelo` | FastAPI que serve um classificador de texto (scikit-learn) treinado no build; grava cada previsão no banco | Postgres |
| `site-estatico-caddy` | HTML/CSS/JS pelo Caddy: compressão, cache, cabeçalhos de segurança e página 404 | nenhum |

Versões dos bancos: PostgreSQL 18, MySQL 8.4, MongoDB 8, Cassandra 5, Oracle Database Free 23ai e SQL Server 2022 Express.
- **Cassandra, Oracle e SQL Server** levam um a dois minutos para subir na primeira vez e pedem cerca de 2 GB de RAM cada.
- **MongoDB 5 ou mais novo** só roda em CPU com AVX (em x86-64). Em máquina sem AVX o container cai com "Illegal instruction".
- **Oracle e SQL Server** têm licença própria: Oracle Database Free (até 2 CPUs, 2 GB de RAM e 12 GB de dados) e SQL Server Express (10 GB por banco).

**IA, dados e simulação (Python):** cada projeto traz um `Makefile`. O primeiro `make run` (ou `<leader>rr`) cria o `.venv` da pasta e instala as bibliotecas; `make test` (`<leader>rt`) roda os testes. Todos vêm com dados de exemplo e dizem no `README.md` onde trocar pelos seus.

| Categoria | Template | O que cria |
|---|---|---|
| IA | `classificador-sklearn` | do CSV ao modelo salvo: pipeline, validação cruzada, métricas em JSON, `prever.py` |
| IA | `rede-neural-pytorch` | PyTorch em CPU: dados, modelo, laço de treino, validação e checkpoint |
| IA | `reforco-gymnasium` | aprendizado por reforço num ambiente simulado próprio (API do Gymnasium) + Q-learning + comparação com políticas simples |
| Dados | `previsao-series` | série temporal: base de comparação, Holt-Winters, backtest e previsão com gráfico |
| Dados | `analise-estatistica` | pandas + scipy: descritiva, teste t, intervalo de confiança, tamanho de efeito, correlação, regressão, qui-quadrado |
| Dados | `limpeza-dados` | CSV bagunçado → Parquet limpo; cada linha recusada sai com o motivo |
| Dados | `teste-ab` | tamanho da amostra antes, e análise depois por teste z, bootstrap e Bayes |
| Dados | `painel-streamlit` | painel no navegador: filtros, indicadores, gráficos, tabela e download |
| Simulação | `monte-carlo` | modelo com incerteza → distribuição, percentis, intervalo de confiança e convergência |
| Simulação | `eventos-discretos` | filas com SimPy: espera por número de atendentes, conferida com a fórmula M/M/1 |
| Simulação | `manim-cenas` | animações matemáticas com Manim: tangente móvel, soma de vetores, soma de Riemann |
| Simulação | `manim-simulacao` | modelo numérico (RK4) separado da animação: pêndulo com espaço de fase, projétil com arrasto |

Os dois de Manim não precisam de LaTeX (usam `Text`); o vídeo sai em `media/videos/`. No Linux e no macOS o `pip` compila o pycairo, que precisa do Cairo de desenvolvimento: o `:DevCheck` instala (grupo "Ciência e linguagens novas").

Há também **templates de arquivo**:
- Java: Classe, Controller, Entity, Repository, Service;
- PHP: Controller, Model;
- C++: classe.hpp, main_hello.cpp;
- componentes: React, Angular, Svelte.

Os templates Node rodam `npm install`, e os Go rodam `go mod tidy`, ao final.

### 14.3 Escrever o seu próprio template
Variáveis que funcionam em qualquer template:

| Variável | Vira |
|---|---|
| `{{_date_}}` `{{_author_}}` `{{_email_}}` | data, autor, e-mail |
| `{{_file_name_}}` `{{_upper_file_}}` `{{_camel_file_}}` | nome do arquivo (normal / MAIÚSCULO / CamelCase) |
| `{{_cursor_}}` | onde o cursor fica no final |
| `{{_variable_}}` | pergunta **toda vez** que aparece |
| `{{_ask:Nome_}}` | pergunta **uma vez** por nome (ex: `{{_ask:Projeto_}}` em vários lugares = uma pergunta) |
| `{{_lua:expressão_}}` | resultado de uma expressão Lua |

**Escolhas (só no `.tree`):** uma pergunta de múltipla escolha que muda o que é gerado.

| No template | Efeito |
|---|---|
| `# @escolha banco "Banco de dados": postgres=PostgreSQL 18 \| mysql=MySQL 8.4` | pergunta uma vez; a primeira opção é o padrão (Enter) |
| `{{_banco_}}` · `{{_banco_nome_}}` | a opção escolhida (`mysql`) e o nome dela (`MySQL 8.4`) |
| `#@se banco=mysql,oracle` … `#@fim` | as linhas entre os dois só entram nessas opções (`banco!=mysql` inverte; pode ficar um dentro do outro) |
| `#@incluir servidor/_bancos/{{_banco_}}.frag servico` | cola a parte `#@parte servico` daquele arquivo |

Pastas que começam com `_` (como `templates/servidor/_bancos/`) guardam esses pedaços e não aparecem no seletor.

**Autor e e-mail:** vêm de um módulo `uteis` opcional (`lua/uteis.lua` retornando `{ author = "...", email = "..." }`); sem ele, são usados os valores padrão.

Sintaxe do `.tree`:
```text
# Descrição que aparece na lista (1ª linha)
# @no-header               ← (opcional) não põe cabeçalho de autor nos arquivos
{{_ask:Projeto_}}(
  README.md,                ← arquivo vazio
  src(                      ← pasta
    main.c: <<<EOF
#include <stdio.h>
int main(void) { puts("{{_ask:Projeto_}}"); }
EOF
  ),
  ?bin:gcc,                 ← verifica dependência (bin:, npm:, pip:, cargo:, apt:, plugin:)
  !make                     ← roda um comando nessa pasta (em segundo plano)
)
```

**Regras da sintaxe:**
- Nomes não podem ter espaço, vírgula, parênteses ou dois-pontos.
- O conteúdo entre `<<<TAG` e `TAG` é literal. Use outra tag (`<<<CODE … CODE`) se o texto tiver uma linha `EOF`.
- Linhas começando com `#` fora de um bloco são comentários.
- Os comandos `!` rodam **ao mesmo tempo**, então não dependa da ordem entre eles.

---

## 15. Snippets
Arquivos: `snippets/<filetype>.json`, no formato do VS Code (`snippets/all.json` vale em qualquer arquivo). O autocomplete (blink.cmp) lê essa pasta: **digite o prefixo** e o snippet aparece.

| Atalho / comando | O que faz |
|---|---|
| `<leader>Ts` ou `:SnippetNew` | Criar snippet. No modo **visual**, a seleção vira o corpo |
| `<leader>Tl` ou `:Snippets` | Listar e inserir (`<C-e>` edita, `<C-x>` remove) |
| `<leader>TS` | Abrir a pasta de snippets |

No corpo, use:
- `$1`, `${2:padrão}` e `${3|a,b,c|}` para os campos;
- `$0` para o cursor final;
- variáveis como `$TM_FILENAME` e `$CURRENT_YEAR`.

**Os que já existem:**

| Linguagem | Prefixo — descrição |
|---|---|
| C++ | `cpmain` esqueleto de competição · `fastio` E/S rápida · `forr` for por range · `cpvec` lê n e um vector · `cpbfs` BFS · `cpdfs` DFS com lambda · `cpgraph` lê grafo |
| raylib (C++) | `rlmain` janela e laço · `rlmove` mover com setas/WASD · `rltex` textura · `rlcam` câmera 2D · `rlsom` som |
| OpenGL/Vulkan (C++) | `glwin` janela GLFW 3.3 · `glshader` compilar shader com erro · `glvao` VAO/VBO · `glmmvp` matrizes · `vkcheck` VK_CHECK · `vkbarrier` barreira de imagem |
| GLSL (`.vert`/`.frag`) | `glvert` · `glfrag` (OpenGL 3.3) · `vkvert` · `vkfrag` (Vulkan) |
| Dockerfile | `dkmulti` multi-stage · `dkuser` sem root · `dkhealth` HEALTHCHECK · `dkcache` cache do BuildKit · `dkpy` Python · `dkgo` Go |
| compose (YAML) | `dcpg` Postgres · `dcmysql` MySQL · `dcmongo` MongoDB · `dccassandra` Cassandra · `dcoracle` Oracle · `dcmssql` SQL Server · `dcredis` Redis · `dcapp` app que espera o banco · `dccaddy` Caddy com HTTPS |
| Python | `fapi` app FastAPI · `fget` rota GET · `fpost` POST com validação |
| TypeScript | `exapp` app Express 5 · `exroute` rota |
| Java | `restcontroller` · `dto` (record com validação) · `test` · `testclass` · `webmvctest` |
| Go | `handler` (responde JSON) · `writejson` · `ttest` (table-driven) · `errw` (`fmt.Errorf(...: %w)`) |
| React (JSX/TSX) | `rcomp` componente · `ust` useState (o nome do setter é o 2º campo) · `uef` useEffect · `ufetch` hook de fetch |

---

## 16. Úteis — `<leader>U`

| Atalho | O que faz |
|---|---|
| `<leader>Ux` | Executar um comando de shell na pasta do arquivo (em segundo plano, avisa ao terminar) |
| `<leader>Uv` | Verificar dependência: `bin:git`, `npm:axios`, `pip:requests`, `cargo:ripgrep`, `apt:curl`, `plugin:telescope` (em segundo plano) |
| `<leader>Ucz` / `<leader>Ucg` | Compactar o arquivo/pasta atual em `.zip` / `.tar.gz` (sem o programa `zip`, como no Windows, usa o `tar`) |
| `<leader>Ud` | Descompactar |
| `<leader>Ue` | Enviar para outro lugar: `usuario@host:/caminho/` usa `scp`; caminho local usa `cp` |
| `<leader>Ug` | **Guias** "como fazer" por objetivo (`guias/`, também `:Guias` e `h` na tela inicial) |

---

## 17. Kubernetes e Docker
Só aparecem com a ferramenta instalada.

| Atalho | Precisa de | O que faz |
|---|---|---|
| `<leader>kk` | k9s | painel do cluster em tela cheia |
| `<leader>kK` | kubectl | **kubectl.nvim**: pods, logs, describe e edit dentro do Neovim |
| `<leader>ka` / `<leader>kd` | kubectl | `kubectl apply -f` / `delete -f` do arquivo atual |
| `<leader>kc` | kubectl | trocar de contexto (cluster) |
| `<leader>kD` | lazydocker | painel do Docker |

Nos YAML de `k8s/`, `kube/`, `manifests/` e `deploy/`, o yamlls valida com o schema do Kubernetes. `:Kubectl`, `:Kubectx` e `:Kubens` também funcionam.

---

## 18. Servidores e rede
Arquivos: `lua/custom/servidores/` (índice no topo de `init.lua`; mapa em [ARQUITETURA.md](ARQUITETURA.md)). Comando: `:Servers [seção]`.

No which-key, os atalhos de `<leader>k` aparecem **agrupados por assunto** pelo prefixo do nome: **Este PC:**, **K8s:**, **Monitor:**, **Painel:**, **Publicar:** e **Servidor:**.

| Atalho | Seção |
|---|---|
| `<leader>ks` | **Painel**: visão geral de tudo (veja 18.0) |
| `<leader>kp` | **Portas locais**: o que está escutando, de qual processo, se só local ou exposto na rede |
| `<leader>kn` | **Rede local**: interfaces e IPs, gateway, DNS, IP público, hostname |
| `<leader>kr` | **Servidores SSH**: lista, adicionar e o menu de cada servidor |
| `<leader>km` | **Checagens e monitor** |
| `<leader>kt` | **Túneis SSH** |
| `<leader>kS` | Serviços deste PC (systemd no Linux · launchd no macOS · serviços do Windows) |
| `<leader>kf` | Firewall deste PC (ufw no Linux · firewall de apps no macOS · Firewall do Windows) |
| `<leader>ko` | **Executar comando** num servidor (resultado numa janela) |
| `<leader>ke` | **Compartilhar** uma pasta (só leitura) ou uma app, na rede local ou na internet, com prazo |
| `<leader>kz` | **Segurança**: tudo o que este PC está expondo, com risco e prazo |
| `<leader>kh` | **Este PC: acesso SSH** (ligar/desligar; só chave, rede local, com prazo) |
| `<leader>kA` | **Chaves SSH autorizadas**: quem pode entrar neste PC (ver, adicionar, remover, renomear) |

**Teclas dentro das telas** (o rodapé de cada tela mostra as dela):
- `q`/`Esc` fecha, `r` atualiza, `a` liga/desliga a atualização automática.
- **Portas:** `K` mata o processo (pede confirmação), `o` abre no navegador, `y` copia.
- **Checagens:** `A` adiciona, `d` remove, `m` liga/desliga o monitor.
- **Túneis:** `<CR>` liga/desliga, `A` novo, `o` abre, `d` remove.
- **Portas de um servidor remoto:** `t` cria um túnel para aquela porta, `c` testa daqui, `o` abre.

### 18.0 Painel (`<leader>ks`) — o que existe e o que está no ar
Uma tela só, que vai se completando sozinha enquanto os status chegam. Ela responde: **quantos servidores existem, quais estão no ar, quantos containers rodam em cada um, quais apps estão publicadas (onde e como) e o que este PC mostra na rede local.**

```text
 2 servidor(es) · 1 no ar · 2 container(s) rodando · 3 app(s) publicada(s)
 ● no ar   ○ fora   ◐ atenção   … verificando   ◌ privado

 SERVIDORES (2)
 ◐ vps        ubuntu@1.2.3.4       no ar · 2 de 4 container(s) rodando
 ○ morto      root@10.255.255.1    fora do ar / SSH não responde

 APPS PUBLICADAS (3)
 ● api        vps · sslip.io+HTTPS   https://api.1-2-3-4.sslip.io   HTTP 200 · 85 ms
 ○ teste      vps · IP:porta         http://1.2.3.4:9000             container parado
 ◌ admin      vps · privado          localhost:4000 via túnel (t)    container rodando

 ESTE PC NA REDE LOCAL (192.168.0.10 · wlp2s0)
 ● 5173   node      http://192.168.0.10:5173   aberto na rede
 ◐ 3000   node      só neste PC (127.0.0.1) — o celular não vê · ? explica

 TÚNEIS SSH E MONITOR
 ○ pg         localhost:15432  → vps 127.0.0.1:5432
 ○ monitor desligado · 0 checagem(ns)
```

**Ícones:**

| Ícone | Significa |
|---|---|
| `●` | no ar / respondendo |
| `○` | fora, parado ou sem resposta |
| `◐` | atenção: responde, mas falta algo (SSH sem chave, container parado, app só em localhost) |
| `…` | ainda verificando |
| `◌` | privado (acessível só por túnel SSH) |

**Como cada status é descoberto:**
- **Servidor:** roda `docker ps` via SSH.
  - Se o SSH falhar, testa a porta 22 para diferenciar "fora do ar" de "falta a chave SSH".
  - "2 de 4 containers" quer dizer que 2 estão parados (ícone `◐`).
- **App:** acessa o endereço público (HTTP/HTTPS) e mostra o código e o tempo de resposta, ou o motivo em português: sem resposta, conexão recusada, DNS não resolve. Também diz se o container da app está parado.
- **Este PC:** lista os programas escutando em portas ≥ 1024, com o **endereço da rede local** pronto para abrir no celular.

**Teclas** (também listadas dentro da janela):

| Tecla | Ação |
|---|---|
| `Enter` | no servidor: menu dele · na app: menu de deploy · na porta: copia o endereço de rede · no túnel: liga/desliga · no monitor: liga/desliga |
| `o` / `y` | abrir no navegador / copiar o endereço |
| `l` | **liberar a porta no firewall deste PC só para a rede local** |
| `d` | **remover** o servidor ou a app selecionada (veja abaixo) |
| `n` / `v` | novo servidor / criar VPS na Oracle |
| `w` / `x` / `t` | publicar o projeto atual / containers / túneis |
| `m` | menu completo (o antigo `<leader>ks`, também em `:Servers`) |
| `a` / `r` | atualizar sozinho a cada 30s / atualizar agora |
| `?` | ajuda: ícones, rede local e formas de publicar |

**Remover o que está fora do ar (`d`):**

| Item selecionado | O que acontece |
|---|---|
| app | Você escolhe entre três opções: **desligar no servidor e remover da lista** (para o container ou serviço systemd e fecha a porta pública que só ela usava, mantendo `~/apps/<nome>`), **só remover da lista** (a app continua rodando lá) ou **desligar e apagar tudo** (inclusive o `.env` de produção, com confirmação). Se a app estava num domínio, oferece atualizar o proxy. |
| servidor | Sai da lista **junto com as apps e túneis dele**. Nada é apagado no servidor: para desligar as apps lá, remova cada app com `d` **antes**. |
| host do `~/.ssh/config` | Só é **ocultado** do painel; o arquivo não muda. Para mostrar de novo: `:Servers ocultos`. |

Uma app cujo servidor não existe mais aparece como `○ sem servidor (d)`.

### 18.0.1 Mostrar uma app deste PC no celular (rede local, IP:porta)
Serve para testar o site/app no celular ou em outro PC **da mesma rede Wi-Fi**, sem servidor nenhum.
1. Rode a app normalmente (`<leader>rr`).
2. Abra o **Painel** (`<leader>ks`) e veja a seção **ESTE PC NA REDE LOCAL**:
   - `● 5173 … http://192.168.0.10:5173 aberto na rede`: selecione, aperte `Enter` (copia) e abra no celular.
   - `◐ 3000 … só neste PC (127.0.0.1)`: a app só escuta em localhost. Faça ela escutar em **0.0.0.0**:

| Projeto | Como |
|---|---|
| Vite (React, Vue, Svelte) | `npm run dev -- --host` |
| Next.js | `next dev -H 0.0.0.0` |
| Angular | `ng serve --host 0.0.0.0` |
| Express/Fastify/Nest | `app.listen(port, "0.0.0.0")` (o Express já faz isso por padrão) |
| Spring Boot | já escuta em todas (ou `server.address=0.0.0.0`) |
| Go | `:8080` (sem `localhost` na frente) |
| Python | `flask run --host 0.0.0.0` · `uvicorn app:app --host 0.0.0.0` |

3. **Não abriu no celular?** O firewall deste PC pode estar bloqueando: selecione a porta no Painel e aperte `l`. Ele libera a porta **só para a rede local** (192.168.0.0/16, 10.0.0.0/8 e 172.16.0.0/12), com prévia antes de rodar.
4. **Mesma rede:** celular e PC precisam estar na mesma rede. Wi-Fi de visitante costuma isolar os aparelhos.

> **Não confunda com o "IP:porta" do deploy** ([seção 19.4](#194-as-5-formas-de-publicar)). Aquele publica numa **VPS** para a internet, em `http://IP-DO-SERVIDOR:porta`. Este aqui é **o seu PC na sua rede**.

### 18.1 Cadastrar um servidor
1. `<leader>kr` → **+ Adicionar servidor**.
2. Informe nome, host/IP, usuário, porta SSH e chave (vazio = a padrão do ssh).
   - No **Host/IP** vai **só o endereço**. Se digitar `IP:porta`, `http://…` ou `usuario@IP`, ele separa sozinho e avisa. Uma porta como 5500 ou 3000 é de app, não de SSH (que costuma ser 22).
   - Ele avisa quando o IP é **da rede local** (só responde nessa rede) e pergunta antes de cadastrar **este próprio PC**. As apps daqui já aparecem em **ESTE PC NA REDE LOCAL**, sem cadastro.
3. No menu do servidor, use **Copiar minha chave SSH** (`ssh-copy-id`) para entrar sem senha. As telas remotas usam SSH **não interativo** e precisam da chave.

Os hosts do `~/.ssh/config` aparecem sozinhos na lista.

### 18.2 Menu de um servidor
- **Abrir SSH:** um terminal no servidor.
- **Status:** carga, memória, disco, rede, processos que mais usam CPU.
- **Portas escutando no servidor.**
- **Serviços (systemd):** status, logs ao vivo, reiniciar, parar. Num **servidor** é sempre systemd; neste PC, veja 18.9.
- **Docker:** logs, shell no container, reiniciar, parar, iniciar, uso de CPU/memória.
- **Firewall (ufw):** ver regras, liberar porta, liberar um IP, remover regra, ativar (libera o SSH antes).
- **Preparar servidor**, **Stack de containers** e **Oracle: abrir portas** ([seções 19](#19-preparar-servidor-containers-deploy-e-publicação) e [20](#20-oracle-cloud-free-tier)).
- **Novo túnel**, **Testar uma porta daqui**, **Copiar minha chave**.
- **Remover da lista**, junto com as apps e túneis dele. Nos hosts do `~/.ssh/config` a opção é **Ocultar do painel**.

### 18.3 Checagens e monitor
Cadastre alvos como `https://api.site.com/health` ou `1.2.3.4:5432`.
- **URL:** conta como no ar se responder com HTTP 200–399.
- **host:porta:** conta como no ar se a porta TCP aceitar a conexão.
- **Monitor** (`m`): checa a cada 60s, **notifica quando algo cai ou volta** e mostra `󰒍 N fora` na barra de status.

### 18.4 Túneis SSH
Levam uma porta do servidor para o seu PC (`ssh -L`). Por exemplo, o Postgres do servidor aparece em `localhost:15432`.
- O túnel pode ser salvo para ligar depois com `<CR>`.
- Todos são desligados ao sair do Neovim.

### 18.5 Executar comando num servidor (`<leader>ko`)
Roda um comando e mostra a saída numa janela, sem abrir terminal. Também está no menu do servidor: **Executar comando**.
- Escolha o servidor, digite o comando (ex: `df -h`, `docker ps`, `tail -n 50 /var/log/syslog`) e veja o resultado com ✔/✖ e o tempo.
- Na janela: `r` roda de novo, `e` edita o comando, `h` mostra o histórico daquele servidor, `y` copia a saída.
- Para algo interativo (`htop`, `sudo` com senha, editores), use **Abrir SSH (terminal)**.

Qualquer máquina com SSH vale como "servidor", inclusive outro PC da sua casa.

### 18.6 Compartilhar uma pasta ou uma app (`<leader>ke`)
Serve para mostrar algo **deste PC** a outras pessoas, **sem VPS**.

| Opção | Quem acessa | O que fica exposto |
|---|---|---|
| **Pasta** | internet **ou** rede local | só a pasta escolhida, **somente leitura** |
| **App (porta)** | internet | só aquela app (as rotas dela); nada do resto do PC |

**Como a pasta é protegida:**
- Só aquela pasta e o que está dentro. Caminhos com `..`, mesmo codificados (`%2e%2e`), e **links simbólicos que apontam para fora** dão 404 e nem aparecem na listagem.
- **Arquivos ocultos nunca são servidos:** `.env`, `.git`, `.ssh` etc.
- O endereço tem um **código aleatório**: `https://…/9f3a7c1e02bd/`. Sem ele, tudo dá 404.
- Aceita só leitura (GET/HEAD); qualquer outra coisa dá 405.
- **Pastas recusadas:** a home inteira (`~`), `/`, `~/.ssh`, `~/.config`, `~/.local` e pastas do sistema. Escolha uma subpasta.
- Antes de compartilhar, avisa se houver arquivos com cara de sensíveis (`*.pem`, `*.key`, `id_rsa`, "senha").

**Exemplo: mandar as fotos da viagem para alguém:**
1. `<leader>ke` → **Pasta** → `~/Imagens/viagem`.
2. **Internet** → **1 hora**.
3. Em ~10 segundos o link `https://palavras-aleatorias.trycloudflare.com/9f3a…/` já está **copiado**. É só mandar.
4. A pessoa vê a lista de arquivos e baixa o que quiser. A tela de Segurança conta os acessos.
5. Depois de 1 hora, o Neovim pergunta se fecha. Sem resposta em 2 minutos, fecha sozinho. Ao sair do Neovim, fecha também.

**Rede local:** escolha **Rede local** no passo 2. O endereço fica `http://192.168.x.x:<porta>/<código>/`, para quem está no mesmo Wi-Fi.

**App (porta):** com a app rodando (ex: `npm run dev` na porta 5173), `<leader>ke` → **App** → escolha a porta → prazo. Quem tiver o link acessa a app.

**Como o link pela internet funciona:**
- Usa o `cloudflared` (grátis, **sem conta**). Se faltar, o Neovim oferece instalar: `~/.local/bin` no Linux, `brew` no macOS ou `winget` no Windows. Também dá para instalar pelo `:DevCheck`.
- O túnel **sai** do seu PC para a Cloudflare, então não é preciso abrir portas no roteador (funciona até com CGNAT).
- **É temporário:** o endereço muda a cada vez. Para algo que fica sempre no ar, use uma VPS ([seção 19](#19-preparar-servidor-containers-deploy-e-publicação)).
- **Rede que bloqueia a Cloudflare** (escolas, empresas, Wi-Fi público costumam fechar a porta 7844): o Neovim troca sozinho para o **link reserva** pela porta 443, do [pinggy.io](https://pinggy.io) (grátis, sem conta, usa só o `ssh`). O endereço fica `https://….free.pinggy.net/<código>/` e dura **no máximo 1 hora** (limite do plano grátis).

### 18.7 Acesso SSH a este PC (`<leader>kh`)
Serve para usar este PC a partir de outro aparelho da **mesma rede**: terminal, `scp`/`rsync`, rodar programas.
1. No **outro aparelho**, gere a chave com `ssh-keygen -t ed25519` e copie o conteúdo de `~/.ssh/id_ed25519.pub`.
2. Aqui: `<leader>kh` → cole a chave → escolha por quanto tempo (1 h, 4 h, 1 dia ou até desligar) → revise a prévia → `Enter`.
3. **O que é feito:**
   - instala o servidor SSH, se faltar;
   - **só chave** (sem senha e sem root);
   - autoriza a chave colada;
   - libera a porta 22 **só para a rede local**.

   **Por sistema:**
   - **Linux:** instala o `openssh-server` se faltar e libera a porta no ufw, se ativo.
   - **macOS:** liga o *Login Remoto* (o sshd já vem no sistema). O firewall de apps permite sozinho.
   - **Windows:** instala o recurso **OpenSSH Server** e cria uma regra no Firewall do Windows só para a rede local.
     - Roda numa **janela de administrador**: o Windows pede confirmação (UAC).
     - Se a sua conta é administradora, a chave vai para `C:\ProgramData\ssh\administrators_authorized_keys`, que é a regra do OpenSSH do Windows.
4. No outro aparelho, rode o comando mostrado no fim, por exemplo `ssh zezinho@192.168.0.10`.
5. **Ao vencer o prazo**, o Neovim pergunta se desliga. Se o Neovim estiver fechado nessa hora, pergunta na próxima abertura.

Com o SSH já ligado, `<leader>kh` oferece **desligar**, **endurecer** (tirar senha e root), **autorizar outra chave** ou **acesso de outra rede**.

**Acesso de outra rede (link temporário, 1 h):** para quando o outro computador está em outra rede, ou quando a rede isola os aparelhos (escola, empresa, Wi-Fi público) e o `ssh usuario@IP` não chega.
1. Ligue o SSH como acima e autorize a chave do outro computador.
2. `<leader>kh` de novo → **Acesso de outra rede** → **Abrir por 1 hora**.
3. O comando fica copiado. Rode no **outro computador** (precisa do `openssl`; no Windows, use o Git Bash):
   ```sh
   ssh -o ProxyCommand="openssl s_client -quiet -connect HOST:443 -servername HOST" zezinho@HOST
   ```
- Passa só pela porta **443**, a mesma do HTTPS, nos dois lados. Por isso funciona mesmo em rede que bloqueia a porta 22.
- É um túnel do [pinggy.io](https://pinggy.io) (grátis, sem conta). O SSH continua cifrado de ponta a ponta: o pinggy não vê o que você digita.
- **Só com chave:** se o SSH ainda aceitar senha, o Neovim recusa e pede para endurecer antes.
- Aparece na tela de Segurança (`<leader>kz`) como risco **alto**. Fecha em 1 hora, ou antes por lá. O endereço muda a cada vez.

> **Não abra o SSH do PC de casa para a internet** pelo roteador (redirecionamento de porta). Para uso eventual, use o **acesso de outra rede** acima; para algo fixo, use uma VPS.

### 18.7.1 Chaves SSH autorizadas (`<leader>kA`): quem pode entrar
O arquivo `~/.ssh/authorized_keys` tem uma chave pública por linha: quem tem a chave **privada** correspondente entra. A tela mostra cada linha com o nome e a impressão digital (`SHA256:...`, igual ao `ssh-keygen -l`).

| Tecla | Faz |
|---|---|
| `a` | adiciona: **recebe do outro aparelho** por `curl` (sem digitar), cola, ou usa uma chave deste PC |
| `d` | remove o acesso na hora (pede confirmação) |
| `c` | renomeia (o nome é só um lembrete de qual aparelho é) |
| `y` | copia a impressão digital |

- `●` = chave válida · `✖` = linha quebrada (digitada errado ou cortada; não serve, apague com `d`).
- Para conferir se é o aparelho certo: rode `ssh-keygen -lf ~/.ssh/id_ed25519.pub` nele e compare o `SHA256:...`.
- **Num servidor:** menu do servidor → *Chaves SSH autorizadas*. Avisa antes de remover a chave **deste PC** ou a **última** chave, para você não ficar trancado para fora.
- Nada é gravado se o arquivo mudou por fora desde que a tela leu. Antes de cada mudança fica uma cópia em `~/.ssh/authorized_keys.bak-nvim` (para desfazer: `cp ~/.ssh/authorized_keys.bak-nvim ~/.ssh/authorized_keys`).
- Também em `:Servers chaves` e em `<leader>kh` → *Chaves autorizadas*.

### 18.8 Segurança (`<leader>kz`): o que este PC está expondo
Uma tela com **tudo** o que está aberto, classificado por símbolo:

| Símbolo | Risco | Exemplos |
|---|---|---|
| `✖` | alto | pasta/app **na internet**; SSH deste PC **aceitando senha** |
| `▲` | médio | algo aberto na **rede local** (app em 0.0.0.0, container publicado, SSH só com chave) |
| `●` | baixo | só **neste PC** (túneis SSH, Live Server) |
| `✔` | — | nada exposto |

**Duas seções:**
- **Aberto pelo Neovim:** compartilhamentos, SSH deste PC, túneis e Live Server.
  - Mostram **quando fecham** e quantos acessos tiveram.
  - `x` fecha, `+` dá mais 30 min, `X` fecha tudo.
- **Aberto por fora do Neovim:** apps que você rodou com `--host`/0.0.0.0, containers publicados, SSH do sistema.
  - Mostram **há quanto tempo** estão abertos.
  - `K` encerra o processo ou para o container (com confirmação), `h` cuida do SSH.

**Vigia automático:**
- **Enquanto o Neovim está aberto:** a cada 15 minutos ele verifica o PC. Quando algo está **aberto na rede há mais de 2 horas**, avisa uma vez, com o caminho `<leader>kz` para encerrar. Isso vale para o que consome recursos ou fica exposto sem necessidade.
- **Prazos do que o Neovim abriu:** ao vencer, pergunta (fechar, +30 min, +2 h, sem prazo). **Sem resposta em 2 minutos, fecha sozinho.**
- **Coisas abertas por fora do Neovim:** ele **nunca encerra sozinho** (podem ser suas); só avisa.

O resumo também aparece no **Painel** (seção SEGURANÇA; `z` abre, `e` compartilha). `?` abre a ajuda com boas práticas.

### 18.9 Serviços e firewall deste PC (Linux, macOS, Windows)
`<leader>kS` e `<leader>kf` usam o que cada sistema tem:

| | Linux | macOS | Windows |
|---|---|---|---|
| **Serviços** (`<leader>kS`) | systemd: status, logs, reiniciar, parar | launchd: status, logs ao vivo (`log stream`), reiniciar, parar | serviços do Windows: status, eventos da última hora, reiniciar/parar (administrador) |
| **Firewall** (`<leader>kf`) | ufw: regras, liberar porta/IP, remover, ativar | firewall por aplicativo: ver estado, ativar, permitir um programa | Firewall do Windows: ver regras, liberar porta só para a rede local, remover as regras do Neovim, ativar |
| **Portas abertas** (`<leader>kp`) | `ss` | `lsof` | `netstat` + `tasklist` |

No Windows, as ações que exigem administrador abrem uma janela do PowerShell elevada. O Windows pede confirmação (UAC) e mostra o resultado.

---

## 19. Preparar servidor, containers, deploy e publicação
Arquivos: `lua/custom/servidores/publicar/` (`init.lua` publicar, `preparar.lua`, `stack.lua`, `oracle.lua`) e `servidores/executar.lua` (prévia + terminal).

**A ideia:**
- **No servidor fica só o essencial:** segurança e Docker.
- **Todo o resto roda em containers:** Postgres, Redis, proxy com HTTPS, Cloudflare Tunnel e as suas apps.
- **Todo script aparece antes numa prévia editável:** `<CR>` executa e `q` cancela.

| Atalho | O que faz |
|---|---|
| `<leader>kb` | **Preparar servidor** |
| `<leader>kx` | **Stack de containers** |
| `<leader>kw` | **Publicar / deploy do projeto atual** |
| `<leader>kv` | **Criar VPS na Oracle Cloud** ([seção 20](#20-oracle-cloud-free-tier)) |

### 19.1 Preparar um servidor novo (`<leader>kb`)
Escolha o servidor. O Neovim inspeciona o servidor (sistema, usuário, sudo, firewall, Docker, se é Oracle Cloud) e mostra os passos com **✓ nos que já estão feitos**. Rode na ordem:

1. **Usuário com sudo + chave SSH:**
   - cria um usuário seu, com sudo sem senha;
   - copia as chaves SSH que você já usa;
   - **testa o login** como esse usuário;
   - pergunta se deve usá-lo daqui para frente.
   - **Diga sim.**
2. **Endurecer SSH:** desliga o login por **senha** e o de **root**.
   - Só deixa rodar se você já entra com um usuário não-root com sudo; assim você nunca fica trancado para fora.
   - No fim, testa uma conexão nova.
3. **Firewall:** escolha **"SSH + 80/443"** se vai ter sites.
   - Usa ufw no Ubuntu/Debian e firewalld no Oracle Linux.
   - No Ubuntu da Oracle, que já vem com iptables, só adiciona as regras.
4. **fail2ban:** bloqueia por 1h quem errar o login SSH 5 vezes.
5. **Docker + Compose:** instala e limita os logs dos containers (10MB × 3).
6. **SSH também na porta 443**, para entrar de redes que só liberam sites, como escolas, empresas e Wi-Fi público.
   - A porta atual continua funcionando e o firewall libera a 443.
   - No fim, testa a entrada pela 443.
   - Se a 443 já tiver um site (HTTPS), o passo explica e não faz nada.

### 19.2 Stack de containers (`<leader>kx`)
Tudo fica em `~/stack` no servidor, com um `compose.yaml` gerado pelo Neovim.

| Item | Detalhe |
|---|---|
| **Bancos de dados** | abre a lista de marcar (tabela abaixo) |
| **Abrir um banco no editor** | abre o túnel SSH, lê a senha no servidor e registra a conexão no `<leader>D` |
| **Proxy/HTTPS** | **Caddy** (HTTPS automático, recomendado) ou **Nginx + certbot**; pergunta na primeira vez que precisa |
| **E-mail** | para os avisos do Let's Encrypt (opcional) |
| **Cloudflare Tunnel** | publica sem abrir portas (pede o token) |
| **▶ Aplicar** | grava as configs e sobe tudo (`docker compose up -d`) |
| **Status / Logs / Ver senhas** | `docker compose ps`, logs ao vivo, conteúdo de `~/stack/.env` |

**Bancos disponíveis.** Nenhum vem marcado. Marcar só grava a escolha neste PC: o banco sobe no próximo **▶ Aplicar** (ou deploy), e o Docker baixa só as imagens dos marcados.

| Banco | Porta | Observação |
|---|---|---|
| Postgres 16 | 5432 | |
| MySQL 8.4 | 3306 | |
| Oracle Free 23ai | 1521 | ≥ 2 GB de RAM; licença grátis da Oracle (2 CPUs, 2 GB de RAM, 12 GB de dados); minutos para subir na 1ª vez |
| SQL Server 2022 | 1433 | ≥ 2 GB de RAM, só x86-64; edição Express (10 GB por banco); marcar é aceitar a licença da Microsoft |
| MongoDB 8 | 27017 | em x86-64 a CPU precisa ter AVX; o Aplicar confere e avisa |
| Cassandra 5 | 9042 | ≥ 2 GB de RAM; sobe com heap de 512 MB e login com senha |
| Redis 7 | 6379 | um só, compartilhado pelas apps |

- **Um container por tipo de banco, um banco por app.** Cada app que usa o MySQL, por exemplo, ganha o seu banco dentro do mesmo container (com o nome da app), então duas apps não disputam tabelas.
- **Desmarcar e aplicar** remove o container; os dados continuam no volume.
- **Remover uma app** não apaga o banco dela: os dados ficam no container do banco até você apagar à mão.
- **Senhas:** uma por banco, geradas no servidor na primeira vez.

**Segurança:** o Docker **ignora o firewall** quando publica portas. Por isso bancos e apps escutam só em `127.0.0.1`, e apenas o proxy expõe 80/443. As senhas ficam só em `~/stack/.env` no servidor.

**Para abrir um banco do servidor no seu PC:** `<leader>kx` → **Abrir um banco no editor** → escolha o banco. O Neovim abre o túnel (porta local = porta do banco + 10000, ex.: 15432), lê a senha e abre a lista do `<leader>D` já com a conexão. A senha fica só na memória desta sessão.
- Precisa do cliente do banco neste PC (`psql`, `mysql`, `mongosh`, `sqlcmd`, `sqlplus`, `redis-cli`): o `:DevCheck` instala (grupo Back-end).
- O Cassandra não tem suporte no `<leader>D`: ele abre o `cqlsh` num terminal, já conectado.
- À mão: `<leader>kt` → novo túnel (a pergunta da porta lista os bancos da stack) e a senha de **Ver senhas**.

### 19.3 Publicar / deploy de um projeto (`<leader>kw`)
Abra qualquer arquivo do projeto e aperte `<leader>kw`.

**Na primeira vez**, ele pergunta:
1. **Nome da app:** vira o nome do container ou serviço.
2. **Servidor.**
3. **Como rodar:**
   - **Container (recomendado):** nada além do Docker no servidor. Se o projeto não tiver `Dockerfile`, ele oferece criar um para Node, Maven, Gradle ou Go (e um `.dockerignore`).
   - **Serviço systemd:** roda direto no servidor. Você informa o comando de início, e o runtime precisa estar instalado lá.
4. **Porta** em que a app escuta. O padrão é detectado: Node 3000, Java/Go 8080.
5. **Bancos que a app usa** (só em container): lista de marcar, já sugerida pelo `compose.yaml` do projeto. Banco que ainda não estava na stack do servidor é ligado sozinho. Site só de arquivos não pergunta.
6. **Como publicar:** uma das 5 formas abaixo.
7. **Fazer o primeiro deploy agora?**

**O deploy:**
1. **Envia o código** para `~/apps/<nome>`, sem `.git`, `node_modules`, `target`, `build`, `dist` e `.env`.
   - **Linux/macOS:** com `rsync`, que envia só o que mudou.
   - **Windows** (ou sem rsync): com `tar` + `ssh`. O que você apagou localmente também some do servidor, e o `.env` de produção é preservado.
2. No servidor, **atualiza o stack**, **reconstrói e reinicia** a app, e libera as portas no firewall.
3. No fim avisa: **"No ar: https://…"**.

**Nas próximas vezes**, `<leader>kw` abre o menu da app:
- **▶ Deploy agora**;
- **Logs ao vivo**;
- **Abrir no navegador**;
- **Mudar forma de publicar**;
- **Editar `.env` de produção**: fica no servidor, e o deploy nunca sobrescreve;
- **Remover**: só da lista, desligando no servidor, ou desligando e apagando os arquivos (o mesmo que `d` no Painel, [seção 18.0](#180-painel-leaderks--o-que-existe-e-o-que-está-no-ar)).

**Variáveis que a app recebe sozinha:** `PORT` e as dos bancos que ela marcou. O banco de cada app tem o nome dela (`minha-loja` → `minha_loja`).

| Banco marcado | Variáveis |
|---|---|
| Postgres | `DATABASE_URL` (`postgresql://app:senha@postgres:5432/minha_loja`) |
| MySQL | `DATABASE_URL` e `MYSQL_URL` (`mysql://…@mysql:3306/minha_loja`) |
| Oracle | `DATABASE_URL` e `ORACLE_URL` (`oracle://minha_loja:senha@oracle:1521/FREEPDB1`; no Oracle cada app é um usuário) |
| SQL Server | `DATABASE_URL` e `MSSQL_URL` (`sqlserver://app:senha@sqlserver:1433?database=minha_loja`) |
| MongoDB | `MONGODB_URL` (`mongodb://app:senha@mongodb:27017/minha_loja?authSource=admin`) |
| Cassandra | `CASSANDRA_HOSTS`, `CASSANDRA_PORT`, `CASSANDRA_DC`, `CASSANDRA_KEYSPACE`, `CASSANDRA_USER`, `CASSANDRA_PASSWORD` |
| Redis | `REDIS_URL` |

- Com um banco relacional marcado, a app recebe também `SPRING_DATASOURCE_URL/USERNAME/PASSWORD` (Spring) e `DB_CONNECTION`, `DB_HOST`, `DB_PORT`, `DB_DATABASE`, `DB_USERNAME`, `DB_PASSWORD` (Laravel).
- `DATABASE_URL` é uma variável só. Se a app marcar mais de um relacional, ela aponta para o primeiro nesta ordem: Postgres, MySQL, Oracle, SQL Server.
- **Trocar depois:** `<leader>kw` → **Bancos desta app**. Vale no próximo deploy.
- **Deploys feitos antes desta escolha existir** continuam como eram: recebem as variáveis de todos os bancos ligados e usam o banco compartilhado `app`. Ao escolher os bancos, a app passa para um banco próprio, que começa vazio; os dados antigos ficam no banco `app`.

> **Importante:** a app precisa escutar em **`0.0.0.0`** (não só `localhost`) na porta configurada, ou ler a variável `PORT`. Os templates já fazem isso.

### 19.4 As 5 formas de publicar

#### 1) Domínio próprio + HTTPS
**Para:** sites e APIs de verdade (`api.meusite.com.br`).
1. No painel do domínio (Registro.br, Cloudflare…), crie um registro **A**: nome `api` (ou `@`), valor = **IP do servidor**. Na Cloudflare, deixe a nuvem **cinza** (DNS only) pelo menos na primeira vez.
2. `<leader>kw` → **Domínio próprio + HTTPS** → digite o domínio.
3. Na primeira vez, escolha o proxy (Caddy ou Nginx) e o e-mail.
4. Faça o deploy e acesse `https://api.meusite.com.br`.

**Se o DNS ainda não aponta para o servidor:** aparece uma explicação com o registro exato a criar. O certificado sai assim que o DNS responder.
- **Caddy:** tenta de novo sozinho.
- **Nginx:** rode **Aplicar** de novo.

#### 2) sslip.io — HTTPS sem ter domínio
**Para:** mostrar hoje, portfólio, testes.
- O endereço `app.203-0-113-5.sslip.io` sempre aponta para `203.0.113.5`, sem cadastro.
- `<leader>kw` → **Sem domínio, com HTTPS** → deploy.
- O campo *host* do servidor precisa ser o **IP**.
- O endereço muda se o IP mudar; para produção, prefira domínio.

#### 3) Cloudflare Tunnel — sem abrir portas
**Para:** máxima segurança. Nenhuma porta aberta no servidor, e nada de mexer na Security List da Oracle.

**Precisa de:** conta Cloudflare e um domínio gerenciado por ela.
1. https://one.dash.cloudflare.com → **Networks → Tunnels → Create a tunnel** → **Cloudflared** → dê um nome.
2. Copie o **token** (o texto depois de `--token`).
3. `<leader>kw` → **Cloudflare Tunnel** → cole o token. Ele vai só para `~/stack/.env` no servidor.
4. Faça o deploy.
5. No painel do túnel → **Public Hostname → Add**: escolha o subdomínio e, em *Service*, `HTTP` → `localhost:<porta da app>`.

Um túnel serve várias apps (um hostname por porta). Para trocar o token: `<leader>kx` → desmarque e marque **Cloudflare Tunnel**.

#### 4) IP:porta — teste rápido, sem HTTPS
1. `<leader>kw` → **IP:porta** → porta pública (ex: 9000) → deploy.
2. Acesse `http://IP:9000`.
3. **Na Oracle**, abra essa porta também ([seção 20](#20-oracle-cloud-free-tier)).

Antes de enviar o código, o deploy entra no servidor com a sua chave. Se não conseguir, ele diz o motivo (SSH desligado, chave não autorizada, `root` proibido) e oferece **Corrigir IP/porta/usuário**. Servidores com `PermitRootLogin no` (Ubuntu e os preparados pelo Neovim) não aceitam `root`: cadastre o seu usuário.

A porta pública não pode ser a do SSH, nem a de outra app do mesmo servidor, nem 80/443 quando o proxy já as usa. Em app **systemd**, a porta pública é a da própria app, que precisa escutar em `0.0.0.0`.

Num site só com `index.html` (sem `.git`), abra o `index.html` antes do `<leader>kw`: a pasta do projeto é a desse arquivo.

Sem HTTPS, senhas e cookies trafegam abertos. Use só para testar.

#### 5) Privado — só você acessa
1. `<leader>kw` → **Privado** → deploy. A app fica só em `127.0.0.1` do servidor.
2. `<leader>kt` → novo túnel para a porta da app.
3. Acesse `http://localhost:<porta>` no seu PC enquanto o túnel estiver ligado.

**Qual escolher:**

| Situação | Forma |
|---|---|
| Produção com domínio | 1 (ou 3 para zero portas abertas) |
| Mostrar hoje, sem domínio | 2 |
| Mais segurança / não mexer em portas | 3 |
| Só ver se sobe | 4 |
| Painel interno, banco, desenvolvimento | 5 |

Cada app do mesmo servidor pode usar uma forma diferente.

---

## 20. Oracle Cloud (Free Tier)

**Dois firewalls:** a Oracle tem um firewall **fora** da VPS (a *Security List*). Mesmo com o firewall do servidor liberado, as portas 80/443 (ou outra) precisam ser abertas **lá também**.

### 20.1 Com o `oci` CLI (automático)
Se o `oci` estiver instalado **e** configurado, o Neovim faz tudo pelo terminal, sempre mostrando o comando antes.

**Instalar:** `:DevCheck` → *Servidores e rede* → **oci**, ou:
- Linux: o instalador oficial;
- macOS: `brew install oci-cli`;
- Windows: `winget install -e --id Oracle.OCI-CLI`.

**Configurar (uma vez):**
1. Rode `oci setup config`.
2. Informe o **OCID do usuário** e o **da tenancy**: painel → ícone de perfil → *My profile* / *Tenancy*.
3. Informe a região (ex: `sa-saopaulo-1`) e deixe ele gerar a chave de API.
4. Painel → *My profile* → **API keys → Add API key** → cole o conteúdo de `~/.oci/oci_api_key_public.pem`.
5. Teste com `oci iam region list`.

**Criar VPS (`<leader>kv`):**
1. Escolha nome e **shape**:
   - **A1.Flex ARM:** grátis até 4 núcleos e 24GB no total;
   - **E2.1.Micro:** AMD, 1GB.
2. Escolha o sistema: Ubuntu 24.04/22.04 (usuário `ubuntu`) ou Oracle Linux 9 (`opc`).
3. Escolha a subnet pública, o Availability Domain e a sua chave SSH.
4. Ele cria a VPS, espera ficar pronta, **salva o servidor na lista** e oferece abrir 80/443.
5. Aguarde ~1 minuto até o SSH aceitar conexões e rode **Preparar servidor** (`<leader>kb`).

**Abrir portas:** menu do servidor → **Oracle Cloud: abrir portas**. Ele adiciona as regras na Security List e mantém as que já existem.

### 20.2 Sem o CLI (painel)
Se o `oci` não estiver pronto, `<leader>kv` e **Oracle Cloud: abrir portas** mostram **o passo a passo do painel**: onde clicar, o que escolher e qual chave colar. Depois de criar a VPS pelo painel, cadastre-a em `<leader>kr` → **+ Adicionar servidor**.

**Problemas comuns na Oracle:**
- **"Out of host capacity"** (comum no A1 grátis): tente outro Availability Domain, menos OCPUs, ou mais tarde.
- **"Nenhuma subnet pública":** crie uma vez em *Networking → Virtual cloud networks → Start VCN Wizard → Create VCN with Internet Connectivity*.
- **Imagens da Oracle:** a VPS é **ARM** no A1. Postgres, Redis, Caddy e Nginx têm versão ARM, e as apps são construídas no próprio servidor, então funcionam.

---

## 21. DevCheck: dependências fora do Neovim
Arquivo: `lua/custom/devcheck.lua`. Comando: `:DevCheck` (ou `d` na tela inicial).

Mostra, por grupo, cada ferramenta que a config usa: se está instalada, para que serve e como instalar.

| Sistema | Instala com | O que não tem pacote |
|---|---|---|
| Linux | apt, dnf, pacman, zypper, apk, xbps (com sudo; direto quando é root) | instaladores sem sudo em `~/.local/bin` (ex.: sqlplus pelo Oracle Instant Client) |
| macOS | Homebrew (fórmulas e casks) | instaladores na pasta `bin` do Homebrew (esp, cqlsh, frida, sqlplus) e o `xcode-select --install` (compiladores) |
| Windows | winget (script PowerShell) | instaladores sem administrador em `%LOCALAPPDATA%\nvim-tools` (Maven, Gradle, Composer, redis-cli, CFR, jadx, Ghidra, wabt, PlatformIO, cqlsh, Frida, sqlplus; xxd e file do Git), com atalhos `.cmd` em `nvim-tools\bin`, que entra no PATH do usuário |

Nenhuma ferramenta obrigatória fica com "instale manualmente" em nenhum dos três (um teste confere). `ss`, `ip`, `ufw` e o grupo `dialout` são do Linux; macOS e Windows usam o equivalente deles. **valgrind, strace, ltrace e GEF** só existem no Linux: no macOS e no Windows aparecem como `lab:docker` e rodam no **laboratório Linux** do `<leader>B` (container; o DevCheck instala o Docker).

**Tolerante a diferenças e a falhas:**
- **Nomes que mudam entre distros e versões:** um pacote pode ter alternativas (`openjdk-21-jdk|openjdk-25-jdk|default-jdk`, `libaio1t64|libaio1`, `PHP.PHP.8.4|PHP.PHP.8.3`). No Linux o script confere se o nome existe antes de instalar. Se nenhum existir, avisa e mostra os **nomes parecidos** daquela distro (`!! java: não existe o pacote … — parecidos: …`).
- **Um pacote que falha não derruba o grupo:** tenta tudo de uma vez; se o gerenciador recusar, instala um por vez. Cada instalador próprio roda isolado. No fim sai a lista do que falhou; o resto fica instalado.
- **Programa fora do PATH:** procura também em `~/.local/bin`, `/usr/sbin` (onde ficam `ufw` e `ss` no Debian), `~/.cargo/bin`, Homebrew, `WinGet\Links`, `Git\usr\bin`, `nvim-tools\bin`. O achado aparece com `!` e a pasta que falta no PATH do terminal. O Neovim acrescenta essas pastas ao próprio PATH ao abrir (`lua/custom/base/os.lua`, `extend_path`), então os atalhos da config acham o programa mesmo assim.
- **Cabeçalhos de biblioteca** também pelo `pkg-config` (quando a distro guarda em outra pasta).
- **Últimas versões no GitHub** sem depender da API (limite de 60 pedidos por hora): se ela recusar, usa o redirecionamento da página de releases.
- **Depois de instalar**, o DevCheck recarrega o PATH (no Windows, o do registro) e mostra a lista de novo.
- `--so cfr,jadx` instala só essas (mesmo opcionais); útil para testar ou para refazer uma que falhou.

**Teclas na tela:**

| Tecla | Ação |
|---|---|
| `i` | Instalar o que falta (abre um terminal; no Linux o sudo pede a senha, no Windows o winget pode pedir confirmação) |
| `y` | Copiar o comando de instalação da linha |
| `Y` | Copiar o comando que instala tudo |
| `q` | Fechar |

**Opcionais (○):** ferramenta pesada ou de uso raro (Ghidra, jadx, wabt, Frida) aparece com `○`, não conta como faltando e fica fora do `i` e do `Y`. Para instalar: `nvim -l ~/.config/nvim/lua/custom/devcheck.lua --opcionais` (pergunta grupo a grupo), ou copie o comando da linha com `y`.

**Grupos:**

| Grupo | Ferramentas |
|---|---|
| **Essencial (Neovim / LazyVim)** | git, curl, unzip, tar, gzip, gcc/make (WinLibs no Windows), node, npm, python3, python3-venv, clipboard (xclip/wl-copy · pbcopy · win32yank), rg, fd, lazygit, Nerd Font |
| **C++** | g++, cmake, ninja, gdb, valgrind |
| **Gráficos (raylib, OpenGL, Vulkan)** | bibliotecas de desenvolvimento que os templates gráficos usam: GLFW + OpenGL e X11 (só Linux), Vulkan (cabeçalhos e loader; MoltenVK no macOS, Vulkan SDK no Windows), camada de validação, glslc, vulkaninfo. raylib, raygui, glad e glm o CMake de cada template baixa |
| **Java / Spring Boot** | java, mvn, gradle |
| **Web (front-end)** | Chromium/Chrome e Firefox (debug no navegador) |
| **Back-end** | php, composer, go, psql, mysql, sqlite3, redis-cli, mongosh, sqlcmd, cqlsh, sqlplus |
| **Ciência e linguagens novas** | make, cairo de desenvolvimento (para o Manim; Linux/macOS), julia (juliaup), Rscript, cargo (rustup), zig, nasm. As bibliotecas Python (scikit-learn, PyTorch, Manim…) cada template instala no próprio `.venv` |
| **Engenharia reversa (`<leader>B`)** | binutils (objdump, readelf, nm, strings), file, xxd, strace e ltrace (só Linux), radare2, patchelf, cfr, gef (só Linux). Opcionais: ghidra, jadx, wabt, frida |
| **Cloud native** | docker/podman, kubectl, k9s, helm, tofu, lazydocker, aws, gcloud |
| **Servidores e rede** | ss, ip, ufw (só Linux), ssh, rsync (Linux/macOS), oci, cloudflared (links temporários), **GitHub SSH** (avisa se a porta 22 está bloqueada; veja 1.6) |

**Para acrescentar uma ferramenta**, adicione em `M.groups`:
- `bin` e `why` (`bin` pode ser lista: qualquer um serve, ex. `{ "redis-cli", "valkey-cli" }`);
- `pkg` (Linux; tabela por gerenciador quando o nome muda), `brew` (macOS; `"cask:nome"` para apps; `false` = não tem) e `winget` (ID do winget). Em todos, `"a|b"` = alternativas;
- `script` (instalador sem sudo, Linux), `needs` (pacotes do sistema que o `script` precisa), `sh_mac` (bash, macOS) e `ps` (PowerShell, Windows; laço com `$n`, nunca `$b`: o PowerShell não diferencia `$b` de `$B`);
- `manual` (instrução por sistema), só quando nada disso existir;
- `only` (sistemas em que aparece), `lab = true` (só Linux: nos outros, pelo laboratório);
- `optional = true` (pesada ou de uso raro: só com `--opcionais`).

### 21.1 Espaço em disco (`:Espaco`)
Mostra quanto cada parte do ambiente ocupa, do maior para o menor, e deixa remover item a item. **Nada é apagado sem confirmar.**

| Grupo | O que lista | `d` remove | `u` atualiza |
|---|---|---|---|
| **Ferramentas do Neovim (Mason)** | cada LSP, linter, formatador e depurador | desinstala o pacote | instala a versão mais nova |
| **Caches** | npm, pnpm, yarn, pip, uv, Go, Cargo, Maven, Gradle, PlatformIO, Julia e o cache do Neovim | apaga a pasta (a ferramenta baixa de novo quando precisar) | |
| **Docker: imagens** | cada imagem; `●` = em uso por um container | `docker rmi` (nunca força: imagem em uso não sai) | `docker pull` |
| **Docker: cache de build** | camadas de builds antigos | `docker builder prune` | |
| **Docker: volumes** | cada volume; `●` = em uso | apaga o volume (são **dados**: a pergunta avisa que não tem volta) | |

- **`↻` ao lado de um pacote do Mason:** um extra do LazyVim pede aquele pacote, então ele volta sozinho ao abrir o Neovim. Para não voltar, desligue o extra em `:LazyExtras` e remova depois.
- **`m`** abre o `:Mason` (instalar) e **`D`** o `:DevCheck`. O que o DevCheck instala pelo gerenciador do sistema (apt, brew, winget) sai pelo próprio gerenciador.
- **Cópias repetidas no Mason:** `eslint-lsp`, `css-lsp`, `json-lsp` e `html-lsp` trazem cada um a mesma cópia do pacote npm `vscode-langservers-extracted` (~95 MB). Depois que o Mason instala ou atualiza um deles, os arquivos iguais viram **hardlink** em segundo plano (`lua/custom/base/repetidos.lua`): continuam em cada pasta, mas ocupam o disco uma vez só (~280 MB a menos). Funciona igual no Linux, macOS e Windows; avisa quando junta. Aqui, o primeiro dos quatro mostra os ~95 MB e os outros, só o que é deles (no Windows, que soma arquivo por arquivo, os quatro aparecem com o tamanho cheio). À mão: `nvim -l ~/.config/nvim/lua/custom/base/repetidos.lua <pasta-referência> <pasta>…`.
- **As imagens dos bancos de dados não precisam ficar neste PC.** A stack do servidor (`<leader>kx`) baixa as dela no servidor. Aqui elas só servem para o `docker compose up` de um projeto que use aquele banco, e o Docker baixa de novo na hora.

---

## 22. Desempenho
Tempos desta máquina (2 núcleos), medidos pelo lazy.nvim: tempo até a tela aparecer, mais a "travada" que vinha logo depois (carga do VeryLazy):

| Abrir | Antes | Agora |
|---|---|---|
| `nvim` vazio | ~125ms | ~120ms |
| arquivo `.cpp` | ~1.2s + 0.4–0.9s travado logo depois | ~0.87s + ~0.07s |
| arquivo `.tsx` | ~0.84s + 0.5–0.7s travado | ~0.83s + ~0.15s |
| arquivo `.css` | ~0.40s + ~0.16s | ~0.39s + ~0.09s |

**O que foi feito:**
- **Consultas do tree-sitter compiladas só no primeiro uso.** O LazyVim compilava indentação, dobras e textobjects só para saber se existiam, o que travava ~0.5s depois de abrir C++/TSX (`lua/custom/base/setup.lua`).
- **Consultas mais leves:** cores de C++ sem os padrões `a::b::c()` aninhados, e injeções enxutas para C++ e JS/TS (`ts/*.scm`).
- **Todos os plugins próprios são lazy:** carregam por atalho, comando ou tipo de arquivo, e os módulos de `lua/custom/` só são lidos quando usados.
- **Nada de chamadas bloqueantes:** comandos externos rodam em segundo plano, e a busca tem limite de tempo.
- **autotag** só em HTML/JSX; **linguagens condicionais** ([seção 5](#5-linguagens-o-que-liga-sozinho)); verificação de atualização dos plugins 1× por dia.
- **Neovim extraído do AppImage** ([seção 1.1](#11-neovim)).

**Como medir:**
- `:Lazy profile`: tempo de cada plugin.
- `nvim --startuptime /tmp/st.log arquivo.cpp` e depois `sort -k2 -rn /tmp/st.log | head`.
- A tela inicial mostra o total ("Neovim carregou X plugins em Y ms").

---

## 23. Arquivos de dados (fora do git)
Nada disto vai para o GitHub:

| Arquivo | Conteúdo |
|---|---|
| `~/.local/share/nvim/servers.json` | servidores, checagens, túneis, deploys e stacks (tem IPs, por isso **fica fora do repositório**) |
| `~/.local/state/nvim/cmake.json` | tipo de build, kit, preset, alvo e argumentos por projeto CMake |
| `~/.local/state/nvim/projetos.json` | argumentos, arquivo de entrada e classe principal (Maven) por projeto ou arquivo, do painel `<leader>r` |
| `~/.local/share/nvim/lazy/` | plugins baixados |
| `~/.local/share/nvim/mason/` | LSPs e ferramentas do Mason |
| No servidor: `~/stack/.env` | senhas do Postgres/Redis e token do Cloudflare |
| No servidor: `~/apps/<app>/.env` | variáveis de produção de cada app |

O `servers.json` tem **uma entrada por linha** e pode ser editado à mão: `:Servers editar`. Para levar para outra máquina: `:Servers exportar` / `:Servers importar` ([seção 1.6](#16-portabilidade-levar-para-outra-máquina-ou-compartilhar)).

O `lazy-lock.json` (no git) guarda as versões exatas dos plugins. `:Lazy restore` volta para elas.

---

## 24. Como desfazer ou mudar cada personalização

| Quero… | Onde |
|---|---|
| Reativar um plugin desligado | apagar a linha em `lua/plugins/disable.lua` |
| Voltar as cores completas do C++ | apagar a chamada `slim_cpp_highlights()` em `lua/custom/base/setup.lua` |
| Voltar as consultas do tree-sitter originais | apagar o bloco "Tree-sitter: queries de injeção enxutas" em `setup.lua` |
| Voltar a checagem de consultas do LazyVim | apagar o bloco "existe a query X? sem compilar" em `setup.lua` |
| Fundo sólido no tema | `transparent = false` em `lua/plugins/ui.lua` |
| Voltar o which-key padrão | apagar o bloco `folke/which-key.nvim` em `ui.lua` |
| Rótulo original de um atalho no which-key | apagar a linha dele em `lua/custom/interface/wk_labels.lua` |
| Voltar a tela inicial do LazyVim | apagar o bloco do dashboard (`folke/snacks.nvim`) em `ui.lua` |
| Mudar uma seção da tela inicial | a função dele (`M.project`, `M.machine`…) em `lua/custom/interface/dashboard.lua` |
| Tirar LSPs/CMake da barra | bloco `lualine` em `ui.lua` |
| Contador de busca no canto (padrão do noice) | apagar `lua/plugins/noice.lua` e a linha `require("custom.interface.searchcount").setup()` em `setup.lua` |
| Religar o luarocks do lazy | apagar `rocks = { enabled = false }` em `lua/config/lazy.lua` |
| Núcleos do clangd/CMake | `lua/custom/base/cores.lua` |
| Autor/e-mail dos templates | criar `lua/uteis.lua` com `return { author = "...", email = "..." }` |

---

## 25. Solução de problemas

| Sintoma | O que fazer |
|---|---|
| Ícones viram quadrados | instale uma Nerd Font (`:DevCheck`) e selecione no terminal |
| Um LSP não sobe | `:LspInfo` / `:Mason` (instalado?), `:checkhealth vim.lsp`; linguagens condicionais precisam do programa no PATH |
| C++ sem autocompletar certo | falta o `compile_commands.json`: `<leader>mg` (CMake) |
| `<leader>m` não aparece | `cmake` não está instalado |
| Os atalhos param de responder depois de rodar um programa | o terminal está com o teclado porque o programa ainda roda (espera entrada?). `Esc` `Esc` sai do terminal; ao terminar, o foco volta sozinho |
| CMake: "The current CMakeCache.txt directory … is different" | o projeto foi copiado ou movido: aceite apagar a pasta de build quando o `<leader>mr` perguntar, ou use `<leader>mG` |
| Maven: "Source option 5 is no longer supported" | o `pom.xml` não fixa o `maven-compiler-plugin` e o Maven 3.8 usa o 3.1, que ignora o `release`. Adicione o plugin na versão 3.13.0 (o template já traz) |
| Java: "Unresolved compilation problem" ao rodar | um `.class` com erro, gerado pelo jdtls, ficou em `target/classes`. O painel apaga esses arquivos antes de compilar; se rodou por fora, use `mvn clean compile` |
| Maven: "The parameters 'mainClass' … are missing" | rodou por fora do painel. O `<leader>rr` acha a classe com `main()` sozinho (ou defina `exec.mainClass` no `pom.xml`) |
| `<leader>j` não aparece | só em arquivos `.java`, e com `java` instalado |
| Clipboard não copia para o sistema | Linux: `xclip`/`wl-clipboard` · Windows: `win32yank` (DevCheck, grupo Essencial) · macOS já funciona |
| Telas de servidor dizem "sem acesso SSH não interativo" | falta chave: menu do servidor → **Copiar minha chave SSH** |
| Deploy: "é preciso rsync ou tar" | instale um deles (`:DevCheck`); no Windows 10/11 o `tar` já vem. No servidor, o **Preparar servidor → Docker** instala o rsync |
| **Windows:** "a execução de scripts foi desabilitada" | a config roda o PowerShell com `-ExecutionPolicy Bypass` só para os scripts dela; se o seu terminal bloquear, rode `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` |
| **Windows:** instalou pelo DevCheck e o programa "não existe" | o winget atualiza o PATH só para terminais novos: feche e abra o terminal (e o Neovim) |
| **Windows:** ação de firewall/SSH não fez nada | a janela de administrador precisa ser aceita no aviso do UAC |
| **macOS:** `gcc`/`g++` não encontrados | `xcode-select --install` (traz clang/clang++, que a config usa igual) |
| **macOS:** Chrome/Firefox não encontrados para o debug | instale em `/Applications` (DevCheck → Web); a config procura lá |
| Site não abre depois do deploy | portas 80/443 na **Security List** (Oracle)? DNS aponta para o IP? a app escuta em `0.0.0.0` e na porta certa? veja **Logs ao vivo** |
| HTTPS não sai (Nginx) | confira o DNS e rode **Aplicar** de novo em `<leader>kx` |
| Plugins quebrados após atualizar | `:Lazy restore` (volta ao `lazy-lock.json`) |
| Algo estranho em geral | `:checkhealth`, `:messages`, `<leader>n` (histórico de notificações) |

---

## 26. Mapa de pastas do repositório

O mapa completo, no formato "quero mexer em X → arquivo Y", e as convenções para código novo estão em **[ARQUITETURA.md](ARQUITETURA.md)**. Resumo:

```text
~/.config/nvim
├── init.lua                     só chama lua/config/lazy.lua
├── lazyvim.json / lazy-lock.json  extras do LazyVim / versões exatas dos plugins
├── ARQUITETURA.md               onde fica cada coisa + convenções
├── guias/                      guias "como fazer" por objetivo (:Guias, <leader>Ug)
├── lua/
│   ├── config/                  lazy.lua (bootstrap), options.lua (chama custom/base/setup.lua)
│   ├── plugins/                 QUAIS plugins e QUAIS atalhos (um arquivo por área)
│   │   ├── ui.lua  editor.lua  disable.lua  noice.lua  refactor.lua  ai.lua
│   │   ├── codigo.lua           <leader>r (painel), GoogleTest, clangd   cmake.lua   CMake   esp.lua   Placas
│   │   ├── java.lua             Java/Spring                        cloud.lua   Kubernetes/Docker
│   │   ├── servidores.lua       <leader>k*                         web.lua     live server, emmet, HTTP
│   │   └── projetos.lua         templates, snippets, úteis
│   └── custom/                  a LÓGICA (carregada só quando usada)
│       ├── base/                os (Linux/macOS/Windows), ui (perguntas/avisos), lista (telas), setup, cores
│       ├── interface/           dashboard, wk_labels, searchcount, tabelas, links, guias
│       ├── codigo/              painel (tela do <leader>r), runner, cmake, esp, cpp, ai
│       ├── projetos/            templates, snippets, uteis
│       ├── web/                 liveserver, browser, requests
│       ├── devcheck.lua         dependências do sistema (script avulso)
│       └── servidores/          ACESSO REMOTO
│           ├── init.lua  dados  ssh  executar  rede  monitor  tuneis  servicos  remotos  painel
│           ├── este_pc/         outros aparelhos entrando neste PC (SSH, chaves)
│           ├── seguranca/       o que este PC expõe, prazos, vigia
│           ├── compartilhar/    pasta/app deste PC por IP:porta ou link
│           └── publicar/        preparar servidor, containers, deploy, Oracle
├── templates/<categoria>/       templates de arquivo e de projeto (.tree)
├── snippets/<filetype>.json     snippets (formato VS Code)
├── ts/                          consultas enxutas do tree-sitter (desempenho)
├── tests/                       run.lua + um arquivo por área; vps.sh = servidor de teste
├── .github/workflows/           CI: Linux, macOS e Windows
└── queries/go/                  consulta para o print-debug da refatoração em Go
```

---

## 27. Cola de atalhos

Os atalhos padrão do LazyVim continuam valendo: `<leader>ff` arquivos, `<leader>/` grep, `<leader>e` explorador, `<leader>gg` lazygit, `gd` definição, `K` documentação, `<leader>ca` ações de código, `<leader>cr` renomear, `<leader>cf` formatar, `]d`/`[d` diagnósticos, `<leader>db` breakpoint, `<leader>dc` iniciar debug. Lista completa: https://www.lazyvim.org/keymaps

| Atalho | Ação |
|---|---|
| **Executar** | |
| `<leader>rr` `rb` `rt` `rT` | executar · compilar · testar projeto · testar arquivo |
| `<leader>rf` `ri` `rx` `rX` `rd` | só o arquivo · com entrada · sanitizers · TSan · depurar |
| `<leader>rs` `rc` `rl` | tarefas · comando livre · repetir |
| `<leader>ra` `rI` `re` `rm` | argumentos · arquivo de entrada · erros · classe (Maven) — `<leader>r` sozinho mostra o painel |
| `<leader>rP` `rA` | C/C++ avulso: perfil de compilação · ver o assembly gerado |
| **Engenharia reversa** | |
| `<leader>B` + `i` `d` `D` `c` `s` `x` | resumo e proteções · desmontar função · desmontar tudo · descompilar · strings · hex |
| `<leader>B` + `y` `S` `b` `p` `o` | símbolos · seções · bibliotecas · patchelf · trocar o arquivo |
| `<leader>B` + `g` `t` `l` `P` | iniciar no gdb · com strace · com ltrace · processos rodando |
| **CMake** | |
| `<leader>mg` `mG` `mb` `mr` `md` `mt` | configurar · do zero · compilar · executar · depurar · testes |
| `<leader>ms` `mB` `mk` `mp` `ma` `mC` `mi` | alvo · tipo · kit · preset · argumentos · limpar · info |
| **Placas (ESP32, Arduino…)** | |
| `<leader>En` `Ei` `EN` `Eb` `Eu` `Em` `Eg` | novo · importar `.ino` · renomear · compilar · gravar · monitor · gravar+monitor |
| `<leader>Ee` `Ea` `Eo` `El` `Ef` `Es` `Et` | placa do projeto · acrescentar placa · porta · bibliotecas · gravar `data/` · tamanho · testes |
| `<leader>Ex` `EX` `EU` `Ep` `EP` `Ec` | limpar · apagar flash · atualizar · portas · placas · clangd |
| **Código** | |
| `<leader>ci` `ch` `cH` `cT` `cI` `cX` `cM` | C++: implementar · .h/.cpp · split · tipos · info · AST · memória |
| `<leader>cx` + `f F v i I s p e l c` | refatorar (ver [seção 12](#12-refatoração--leadercx)) |
| `<leader>cs` | símbolos (LSP) |
| **Java** | |
| `<leader>jo jv jc jm jg jt jn jp jb ju jr jW jB je` | ver [seção 9](#9-java-e-spring--leaderj) |
| **Web / HTTP** | |
| `<leader>Ws` `Wo` `Wn` `Wi` | live server · abrir · scripts npm · npm install |
| `<leader>Ro` `Ra` | coleção .http · gerar das rotas |
| **IA** | |
| `<leader>ae` `aR` `aT` `aD` `ax` `ap` `am` `aq` | explicar · revisar · testes · documentar · corrigir · pedido · modelo · fechar diffs |
| `<leader>aL` | aprender um assunto do zero (curso com o Claude como professor) |
| **Templates / Snippets / Úteis** | |
| `<leader>Tn` `Ta` `Te` `To` | novo · aplicar · exportar · pasta |
| `<leader>Ts` `Tl` `TS` | novo snippet · listar · pasta |
| `<leader>Ux` `Uv` `Ucz` `Ucg` `Ud` `Ue` | comando · dependência · zip · tar.gz · descompactar · enviar |
| **Diagnósticos / busca** | |
| `<leader>xx` `xX` `sr` | diagnósticos buffer · projeto · buscar e substituir |
| **Cloud** | |
| `<leader>kk` `kK` `ka` `kd` `kc` `kD` | k9s · kubectl.nvim · apply · delete · contexto · lazydocker |
| **Servidores** | |
| `<leader>ks` | **Painel**: servidores, containers, apps publicadas, rede local |
| `<leader>kp` `kn` `kr` `km` `kt` `kS` `kf` | portas · rede · SSH · checagens · túneis · serviços · firewall |
| `<leader>kb` `kx` `kw` `kv` | preparar servidor · stack · publicar/deploy · VPS Oracle |
| `<leader>ko` `ke` `kz` `kh` `kA` | executar comando · compartilhar pasta/app · segurança · SSH deste PC · chaves autorizadas |

**Comandos:**
- `:Template`, `:TemplateApply`, `:TemplateExport [pasta]`
- `:SnippetNew`, `:Snippets`
- `:DevCheck`
- `:Projeto` (o mesmo painel do `<leader>r`)
- `:Aprender [assunto]` (curso do zero, `<leader>aL`)
- `:Esp [novo|importar|renomear|build|upload|monitor|up|ambiente|placa|porta|lib|fs|tamanho|teste|limpar|apagar|atualizar|portas|placas|clangd]`
- `:Requests`, `:RequestsFromRoutes`
- `:LiveServer`, `:LiveServerOpen`
- `:Servers [painel|portas|rede|remoto|checks|tuneis|servicos|docker|firewall|preparar|deploy|stack|vps|monitor|editar|exportar|importar|ocultos|seguranca|compartilhar|ssh-local|chaves]`
- `:Kubectl`, `:Kubectx`, `:Kubens`

---

## 28. Testes e CI
**Arquivos:** `tests/run.lua` (roda tudo), `tests/<área>.lua` (um por área, na mesma divisão de `lua/custom/`), `tests/helpers.lua` e `.github/workflows/portabilidade.yml`.

**Rodar os testes na sua máquina** (qualquer sistema, sem plugins):
```bash
nvim --headless -u NONE -l tests/run.lua              # tudo
nvim --headless -u NONE -l tests/run.lua servidores   # só uma área
```
O fim mostra `N ok, 0 falha(s) · <sistema>`. Com falha, o comando sai com erro (código 1).

**O que é testado** (no sistema de verdade, não simulado):
- **Módulos e referências:** todos os de `lua/custom/` carregam, e todo `require`/atalho aponta para um arquivo e uma função que existem. Isso pega nome antigo esquecido ao mover arquivos.
- **Erros simples de quem usa:** cada ferramenta é rodada com as respostas que uma pessoa daria, inclusive erradas:
  - `Esc` no meio;
  - campo vazio;
  - porta "abc" ou 70000;
  - endereço com espaço;
  - nome repetido;
  - pasta que não existe;
  - arquivo que já existe.

  O esperado é explicar e perguntar de novo, sem salvar nada pela metade nem sobrescrever sem perguntar.
- **Leitura de portas:** com saídas gravadas de `ss` (Linux), `lsof` (macOS) e `netstat` em português (Windows), e com uma porta aberta de verdade.
- **Sistema local:** código aleatório, interfaces de rede, idade de processos, shell (`sh`/`cmd`), scripts (`bash`/PowerShell), status do SSH deste PC, `bash -n` nos scripts de ligar/desligar o SSH.
- **Receber chave SSH por curl:** código errado → 404, chave quebrada → 400 com o motivo, chave boa → confirmada.
- **Compartilhar pasta:** o servidor é atacado com `..`, `%2e%2e`, `..\`, `C:\`, `.env`, `.git` e links simbólicos para fora; todos precisam dar 404.
- **Geração:** templates de projeto, stack de containers (compose + Caddy), compilar e rodar um `.c`, configurar com `cmake` o projeto do template.
- **Painel do projeto e compilação:** erros de gcc/clang, linker, CMake, Maven, Kotlin e Go viram itens da quickfix com arquivo e linha (erro repetido conta uma vez); terminal único; Maven acha a classe com `main()` e apaga `.class` com erro do jdtls; argumentos e entrada no jeito de cada ferramenta; nenhuma linha do painel passa da caixa; toda letra dos atalhos antigos `<leader>r*` existe no painel.
- **Engenharia reversa:** tipo do arquivo pelos bytes; proteções lidas de um programa compilado na hora com e sem elas; strings, símbolos e desmontagem de verdade; editor hex com ida e volta e `.bak`; mapa e memória de um processo filho; regras do `ptrace_scope`; descompilador certo para cada tipo; nenhuma linha do painel passa da caixa.
- **Windows e macOS simulados** (rodam nos três sistemas, trocando `O.is_win`): `mvn.cmd`/`mvnw.cmd` via `cmd.exe /c`, alvo do CMake como `build\app.exe`, cópia do `compile_commands.json` no lugar do link, caminho `file:///C:/…` do Kotlin, e o `/var` → `/private/var` do macOS (mesmo projeto por link não conta como "movido").
- **Placas (ESP32, Arduino…):** nome do projeto, raiz, e renomear saindo da pasta antes (o Windows não renomeia pasta em uso), levando buffers e `:cd` para a pasta nova. Lista de placas, placa/porta por projeto, bibliotecas e apagar a flash só com "Sim". O script `bin/esp` roda **nos três sistemas** (no Windows, pelo bash do Git) com um `pio` de mentira: cada família gera o `platformio.ini`/`.clangd` certo, importar `.ino`, e cada subcomando chama o `pio` com `-e`/porta.
- **Servidores:** cadastro (`IP:porta`, `http://`, `usuario@`), monitor e a barra "󰒍 1 fora", remover servidor, prazos da segurança.
- **DevCheck:** a verificação e os scripts de instalação do Homebrew e do winget.

**Servidor de teste (Docker):** `bash tests/vps.sh` sobe um container com sshd e Docker e roda `tests/remoto.lua` contra ele:
- SSH: entrar, root recusado, porta errada;
- túneis;
- **deploy de ponta a ponta:** site estático por IP:porta, conferido deste PC, e depois desligado.

Usa uma chave própria; o seu `~/.ssh` não é tocado. `bash tests/vps.sh parar` apaga os containers.

**Bancos da stack (Docker):** `bash tests/vps.sh bancos [banco]` publica o template `python-api` no servidor de teste com cada banco, pelo mesmo caminho do `<leader>kw`. Confere que a app respondeu, que a nota foi parar no banco próprio dela e que aplicar de novo não quebra. Pesado: Oracle e SQL Server pedem 2 GB de RAM cada (roda um por vez).

**VPS zerada (Docker com systemd):** `bash tests/vps.sh preparar` simula uma VPS nova (Ubuntu, entrando como root) e roda `tests/preparar.lua`. Precisa de internet (instala fail2ban e Docker dentro do container).
- **Preparar servidor (`<leader>kb`), pelo menu, passo a passo:** usuário com sudo, SSH endurecido, ufw, fail2ban e Docker. Depois confere tudo por uma conexão nova.
- **SSH deste PC (`<leader>kh`):** roda os scripts de desligar e ligar dentro do container. Confere a porta 22, a chave do "celular" entrando e o ufw só para a rede local. O seu PC não é tocado.

**Templates (Docker, nada instalado no PC):**
- `bash tests/placas.sh` roda, em containers de Ubuntu, Fedora, Arch e openSUSE, o que o DevCheck manda instalar para as placas (PlatformIO, grupo da porta serial, link do `esp`) e depois usa o PlatformIO de verdade. `bash tests/placas-real.sh uno` faz o mesmo uso real neste PC (cria, compila, biblioteca, importar `.ino`, renomear; não grava em placa). No GitHub, o workflow **placas** repete isso em Linux, macOS e Windows, com Uno e ESP32; roda só à mão (aba Actions), porque baixa ~1 GB de compiladores.
- `bash tests/graficos.sh` cria os templates gráficos de C/C++ (raylib, raygui, OpenGL e Vulkan). Depois compila sem avisos e roda cada um 4 s numa tela virtual, com mesa/lavapipe.
- `bash tests/servidores-prontos.sh [template[:banco]]` sobe cada servidor pronto com `docker compose`, uma vez para cada banco que o template oferece. Depois testa `/health` e uma gravação no banco, e apaga tudo. Em PC sem AVX, a variante MongoDB é testada com a imagem 4.4 e a saída avisa.
- `bash tests/linguagens.sh [nome]` cria cada template de IA, dados, simulação, Julia, R, Assembly, Rust e Zig e roda o programa e os testes dele (inclusive grava um vídeo do Manim). Demora na primeira vez: baixa PyTorch, Manim e os pacotes de cada linguagem, que ficam num volume do Docker. `bash tests/linguagens.sh limpar` apaga a imagem e o volume.
- `bash tests/dockerfiles.sh` monta cada Dockerfile avulso com um app mínimo e espera o `HEALTHCHECK` ficar `healthy`, rodando sem root.

**Rede de escola (Docker):** `bash tests/vps.sh escola` roda o Neovim num container que só deixa sair DNS e as portas 80/443, como em escolas, empresas e Wi-Fi público. Confere que o SSH e o túnel funcionam pela porta 443. Confere também que, quando algo é bloqueado, a mensagem diz que o problema é a **rede**, e não o servidor. `ESCOLA_BLOQUEIO=reject` testa o outro tipo de bloqueio.

**Visto do celular:** `tests/celular.lua` abre, a partir do celular, a pasta compartilhada na rede local, o "Receber chave" e o link da internet. Roda num container isolado no Termux, criado por `tests/termux-container.sh`, que também tem o comando para desfazer tudo.

**Link da internet de verdade:** `NVIM_TESTE_INTERNET=1 nvim --headless -u NONE -l tests/run.lua compartilhar` cria um link `trycloudflare.com` (ou o reserva `pinggy`, se a rede bloquear a Cloudflare) para uma pasta de teste, abre pela internet e fecha. Sem `cloudflared` instalado, baixa um só para o teste.

O que ainda falta testar, e o que é preciso para cada item, está em `TESTES_PENDENTES.txt`.

**Teste do celular (Termux):** `tests/termux-servidor.sh` testa o que só dá para ver de outro aparelho: mesma rede, porta SSH aberta, login com a chave do celular, sites por IP:porta (e, se não abrirem, se o problema é a app ou o firewall) e um túnel SSH. Só lê, não muda nada no servidor.
```bash
# no Termux (baixe o arquivo do GitHub ou copie para o celular)
bash termux-servidor.sh 192.168.15.10 zezinho 22 8080
#                       IP do PC      usuário porta-ssh portas dos sites...
```

**CI no GitHub:**
- Roda os testes no **Ubuntu, macOS e Windows**, mais o `DevCheck --list` de cada sistema.
- **Quando roda:** a cada push que muda código, testes ou templates. Mudar só o README não gasta minutos.
- **Resultado:** aba **Actions** do repositório. Cada sistema aparece com ✔ ou ✖; clique para ver a saída.
- **Rodar à mão:** Actions → *portabilidade* → **Run workflow**.
- **Custo:** em repositório privado, o plano grátis do GitHub tem uma cota de minutos por mês; o macOS conta 10× e o Windows 2×. Cada rodada leva poucos minutos.

**Situação atual:** ✔ Ubuntu · ✔ macOS · ✔ Windows, todos os testes passando e sem avisos.

**Versões das actions:**
- `actions/checkout@v7` e `rhysd/action-setup-vim@v1` rodam no **Node 24**.
- A `checkout@v4` usava o Node 20, que o GitHub marcou como em desuso e gerava um aviso.
- **Se o GitHub avisar de novo** sobre Node.js em desuso: troque a versão da action em `.github/workflows/portabilidade.yml` pela mais nova. Não afeta os testes.

