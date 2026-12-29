# Configuração do Neovim (LazyVim) — Draedon

[![testes](https://github.com/Jose-Francisco-Mariano-Dos-Santos/neovim_save/actions/workflows/portabilidade.yml/badge.svg?branch=main)](https://github.com/Jose-Francisco-Mariano-Dos-Santos/neovim_save/actions/workflows/portabilidade.yml)

Neovim em cima do [LazyVim](https://www.lazyvim.org/) que vai **do código ao servidor
no ar** sem sair do editor: rodar e testar com um atalho, analisar binários, testar
APIs, criar bancos, programar placas, publicar com HTTPS e cuidar do que está no ar.
Feito para **Linux, macOS e Windows**, com testes automáticos nos três.

Tudo é **descoberto pela tela de atalhos**: aperte `Espaço`, espere, e o painel mostra
o que existe. O caminho completo de cada tarefa, com exemplos, está nos
**[guias por objetivo](docs/guias/00-indice.md)**, que também abrem dentro do Neovim
(`:Guias`, `<leader>Ug` ou `h` na tela inicial).

> [!TIP]
> **Tecla líder (`<leader>`) = Espaço.** `<leader>rr` = `Espaço`, `r`, `r`.

**Nesta página:** [Instalação](#instalação-rápida) · [O que dá para fazer](#o-que-dá-para-fazer) ·
[Guias](#os-guias) · [Cola de atalhos](#cola-de-atalhos) · [Comandos](#comandos) ·
[Por dentro](#por-dentro) · [Testes](#testes)

---

## Instalação rápida

Precisa do **Neovim 0.11+** e do `git`.

```bash
# Linux / macOS
mv ~/.config/nvim ~/.config/nvim.bak 2>/dev/null
git clone https://github.com/Jose-Francisco-Mariano-Dos-Santos/neovim_save.git ~/.config/nvim
nvim -l ~/.config/nvim/lua/custom/manutencao/devcheck.lua   # instala o que falta (compiladores, rg, fonte…)
nvim                                             # espere os plugins baixarem e reabra
```

```powershell
# Windows (PowerShell)
winget install Neovim.Neovim Git.Git
if (Test-Path $env:LOCALAPPDATA\nvim) { Rename-Item $env:LOCALAPPDATA\nvim nvim.bak }
git clone https://github.com/Jose-Francisco-Mariano-Dos-Santos/neovim_save.git $env:LOCALAPPDATA\nvim
nvim -l $env:LOCALAPPDATA\nvim\lua\custom\manutencao\devcheck.lua
nvim
```

Escolha uma **Nerd Font** no terminal (o DevCheck instala a JetBrainsMono). Detalhes,
o que muda em cada sistema e como levar seus dados para outra máquina:
[Instalação e manutenção](docs/guias/15-instalacao-e-manutencao.md).

---

## O que dá para fazer

### Programar

**Rodar, testar e depurar qualquer projeto — `<leader>r`**
- Um painel reconhece CMake, Maven, Gradle, Go, Rust, Node, Zig, Julia, Laravel, PlatformIO, Make e Compose: `r` roda, `t` testa, `b` compila.
- Erros de compilação viram uma lista com arquivo e linha; nada roda até compilar.
- Argumentos e arquivo de entrada salvos por projeto; arquivo avulso de 15 linguagens com o mesmo atalho.
- Debugger com breakpoints, refatoração (extrair função, print-debug) e mais de 60 templates.

→ [Projetos](docs/guias/02-projetos.md) · [Templates e snippets](docs/guias/14-templates-e-snippets.md)

**C e C++ — `<leader>r`, `<leader>m`**
- Sanitizers num atalho (acesso fora do vetor, vazamento, corrida entre threads).
- Ver o assembly gerado e comparar `-O0` com `-O2`; perfis de compilação por arquivo.
- CMake sem plugin: alvos, presets, kits, testes.
- `<leader>ci` cria a definição no `.cpp` a partir do header, dentro do `namespace` certo.
- Templates de jogo (raylib), OpenGL e Vulkan.

→ [C e C++](docs/guias/03-cpp.md)

**Web e APIs — `<leader>W`, `<leader>R`**
- Live Server próprio (sem npm): CSS troca sem recarregar; abre no celular da mesma rede.
- **Gera um `.http` com todas as rotas do seu código** (Spring, Nest, Express, Laravel, Go) e envia com `Enter`.
- Debug no Chrome/Firefox com breakpoints no editor; Emmet, cores e Tailwind.

→ [Web e APIs](docs/guias/05-web-e-apis.md)

**Bancos de dados — `<leader>D`**
- Acha sozinho os bancos do projeto (`.env`, `compose.yaml`, `.sqlite`) e abre cada um numa tela tipo planilha.
- Roda um `.sql` (ou a seleção) no banco com um atalho; Postgres, MySQL, SQLite, SQL Server, Oracle, MongoDB, Redis, Cassandra.
- Abre o banco do servidor no seu PC por túnel SSH, sem expor porta.

→ [Bancos de dados](docs/guias/10-bancos-de-dados.md)

**Java e placas — `<leader>j`, `<leader>E`**
- Java/Spring com jdtls: gerar código, extrair método, rotas e beans do Spring, testar o método sob o cursor.
- ESP32, Arduino, Pico, STM32, Teensy pelo PlatformIO: criar, gravar e monitor serial num atalho.

→ [Java e Spring](docs/guias/12-java-spring.md) · [Placas](docs/guias/11-placas.md)

### Pôr no ar

**Publicar e operar — `<leader>k`**
- **Link temporário** de uma app ou pasta do seu PC em 10 segundos, sem servidor e sem conta.
- Preparar uma VPS com segurança (usuário, SSH sem senha, firewall, fail2ban, Docker), passo a passo com prévia.
- Deploy com um atalho em 5 formas: domínio próprio, HTTPS sem domínio (sslip.io), Cloudflare Tunnel, IP:porta, privado.
- Painel de tudo que está no ar, monitor que avisa quando cai, e uma tela do que **este PC** está expondo, com prazo.
- VPS grátis na Oracle Cloud criada pelo editor.

→ [Publicar](docs/guias/06-publicar.md) · [Gerenciar servidores e apps](docs/guias/07-gerenciar.md)

**Containers — `<leader>kd`, `<leader>kk`**
- Dockerfiles e compose prontos e seguros, imagens, containers e lazydocker.
- Kubernetes no editor (k9s, kubectl.nvim), com troca de contexto e de namespace.

→ [Docker e Kubernetes](docs/guias/13-docker-e-kubernetes.md)

**Rede — `<leader>ki`**
- Publicar mesmo numa rede que bloqueia quase tudo; proxy, VPN, Tor, chisel e internet do celular.
- Ver por onde esta máquina sai para a internet, com teste de vazamento.
- Ligar uma VPN ou trocar de rede é protegido: se a internet cair, a mudança é desfeita sozinha (Linux e macOS).

→ [Independência de rede](docs/guias/18-independencia-de-rede.md)

### Analisar e proteger

**Ver um programa por dentro — `<leader>B`**
- Proteções explicadas, strings, símbolos, desmontagem e descompilação (radare2, Ghidra, Java, Python, Android, WebAssembly).
- gdb com GEF, strace, ltrace, valgrind; anexar a um processo; editor hexadecimal com backup.
- No macOS e no Windows, um laboratório Linux em container faz o mesmo.

→ [Analisar programas](docs/guias/04-analisar-programas.md)

**Ferramentas de segurança — `<leader>H`, `<leader>A`**
- **Red Team:** 60 ferramentas de teste de intrusão, para usar só em alvos que você tem autorização para testar.
- **Blue Team:** 43 ferramentas de defesa: auditar o PC, detectar invasão, vigiar a rede, ler logs, investigar.
- Os dois painéis mostram o comando antes de instalar e só usam fontes oficiais.

→ [Red Team](docs/guias/19-red-team.md) · [Blue Team](docs/guias/20-blue-team.md)

### Aprender e manter

**IA e estudo — `<leader>a`**
- Claude Code no editor: explicar, corrigir os erros da linha, revisar, gerar testes e documentar, com diff para aceitar ou recusar.
- `:Aprender <assunto>`: um curso completo com o Claude como professor, com plano, aulas, exercícios e progresso salvos em arquivos.

→ [IA e estudo](docs/guias/08-ia-e-estudo.md) · [Ideias de projetos para portfólio](docs/guias/09-ideias-de-projetos.md)

**Manutenção — `:DevCheck`, `:Ferramentas`, `:Espaco`**
- `:DevCheck` mostra o que falta no sistema e instala, com prévia.
- `:Ferramentas` mostra o servidor, o formatador e o linter de cada linguagem; numa máquina
  nova o Mason instala os escolhidos sozinho.
- `:Espaco` mostra o que ocupa o disco e limpa só o que dá para baixar de novo ou o que você confirmar.

→ [Instalação e manutenção](docs/guias/15-instalacao-e-manutencao.md) · [Quando algo dá errado](docs/guias/17-quando-algo-da-errado.md)

---

## Os guias

Comece pelo **[índice](docs/guias/00-indice.md)**: ele tem trilhas prontas para cada objetivo.

| Tema | Guias |
|---|---|
| **Começo** | [Instalação e manutenção](docs/guias/15-instalacao-e-manutencao.md) · [Primeiros passos](docs/guias/01-primeiros-passos.md) · [Quando algo dá errado](docs/guias/17-quando-algo-da-errado.md) |
| **Programar** | [Projetos](docs/guias/02-projetos.md) · [C e C++](docs/guias/03-cpp.md) · [Java e Spring](docs/guias/12-java-spring.md) · [Web e APIs](docs/guias/05-web-e-apis.md) · [Bancos de dados](docs/guias/10-bancos-de-dados.md) · [Placas](docs/guias/11-placas.md) · [Templates e snippets](docs/guias/14-templates-e-snippets.md) |
| **Pôr no ar** | [Publicar](docs/guias/06-publicar.md) · [Gerenciar servidores e apps](docs/guias/07-gerenciar.md) · [Docker e Kubernetes](docs/guias/13-docker-e-kubernetes.md) · [Independência de rede](docs/guias/18-independencia-de-rede.md) |
| **Analisar e proteger** | [Analisar programas](docs/guias/04-analisar-programas.md) · [Red Team](docs/guias/19-red-team.md) · [Blue Team](docs/guias/20-blue-team.md) |
| **Aprender** | [IA e estudo](docs/guias/08-ia-e-estudo.md) · [Ideias de projetos](docs/guias/09-ideias-de-projetos.md) |
| **Mexer na config** | [Personalizar e por dentro](docs/guias/16-personalizar-e-por-dentro.md) |

Os guias mostram **como fazer**. O **[Manual](docs/manual/00-indice.md)** (`:Manual`, `<leader>Um`)
ensina **cada ferramenta a fundo**, numa pasta por assunto: editor, código, reverso, web, bancos,
servidores, rede, placas, Java, IA, Blue Team e Red Team.

---

## Cola de atalhos

Em cada linha, o primeiro atalho vem inteiro e os seguintes sem o `<leader>`:
`<leader>rr` `rb` quer dizer `<leader>rr` e `<leader>rb`.

### Editor

| Atalho | Ação |
|---|---|
| `<leader>ff` `<leader>/` `<leader>e` `<leader>,` `<leader>fc` | arquivo pelo nome · texto no projeto · explorador · arquivos abertos · arquivos da config |
| `<leader>sk` `<leader>?` `<leader>sr` `<leader>n` | procurar atalho · atalhos deste arquivo · buscar e substituir · histórico de avisos |
| `gd` `gr` `K` `<leader>ca` `<leader>cr` `<leader>cf` `<leader>cs` | definição · usos · documentação · ações · renomear · formatar · símbolos |
| `]d` `[d` `<leader>xx` `<leader>xX` | próximo/anterior erro · erros do arquivo · do projeto |
| `<leader>ip` `ir` `id` `ix` `is` `ig` `it` | painéis de IDE: projeto · executar · depurar · problemas · estrutura · git · terminal (ou `Alt+1` `4` `5` `6` `7` `9` `F12`) |
| `<leader>gg` `<leader>um` `<leader>uw` `<leader>uC` `<leader>uB` | lazygit · markdown desenhado · quebra de linha · tema · fundo sólido ou transparente |
| `<leader>l` `<leader>cm` | plugins · Mason |

### Rodar, depurar e testar

`<leader>r` sozinho abre o painel; lá dentro, basta a letra.

| Atalho | Ação |
|---|---|
| `<leader>rr` `rb` `rt` `rT` | executar · compilar · testar projeto · testar arquivo |
| `<leader>rf` `ri` `rx` `rX` `rd` | só o arquivo · com entrada · sanitizers · TSan · depurar |
| `<leader>rs` `rc` `rl` `re` | tarefas · comando próprio · repetir · erros |
| `<leader>ra` `rI` `rm` | argumentos · arquivo de entrada · classe principal (Maven) |
| `<leader>rP` `rA` | C/C++ avulso: perfil de compilação · ver o assembly gerado |
| `<leader>db` `<leader>dc` `<leader>dO` `<leader>di` `<leader>do` `<leader>dw` `<leader>dt` | breakpoint · continuar · próxima linha · entrar · sair · valor · encerrar |
| `<leader>tt` `<leader>tr` `<leader>ts` | testes do arquivo · o mais próximo · resumo |

### C, C++, CMake e refatoração

| Atalho | Ação |
|---|---|
| `<leader>ci` `ch` `cH` `cT` `cI` `cX` `cM` | C++: implementar no `.cpp` · .h/.cpp · split · tipos · info · AST · memória |
| `<leader>cx` + `f F v i I s p e l c` | refatorar: extrair função/arquivo/variável · inline · lista · prints de debug · remover prints |
| `<leader>mg` `mG` `mb` `mr` `md` `mt` | CMake: configurar · do zero · compilar · executar · depurar · testes |
| `<leader>ms` `mB` `mk` `mp` `ma` `mC` `mi` | CMake: alvo · tipo · kit · preset · argumentos · limpar · info |
| `<leader>mR` `mD` | executar / depurar só o arquivo atual |

### Java

| Atalho | Ação |
|---|---|
| `<leader>jo` `jv` `jc` `jm` `jg` | imports · extrair variável/constante/método · gerar código |
| `<leader>jt` `jn` `jp` `jb` `ju` | testar classe · testar método · classe↔teste · compilar · atualizar projeto |
| `<leader>jr` `jW` `jB` `je` | reiniciar jdtls · limpar cache do jdtls · beans · endpoints |

### Web e bancos

| Atalho | Ação |
|---|---|
| `<leader>Ws` `Wo` `Wl` `Wn` `Wi` | live server · abrir · na rede local · scripts npm · npm install |
| `<leader>Ro` `Ra` `Rs` | coleção `.http` · gerar das rotas · enviar (ou `<CR>`) |
| `<leader>Dd` `Dr` `DR` `Dn` `Dl` | bancos do projeto · rodar o arquivo/seleção · em outra conexão · colar URL · lazysql |

### Placas (ESP32, Arduino…)

| Atalho | Ação |
|---|---|
| `<leader>En` `Ei` `EN` `Eb` `Eu` `Em` `Eg` `Eq` | novo · importar `.ino` · renomear · compilar · gravar · monitor · gravar+monitor · fechar monitor |
| `<leader>Ee` `Ea` `Eo` `El` `Ef` `Es` `Et` | placa do projeto · acrescentar placa · porta · bibliotecas · gravar `data/` · tamanho · testes |
| `<leader>Ex` `EX` `EU` `Ep` `EP` `Ec` | limpar · apagar flash · atualizar · portas · placas · clangd |
| `<leader>Ed` `Ev` | placa não aparece? o que o sistema detecta ao plugar · dispositivos USB (Linux) |

### Servidores, containers e rede

| Atalho | Ação |
|---|---|
| `<leader>ks` | **Painel**: servidores, containers, apps publicadas, rede local |
| `<leader>kw` `kb` `kx` `kv` | publicar o projeto · preparar servidor · containers do servidor · VPS Oracle |
| `<leader>kr` `ko` `km` | lista de servidores e SSH · executar comando · checagens |
| `<leader>kp` `kS` `kh` `kA` `kz` | este PC: portas · serviços · SSH · chaves autorizadas · o que está exposto |
| `<leader>kdd` `kdc` `kdb` `kdi` `kdx` `kdl` | Docker: containers · compose · build · imagens · limpar · lazydocker |
| `<leader>kk9` `kkp` `kka` `kkd` `kkx` `kkn` | Kubernetes: k9s · painel no editor · apply · delete · contexto · namespace |
| `<leader>kiP` `kie` `kit` `kic` | publicar de qualquer rede · compartilhar pasta/app · túneis SSH · chisel |
| `<leader>kis` `kip` `kiv` `kio` `kih` | por onde saio · proxy · VPN · Tor · hotspot/celular |
| `<leader>kin` `kif` | rede local · firewall |

### Engenharia reversa e segurança

`<leader>B` abre o painel; lá dentro, basta a letra.

| Atalho | Ação |
|---|---|
| `<leader>B` + `i` `d` `D` `c` `s` `x` | resumo e proteções · desmontar função · desmontar tudo · descompilar · strings · hex |
| `<leader>B` + `y` `S` `b` `p` `o` | símbolos · seções · bibliotecas · patchelf · trocar o arquivo |
| `<leader>B` + `g` `t` `l` `v` `P` | gdb · strace · ltrace · valgrind · processos rodando |
| `<leader>H` `<leader>A` | Red Team (ataque) · Blue Team (defesa) |

### IA

| Atalho | Ação |
|---|---|
| `<leader>ae` `aR` `aT` `aD` `ax` `ap` `am` `aq` | explicar · revisar · testes · documentar · corrigir · pedido · modelo · fechar diffs |
| `<leader>ac` `af` `ar` `aC` `ab` `as` `aa` `ad` | abrir/fechar · focar · retomar · continuar · arquivo · seleção · aceitar · recusar |
| `<leader>aL` | aprender um assunto do zero (curso com o Claude como professor) |

### Templates, snippets e úteis

| Atalho | Ação |
|---|---|
| `<leader>Tn` `Ta` `Te` `To` | template: novo · aplicar · exportar · pasta |
| `<leader>Ts` `Tl` `TS` | snippet: novo · listar · pasta |
| `<leader>Ux` `Uv` `Ucz` `Ucg` `Ud` `Ue` `Ug` `Um` | comando · dependência · zip · tar.gz · descompactar · enviar · guias · manual |

---

## Comandos

| Tema | Comandos |
|---|---|
| Ajuda e manutenção | `:Guias` · `:Manual` · `:DevCheck` · `:Ferramentas` · `:Espaco` |
| Projetos | `:Projeto` · `:Template` `:TemplateApply` `:TemplateExport` · `:SnippetNew` `:Snippets` |
| Web | `:LiveServer` `:LiveServerOpen` `:LiveServerRede` · `:Requests` `:RequestsFromRoutes` |
| Servidores e rede | `:Servers` · `:Rede` · `:Kubectl` `:Kubectx` `:Kubens` |
| Placas, análise e segurança | `:Esp` · `:Reverso` · `:RedTeam` · `:BlueTeam` |
| Estudo | `:Aprender` |

O que cada um faz está no [índice dos guias](docs/guias/00-indice.md#os-comandos).

---

## Por dentro

| Pasta | O que tem |
|---|---|
| `lua/plugins/` | quais plugins e atalhos |
| `lua/custom/<área>/` | a lógica de cada área (código, projetos, rede, servidores, web…) |
| `templates/` · `snippets/` | os modelos de projeto e de código |
| `tests/` | um arquivo de testes por área |
| `docs/guias/` · `docs/manual/` | os guias (`:Guias`) e o manual de cada ferramenta (`:Manual`) |

Onde fica cada coisa e as convenções: [docs/ARQUITETURA.md](docs/ARQUITETURA.md). Módulo
por módulo: [docs/mapa](docs/mapa/00-indice.md). Para mudar ou desligar algo:
[Personalizar e por dentro](docs/guias/16-personalizar-e-por-dentro.md).

## Testes

```bash
nvim --headless -u NONE -l tests/run.lua          # tudo, em qualquer sistema, sem plugins
nvim --headless -u NONE -l tests/run.lua codigo   # só uma área
# a config inteira, com os plugins (tema, LSP, painéis):
nvim --headless -i NONE init.lua "+luafile tests/config_completa.lua"
```

O GitHub Actions roda no Linux, macOS e Windows, com o Neovim estável e o nightly, a cada
envio que muda código. O que é testado e os testes com Docker (VPS simulada, bancos, rede
de escola, placas): [Testes e CI](docs/guias/16-personalizar-e-por-dentro.md#testes-e-ci).
