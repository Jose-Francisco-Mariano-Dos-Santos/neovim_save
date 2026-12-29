# Personalizar e por dentro

[← Índice](00-indice.md)

> [!NOTE]
> **Você vai precisar:** saber abrir os arquivos da config (`c` na tela inicial, ou `<leader>fc`).
> **No fim você sabe:** onde fica cada coisa, como mudar ou desfazer qualquer
> personalização, acrescentar uma ferramenta ao DevCheck, medir o desempenho e
> rodar os testes nos três sistemas.

O mapa completo, no formato "quero mexer em X → arquivo Y", e as convenções para
código novo estão em [ARQUITETURA.md](../ARQUITETURA.md).

## Como a config é organizada

| Pasta | O que tem |
|---|---|
| `lua/config/` | arquivos padrão do LazyVim: opções, atalhos, autocmds, bootstrap do lazy |
| `lua/plugins/` | **quais** plugins e **quais atalhos** (um arquivo por área); só descrevem |
| `lua/custom/` | a **lógica** própria; cada módulo só é carregado quando você usa um atalho ou comando dele |
| `templates/`, `snippets/` | conteúdo seu, editável à mão |
| `docs/guias/`, `docs/manual/` | estes guias e o manual de cada ferramenta |
| `treesitter/`, `queries/` | consultas do tree-sitter (desempenho e refatoração em Go) |
| `bin/` | scripts usados fora do Neovim (`esp`) |
| `tests/` | testes automáticos |

```text
~/.config/nvim
├── init.lua                     só chama lua/config/lazy.lua
├── lazyvim.json / lazy-lock.json  extras do LazyVim / versões exatas dos plugins
├── docs/
│   ├── ARQUITETURA.md           onde fica cada coisa + convenções
│   ├── guias/                   guias "como fazer" (:Guias, <leader>Ug)
│   ├── manual/                  cada ferramenta a fundo (:Manual, <leader>Um)
│   ├── mapa/                    um resumo por módulo (gerado; não edite)
│   └── TESTES_PENDENTES.txt     o que ainda falta testar
├── lua/
│   ├── config/                  lazy.lua (bootstrap), options.lua (chama custom/base/inicializacao.lua)
│   ├── plugins/                 abertura, aparencia, arsenal, atalhos, banco_de_dados, claude, cmake, codigo, desativados,
│   │                            editor, formatacao, java, kubernetes, markdown, mensagens, placas,
│   │                            projetos, rede, refatorar, reverso, servidores, web
│   └── custom/                  (resumo de cada arquivo em docs/mapa/)
│       ├── base/                sistema_operacional, avisos_e_perguntas, janela_de_lista,
│       │                        inicializacao, nucleos_cpu, arquivos_repetidos
│       ├── interface/           tela_inicial, atalhos/, contador_de_busca, tabelas_markdown,
│       │                        links_markdown, guias
│       ├── codigo/              painel_do_projeto, executar_projeto, cmake, cpp_gerar_funcao, placas,
│       │                        docker, banco_de_dados, pedidos_ao_claude, aprender
│       ├── projetos/            templates, snippets, buscar_e_substituir, executar_e_compactar
│       ├── web/                 live_server, depurar_no_navegador, requisicoes_http
│       ├── reverso/             engenharia reversa (índice no init.lua)
│       ├── arsenal/             catálogo do Red Team e do Blue Team
│       ├── manutencao/          devcheck (dependências do sistema, script avulso), espaco_em_disco
│       ├── rede/                VPN, Tor, hotspot, chisel, saída para a internet (índice no init.lua)
│       └── servidores/          painel_geral, ssh, tuneis_ssh, monitor... (índice no init.lua),
│                                este_pc/, seguranca/, compartilhar/, publicar/
├── treesitter/                  consultas do tree-sitter usadas por base/inicializacao.lua
├── templates/<categoria>/       templates de arquivo e de projeto (.tree)
├── snippets/<filetype>.json     snippets (formato VS Code)
└── tests/                       run.lua + um arquivo por área; vps.sh = servidor de teste
```

## Desfazer ou mudar cada personalização

