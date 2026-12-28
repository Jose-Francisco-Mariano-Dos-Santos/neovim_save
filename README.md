# Configuração do Neovim (LazyVim) — Draedon

Neovim em cima do [LazyVim](https://www.lazyvim.org/) que vai **do código ao servidor
no ar** sem sair do editor: rodar e testar com um atalho, analisar binários, testar
APIs, criar bancos, programar placas, publicar com HTTPS e cuidar do que está no ar.
Funciona igual em **Linux, macOS e Windows** (testado nos três a cada mudança).

Tudo é **descoberto pela tela de atalhos**: aperte `Espaço`, espere, e o painel mostra
o que existe. Para o caminho completo de cada tarefa, com exemplos, há os
**[guias por objetivo](docs/guias/00-indice.md)**, que também abrem dentro do Neovim
(`:Guias`, `<leader>Ug` ou `h` na tela inicial).

> **Tecla líder (`<leader>`) = Espaço.** `<leader>rr` = `Espaço`, `r`, `r`.

---

## O que dá para fazer

### Rodar, testar e depurar qualquer projeto — `<leader>r`
- Um painel reconhece CMake, Maven, Gradle, Go, Rust, Node, Zig, Julia, Laravel, PlatformIO, Make e Compose: `r` roda, `t` testa, `b` compila.
- Erros de compilação viram uma lista com arquivo e linha; nada roda até compilar.
- Argumentos e arquivo de entrada salvos por projeto; arquivo avulso de 15 linguagens com o mesmo atalho.
- Debugger com breakpoints, refatoração (extrair função, print-debug) e mais de 60 templates.

→ [Projetos: criar, rodar e testar](docs/guias/02-projetos.md) · [Templates e snippets](docs/guias/14-templates-e-snippets.md)

### C e C++ de verdade — `<leader>r`, `<leader>m`
- Sanitizers num atalho (acesso fora do vetor, vazamento, corrida entre threads).
- Ver o assembly gerado e comparar `-O0` com `-O2`; perfis de compilação por arquivo.
- CMake sem plugin: alvos, presets, kits, testes; criar a definição no `.cpp` a partir do header.
- Templates de jogo (raylib), OpenGL e Vulkan.

→ [C e C++](docs/guias/03-cpp.md)

### Ver um programa por dentro — `<leader>B`
- Proteções explicadas, strings, símbolos, desmontagem e descompilação (radare2, Ghidra, Java, Python, Android, WebAssembly).
- gdb com GEF, strace, ltrace, valgrind; anexar a um processo; editor hexadecimal com backup.
- No macOS e no Windows, um laboratório Linux em container faz o mesmo.

→ [Analisar programas](docs/guias/04-analisar-programas.md)

### Web e APIs — `<leader>W`, `<leader>R`
- Live Server próprio (sem npm): CSS troca sem recarregar; abre no celular da mesma rede.
- **Gera um `.http` com todas as rotas do seu código** (Spring, Nest, Express, Laravel, Go) e envia com `Enter`.
- Debug no Chrome/Firefox com breakpoints no editor; Emmet, cores e Tailwind.

→ [Web e APIs](docs/guias/05-web-e-apis.md)

### Bancos de dados — `<leader>D`
- Acha sozinho os bancos do projeto (`.env`, `compose.yaml`, `.sqlite`) e abre cada um numa tela tipo planilha.
- Roda um `.sql` (ou a seleção) no banco com um atalho; Postgres, MySQL, SQLite, SQL Server, Oracle, MongoDB, Redis, Cassandra.
- Abre o banco do servidor no seu PC por túnel SSH, sem expor porta.

→ [Bancos de dados](docs/guias/10-bancos-de-dados.md)

### Publicar e operar — `<leader>k`
- **Link temporário** de uma app ou pasta do seu PC em 10 segundos, sem servidor e sem conta.
- Preparar uma VPS com segurança (usuário, SSH sem senha, firewall, fail2ban, Docker), passo a passo com prévia.
- Deploy com um atalho em 5 formas: domínio próprio, HTTPS sem domínio (sslip.io), Cloudflare Tunnel, IP:porta, privado.
- Painel de tudo que está no ar, monitor que avisa quando cai, e uma tela do que **este PC** está expondo, com prazo.
- VPS grátis na Oracle Cloud criada pelo editor.

→ [Publicar](docs/guias/06-publicar.md) · [Gerenciar servidores e apps](docs/guias/07-gerenciar.md)

### Placas, Java, containers — `<leader>E`, `<leader>j`, `<leader>k`
- ESP32, Arduino, Pico, STM32, Teensy pelo PlatformIO: criar, gravar e monitor serial num atalho.
- Java/Spring com jdtls: gerar código, extrair método, rotas e beans do Spring, testar o método sob o cursor.
- Dockerfiles e compose prontos e seguros, Kubernetes (k9s, kubectl.nvim), limpar disco com `:Espaco`.

→ [Placas](docs/guias/11-placas.md) · [Java e Spring](docs/guias/12-java-spring.md) · [Docker e Kubernetes](docs/guias/13-docker-e-kubernetes.md)

### IA e estudo — `<leader>a`
- Claude Code no editor: explicar, corrigir os erros da linha, revisar, gerar testes e documentar, com diff para aceitar ou recusar.
- `:Aprender <assunto>`: um curso completo com o Claude como professor, com plano, aulas, exercícios e progresso salvos em arquivos.

→ [IA e estudo](docs/guias/08-ia-e-estudo.md) · [Ideias de projetos para portfólio](docs/guias/09-ideias-de-projetos.md)

---

## Instalação rápida

Precisa do **Neovim 0.11+** e do `git`.

```bash
# Linux / macOS
mv ~/.config/nvim ~/.config/nvim.bak 2>/dev/null
git clone https://github.com/josemariano12/neovim_save.git ~/.config/nvim
nvim -l ~/.config/nvim/lua/custom/manutencao/devcheck.lua   # instala o que falta (compiladores, rg, fonte…)
nvim                                             # espere os plugins baixarem e reabra
```

```powershell
# Windows (PowerShell)
winget install Neovim.Neovim Git.Git
git clone https://github.com/josemariano12/neovim_save.git $env:LOCALAPPDATA\nvim
nvim -l $env:LOCALAPPDATA\nvim\lua\custom\devcheck.lua
nvim
```

Escolha uma **Nerd Font** no terminal (o DevCheck instala a JetBrainsMono). Detalhes,
o que muda em cada sistema e como levar seus dados para outra máquina:
[Instalação e manutenção](docs/guias/15-instalacao-e-manutencao.md).

## Os guias

| Começo | Construir | Pôr no ar | Mais |
|---|---|---|---|
| [Índice e trilhas](docs/guias/00-indice.md) | [Projetos](docs/guias/02-projetos.md) | [Publicar](docs/guias/06-publicar.md) | [IA e estudo](docs/guias/08-ia-e-estudo.md) |
| [Instalação](docs/guias/15-instalacao-e-manutencao.md) | [C e C++](docs/guias/03-cpp.md) | [Gerenciar](docs/guias/07-gerenciar.md) | [Ideias de projetos](docs/guias/09-ideias-de-projetos.md) |
| [Primeiros passos](docs/guias/01-primeiros-passos.md) | [Web e APIs](docs/guias/05-web-e-apis.md) | [Docker e Kubernetes](docs/guias/13-docker-e-kubernetes.md) | [Personalizar e por dentro](docs/guias/16-personalizar-e-por-dentro.md) |
| [Quando algo dá errado](docs/guias/17-quando-algo-da-errado.md) | [Bancos de dados](docs/guias/10-bancos-de-dados.md) | [Independência de rede](docs/guias/18-independencia-de-rede.md) | [Analisar programas](docs/guias/04-analisar-programas.md) |
| | [Java e Spring](docs/guias/12-java-spring.md) · [Placas](docs/guias/11-placas.md) | | [Templates e snippets](docs/guias/14-templates-e-snippets.md) |

Onde fica cada coisa no código e as convenções: [docs/ARQUITETURA.md](docs/ARQUITETURA.md).

---

## Cola de atalhos

| Atalho | Ação |
|---|---|
| **Editor (padrão do LazyVim)** | |
| `<leader>ff` `<leader>/` `<leader>e` `<leader>,` `<leader>fc` | arquivo pelo nome · texto no projeto · explorador · arquivos abertos · arquivos da config |
| `<leader>sk` `<leader>?` `<leader>sr` `<leader>n` | procurar atalho · atalhos deste arquivo · buscar e substituir · histórico de avisos |
| `gd` `gr` `K` `<leader>ca` `<leader>cr` `<leader>cf` `<leader>cs` | definição · usos · documentação · ações · renomear · formatar · símbolos |
| `]d` `[d` `<leader>xx` `<leader>xX` | próximo/anterior erro · erros do arquivo · do projeto |
| `<leader>ip` `ir` `id` `ix` `is` `ig` `it` | painéis de IDE: projeto · executar · depurar · problemas · estrutura · git · terminal (ou `Alt+1` `4` `5` `6` `7` `9` `F12`) |
| `<leader>uB` | fundo sólido ou transparente |
| `<leader>gg` `<leader>um` `<leader>uw` `<leader>uC` `<leader>l` `<leader>cm` | lazygit · markdown desenhado · quebra de linha · tema · plugins · Mason |
| `<leader>db` `<leader>dc` `<leader>dO` `<leader>di` `<leader>do` `<leader>dw` `<leader>dt` | breakpoint · continuar · próxima linha · entrar · sair · valor · encerrar |
| `<leader>tt` `<leader>tr` `<leader>ts` | testes do arquivo · o mais próximo · resumo |
| **Executar** | |
| `<leader>rr` `rb` `rt` `rT` | executar · compilar · testar projeto · testar arquivo |
| `<leader>rf` `ri` `rx` `rX` `rd` | só o arquivo · com entrada · sanitizers · TSan · depurar |
| `<leader>rs` `rc` `rl` | tarefas · comando livre · repetir |
| `<leader>ra` `rI` `re` `rm` | argumentos · arquivo de entrada · erros · classe (Maven) — `<leader>r` sozinho mostra o painel |
| `<leader>rP` `rA` | C/C++ avulso: perfil de compilação · ver o assembly gerado |
| **Engenharia reversa** | |
| `<leader>B` + `i` `d` `D` `c` `s` `x` | resumo e proteções · desmontar função · desmontar tudo · descompilar · strings · hex |
| `<leader>B` + `y` `S` `b` `p` `o` | símbolos · seções · bibliotecas · patchelf · trocar o arquivo |
| `<leader>B` + `g` `t` `l` `v` `P` | gdb · strace · ltrace · valgrind · processos rodando |
| `<leader>H` | Red Team: ferramentas de pentest (recon, web, senhas, exploração, Wi‑Fi) |
| `<leader>A` | Blue Team: ferramentas de defesa (auditoria, detecção, rede, logs, forense, código) |
| **CMake** | |
| `<leader>mg` `mG` `mb` `mr` `md` `mt` | configurar · do zero · compilar · executar · depurar · testes |
| `<leader>ms` `mB` `mk` `mp` `ma` `mC` `mi` | alvo · tipo · kit · preset · argumentos · limpar · info |
| `<leader>mR` `mD` | executar / depurar só o arquivo atual |
| **Placas (ESP32, Arduino…)** | |
| `<leader>En` `Ei` `EN` `Eb` `Eu` `Em` `Eg` `Eq` | novo · importar `.ino` · renomear · compilar · gravar · monitor · gravar+monitor · fechar monitor |
| `<leader>Ee` `Ea` `Eo` `El` `Ef` `Es` `Et` | placa do projeto · acrescentar placa · porta · bibliotecas · gravar `data/` · tamanho · testes |
| `<leader>Ex` `EX` `EU` `Ep` `EP` `Ec` | limpar · apagar flash · atualizar · portas · placas · clangd |
| `<leader>Ed` `Ev` | placa não aparece? o que o sistema detecta ao plugar · dispositivos USB (Linux) |
| **Código** | |
| `<leader>ci` `ch` `cH` `cT` `cI` `cX` `cM` | C++: implementar · .h/.cpp · split · tipos · info · AST · memória |
| `<leader>cx` + `f F v i I s p e l c` | refatorar: extrair função/arquivo/variável · inline · lista · prints de debug · remover prints |
| **Java** | |
| `<leader>jo` `jv` `jc` `jm` `jg` | imports · extrair variável/constante/método · gerar código |
| `<leader>jt` `jn` `jp` `jb` `ju` `jr` `jW` `jB` `je` | testar classe/método · classe↔teste · compilar · atualizar · reiniciar/limpar jdtls · beans · endpoints |
| **Web / HTTP** | |
| `<leader>Ws` `Wo` `Wl` `Wn` `Wi` | live server · abrir · na rede local · scripts npm · npm install |
| `<leader>Ro` `Ra` `Rs` | coleção .http · gerar das rotas · enviar (ou `<CR>`) |
| **IA** | |
| `<leader>ae` `aR` `aT` `aD` `ax` `ap` `am` `aq` | explicar · revisar · testes · documentar · corrigir · pedido · modelo · fechar diffs |
| `<leader>ac` `af` `ar` `aC` `ab` `as` `aa` `ad` | abrir/fechar · focar · retomar · continuar · arquivo · seleção · aceitar · recusar |
| `<leader>aL` | aprender um assunto do zero (curso com o Claude como professor) |
| **Templates / Snippets / Úteis / Bancos** | |
| `<leader>Tn` `Ta` `Te` `To` | novo · aplicar · exportar · pasta |
| `<leader>Ts` `Tl` `TS` | novo snippet · listar · pasta |
| `<leader>Ux` `Uv` `Ucz` `Ucg` `Ud` `Ue` `Ug` | comando · dependência · zip · tar.gz · descompactar · enviar · guias |
| `<leader>Dd` `Dr` `DR` `Dn` `Dl` | bancos do projeto · rodar o arquivo/seleção · em outra conexão · colar URL · lazysql |
| **Cloud** | |
| `<leader>kk` `kK` `ka` `kd` `kc` `kD` | k9s · kubectl.nvim · apply · delete · contexto · lazydocker |
| **Servidores** | |
| `<leader>ks` | **Painel**: servidores, containers, apps publicadas, rede local |
| `<leader>kp` `kn` `kr` `km` `kt` `kS` `kf` | portas · rede · SSH · checagens · túneis · serviços · firewall |
| `<leader>kb` `kx` `kw` `kv` | preparar servidor · stack · publicar/deploy · VPS Oracle |
| `<leader>ko` `ke` `kz` `kh` `kA` | executar comando · compartilhar pasta/app · segurança · SSH deste PC · chaves autorizadas |

**Comandos:** `:Guias` · `:DevCheck` · `:Espaco` · `:Projeto` · `:Reverso` · `:Esp` ·
`:Template` `:TemplateApply` `:TemplateExport` · `:SnippetNew` `:Snippets` ·
`:Aprender` · `:LiveServer` `:LiveServerOpen` · `:Requests` `:RequestsFromRoutes` ·
`:Servers` · `:Kubectl` `:Kubectx` `:Kubens` — o que cada um faz está no
[índice dos guias](docs/guias/00-indice.md#os-comandos).

---

## Testes

```bash
nvim --headless -u NONE -l tests/run.lua    # tudo, em qualquer sistema, sem plugins
# a config inteira, com os plugins (tema, LSP, painéis):
nvim --headless -i NONE init.lua "+luafile tests/config_completa.lua"
```

O CI roda no Ubuntu, macOS e Windows a cada mudança de código. O que é testado e os
testes com Docker (VPS simulada, bancos, rede de escola, placas): [Testes e CI](docs/guias/16-personalizar-e-por-dentro.md#testes-e-ci).