| Quero… | Onde |
|---|---|
| reativar um plugin desligado | apagar a linha dele em `lua/plugins/desativados.lua` |
| voltar o `vim-dadbod` | em `lua/plugins/banco_de_dados.lua`, apagar os três `enabled = false` e o spec do blink.cmp |
| fundo transparente ou sólido | `<leader>uB` (lembra a escolha) |
| uma cor do tema | tabela `M.palette` em `lua/custom/interface/tema_jetbrains.lua` |
| voltar as cores originais do tokyonight | apagar `on_colors` e `on_highlights` de `M.opts()` nesse arquivo |
| teclas dos painéis de IDE (`Alt+1`…) | tabela `M.list` em `lua/custom/interface/paineis_ide.lua` |
| outro tema | `<leader>uC` para experimentar; fixe em `lua/plugins/aparencia.lua` |
| nome, ícone ou cor de um grupo de atalhos | tabela `M.groups` em `lua/custom/interface/atalhos/grupos.lua` (cores: azure, blue, cyan, green, grey, orange, purple, red, yellow) |
| em que seção do painel um atalho aparece | tabela `M.sections` em `lua/custom/interface/atalhos/grupos.lua` |
| texto de um atalho no painel | `lua/custom/interface/atalhos/rotulos.lua` (até ~29 colunas para caber); apagar a linha volta ao original |
| trocar o painel de atalhos pelo which-key (padrão do LazyVim) | apagar `lua/plugins/atalhos.lua` e o bloco do painel em `lua/config/autocmds.lua` |
| voltar a tela inicial do LazyVim | apagar o bloco do dashboard (`folke/snacks.nvim`) em `lua/plugins/aparencia.lua` |
| mudar uma seção da tela inicial | a função dela (`M.project`, `M.menu`, `M.recent`, `M.projects`, `M.machine`) em `lua/custom/interface/tela_inicial.lua`; a ordem é a lista `sections` em `lua/plugins/aparencia.lua` |
| tirar LSPs/CMake da barra | bloco `lualine` em `lua/plugins/aparencia.lua` |
| contador de busca no canto (padrão) | apagar `lua/plugins/mensagens.lua` e a linha do `contador_de_busca` em `lua/custom/base/inicializacao.lua` |
| voltar as cores completas do C++ | apagar a chamada `slim_cpp_highlights()` em `inicializacao.lua` |
| voltar as consultas originais do tree-sitter | apagar o bloco "Tree-sitter: queries de injeção enxutas" em `inicializacao.lua` |
| religar o luarocks do lazy | apagar `rocks = { enabled = false }` em `lua/config/lazy.lua` |
| núcleos usados pelo clangd/CMake | `lua/custom/base/nucleos_cpu.lua` |
| autor e e-mail dos templates | vêm do `git config`; para usar outros, criar `lua/uteis.lua` com `return { author = "...", email = "..." }` |
| servidor, formatador ou linter de uma linguagem | `vim.g.ferramentas` em `lua/config/options.lua` ([como](15-instalacao-e-manutencao.md#servidores-formatadores-e-linters-ferramentas)) |
| acrescentar uma linguagem | uma entrada em `M.languages`, em `lua/custom/codigo/ferramentas_de_linguagem.lua` |
| um atalho seu | `lua/config/keymaps.lua` (ex.: `vim.keymap.set("n", "<leader>Uh", "<cmd>echo 'oi'<cr>", { desc = "Diz oi" })`) |

## Receita: um atalho seu, do zero

O exemplo abre as anotações de hoje, num arquivo por dia.

1. Veja se a tecla está livre: `<leader>sk` e digite o que quer usar. Aqui é Espaço, `U`, `h`.
2. Abra `lua/config/keymaps.lua` (`<leader>fc` acha) e acrescente no fim:

   ```lua
   vim.keymap.set("n", "<leader>Uh", function()
     local dir = vim.fn.expand("~/notas")
     vim.fn.mkdir(dir, "p")
     vim.cmd.edit(dir .. "/" .. os.date("%Y-%m-%d") .. ".md")
   end, { desc = "Anotações de hoje" })
   ```

3. Salve e rode `:luafile %`: vale já, sem reabrir.
4. Aperte Espaço, `U`, `h`: abre `~/notas/` com a data de hoje. O texto do `desc`
   aparece no painel de atalhos.
5. Não gostou? Apague o bloco e reabra o Neovim.

| Peça | Para quê |
|---|---|
| `"n"` | modo normal; `{ "n", "x" }` vale também na seleção |
| função ou texto | `"<cmd>w<cr>"` serve para um comando só |
| `desc` | o nome no painel; sem ele, ninguém lembra o que a tecla faz |

## Acrescentar uma ferramenta ao DevCheck

Em `lua/custom/manutencao/devcheck.lua`, na tabela `M.groups`, cada ferramenta é uma entrada:

| Campo | Para quê |
|---|---|
| `bin`, `why` | o programa a procurar (pode ser lista: `{ "redis-cli", "valkey-cli" }`) e para que serve |
| `pkg` | nome do pacote no Linux (tabela por gerenciador quando muda); `"a\|b"` = alternativas |
| `brew` | macOS (`"cask:nome"` para apps; `false` = não tem) |
| `winget` | ID do winget (Windows) |
| `script`, `needs`, `sh_mac`, `ps` | instaladores sem sudo (Linux), seus pré-requisitos, bash do macOS e PowerShell do Windows (laço com `$n`, nunca `$b`) |
| `manual` | instrução por sistema, só quando nada acima existir |
| `only`, `lab` | sistemas em que aparece; `lab = true` = só Linux, nos outros pelo laboratório |
| `optional` | pesada ou rara: só com `--opcionais` |

Um teste confere que nenhuma ferramenta obrigatória fica com "instale manualmente" em nenhum sistema.

## Escrever um guia novo

1. Crie `docs/guias/NN-tema.md` seguindo a estrutura: título → `[← Índice]` → bloco
   "Você vai precisar / No fim você sabe" → atalhos → receitas → problemas comuns →
   ideias para mostrar → `## Pratique` → "A fundo, no manual" → rodapé de navegação.
2. Ponha o link no `00-indice.md` e ajuste o rodapé do guia anterior.
3. `nvim --headless -u NONE -l tests/run.lua interface` confere links, âncoras,
   atalhos citados e o índice.

### Guia ou manual?

| | Guia (`docs/guias/`) | Manual (`docs/manual/<assunto>/`) |
|---|---|---|
| responde | "como faço isto?" | "o que mais esta ferramenta sabe fazer?" |
| começa por | um objetivo | uma ferramenta |
| tem | atalhos, receita do zero ao resultado, ideias para mostrar, **Pratique** | comandos, casos avançados, tabela de erros, **Pratique** |
| abre com | `:Guias` | `:Manual` |

**Página nova no manual:** crie `docs/manual/<assunto>/NN-tema.md` (título → `[← Manual]` e o
guia do assunto → nota do que é → comandos → receitas → erros → `## Pratique` → rodapé),
ponha o link no `00-indice.md` do manual e aponte para ela no fim do guia ("A fundo, no manual").

**Blocos de destaque**, desenhados aqui e no GitHub:

| Escreva na primeira linha | Use para |
|---|---|
| `> [!NOTE]` | contexto: do que precisa, para que serve |
| `> [!TIP]` | um caminho mais curto |
| `> [!WARNING]` | perda de dados, risco de segurança |

Um `|` dentro de uma célula de tabela vai com barra (`\|`).

## Desempenho

Tempos numa máquina de 2 núcleos: tempo até a tela aparecer, mais a "travada" que vinha logo depois:

| Abrir | Antes | Agora |
|---|---|---|
| `nvim` vazio | ~125 ms | ~120 ms |
| arquivo `.cpp` | ~1,2 s + 0,4–0,9 s travado | ~0,87 s + ~0,07 s |
| arquivo `.tsx` | ~0,84 s + 0,5–0,7 s travado | ~0,83 s + ~0,15 s |
| arquivo `.css` | ~0,40 s + ~0,16 s | ~0,39 s + ~0,09 s |

**O que foi feito:**
- consultas do tree-sitter compiladas só no primeiro uso (o LazyVim compilava tudo para saber se existia);
- consultas mais leves para C++ e JS/TS (`treesitter/*.scm`);
- todos os plugins próprios carregam por atalho, comando ou tipo de arquivo;
- comandos externos rodam em segundo plano, e a busca tem limite de tempo;
- linguagens condicionais (só ligam com o programa instalado); verificação de atualizações 1× por dia;
- Neovim extraído do AppImage ([Instalação](15-instalacao-e-manutencao.md#1-neovim)).

**Como medir:**
- `:Lazy profile`: tempo de cada plugin;
- `nvim --startuptime /tmp/st.log arquivo.cpp` e `sort -k2 -rn /tmp/st.log | head`;
- a tela inicial mostra o total ("Neovim carregou X plugins em Y ms").

## Testes e CI

```bash
nvim --headless -u NONE -l tests/run.lua              # tudo
nvim --headless -u NONE -l tests/run.lua servidores   # só uma área
```

O fim mostra `N ok, 0 falha(s) · <sistema>`; com falha, sai com código 1. Roda sem plugins, em qualquer sistema.

Com os plugins (tema, LSP, atalhos e painéis de verdade), também no Linux, macOS e Windows:

```bash
nvim --headless -i NONE init.lua "+luafile tests/config_completa.lua"
```

**O que é testado** (no sistema de verdade):

| Área | O que é conferido |
|---|---|
| Módulos | todos carregam; todo `require`/atalho aponta para um arquivo e função que existem |
| Erros de quem usa | `Esc` no meio, campo vazio, porta "abc" ou 70000, nome repetido, pasta que não existe: explica e pergunta de novo, sem salvar pela metade |
| Portas | saídas gravadas de `ss`, `lsof` e `netstat` (Windows em português) e uma porta aberta de verdade |
| Compartilhar pasta | ataques com `..`, `%2e%2e`, `..\`, `C:\`, `.env`, `.git` e links simbólicos: todos 404 |
| Painel do projeto | erros de gcc/clang, linker, CMake, Maven, Kotlin e Go viram itens com arquivo e linha; nenhuma linha do painel passa da caixa |
| Engenharia reversa | proteções lidas de um programa compilado na hora; hex com ida e volta e `.bak`; descompilador certo para cada tipo |
| Windows/macOS simulados | `mvnw.cmd` via `cmd.exe`, `build\app.exe`, cópia do `compile_commands.json`, `/var` → `/private/var` |
| Placas | o script `bin/esp` nos três sistemas com um `pio` de mentira |
| Guias e manual | todo link, âncora e atalho citado existe; toda página está no índice; tabelas com colunas iguais; guias e manual têm exercícios; toda página do manual é apontada por um guia |

**Testes com Docker** (nada instalado no PC):

| Comando | Faz |
|---|---|
| `bash tests/vps.sh` | sobe um "servidor" com sshd e Docker: SSH, túneis e deploy de ponta a ponta |
| `bash tests/vps.sh bancos [banco]` | publica o `python-api` com cada banco e confere a gravação |
| `bash tests/vps.sh preparar` | simula uma VPS zerada e roda o "Preparar servidor" passo a passo |
| `bash tests/vps.sh escola` | rede que só libera 80/443: SSH e túnel pela 443, e mensagens de erro certas |
| `bash tests/placas.sh` / `placas-real.sh uno` | PlatformIO de verdade em várias distros / neste PC |
| `bash tests/graficos.sh` | compila e roda os templates gráficos numa tela virtual |
| `bash tests/servidores-prontos.sh [template[:banco]]` | sobe cada servidor pronto com cada banco |
| `bash tests/linguagens.sh [nome]` | cria e roda os templates de IA, dados, simulação, Julia, R, Assembly, Rust, Zig |
| `bash tests/dockerfiles.sh` | monta cada Dockerfile e espera o `HEALTHCHECK` ficar `healthy` |

Também: `tests/celular.lua` (visto do celular, num container Termux),
`tests/termux-servidor.sh` (no próprio celular: rede, SSH, sites, túnel) e
`NVIM_TESTE_INTERNET=1 … run.lua compartilhar` (link da internet de verdade). O que
ainda falta testar está em `TESTES_PENDENTES.txt`.

**CI no GitHub:** roda os testes no Ubuntu, macOS e Windows (mais o `DevCheck --list`
de cada um) a cada push que muda código, testes ou templates; mudar só a
documentação não gasta minutos. Resultado na aba **Actions**; para rodar à mão,
Actions → *portabilidade* → **Run workflow**. O selo no topo do README
mostra a situação de agora.

O workflow *mason* faz o papel de uma máquina nova: abre o Neovim com o Mason vazio, espera
ele instalar tudo sozinho e confere, num arquivo de cada linguagem, se o servidor liga, se
formata e se aponta erros (`tests/mason.lua`). Baixa ~1,5 GB por sistema, então só roda quando
muda a tabela de ferramentas ou os plugins, ou à mão. Uma ferramenta que saiu do ar no site
dela também reprova aqui; o motivo aparece logo abaixo da falha.

Se o GitHub avisar de Node.js em desuso numa action, troque a versão dela em
`.github/workflows/portabilidade.yml` pela mais nova; não afeta os testes.

## Pratique

- [ ] Crie um atalho seu pela [receita](#receita-um-atalho-seu-do-zero)
- [ ] Mude uma cor em `M.palette`, veja o resultado e desfaça
- [ ] Meça a abertura com `:Lazy profile` e ache o plugin mais lento
- [ ] Rode os testes de uma área: `nvim --headless -u NONE -l tests/run.lua interface`

> [!TIP]
> **A fundo, no manual:** [GitHub Actions](../manual/servidores/07-github-actions.md) · [Git](../manual/editor/04-git.md)

---

[← Anterior: Instalação e manutenção](15-instalacao-e-manutencao.md) · [Índice](00-indice.md) · [Próximo: Quando algo dá errado →](17-quando-algo-da-errado.md)
