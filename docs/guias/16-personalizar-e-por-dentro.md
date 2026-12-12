# Personalizar e por dentro

[← Índice](00-indice.md)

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
| `docs/guias/` | estes guias |
| `ts/`, `queries/` | consultas do tree-sitter (desempenho e refatoração em Go) |
| `bin/` | scripts usados fora do Neovim (`esp`) |
| `tests/` | testes automáticos |

```text
~/.config/nvim
├── init.lua                     só chama lua/config/lazy.lua
├── lazyvim.json / lazy-lock.json  extras do LazyVim / versões exatas dos plugins
├── docs/
│   ├── ARQUITETURA.md           onde fica cada coisa + convenções
│   ├── guias/                   guias "como fazer" (:Guias, <leader>Ug)
│   └── TESTES_PENDENTES.txt     o que ainda falta testar
├── lua/
│   ├── config/                  lazy.lua (bootstrap), options.lua (chama custom/base/setup.lua)
│   ├── plugins/                 ui, editor, disable, noice, refactor, ai, codigo, cmake, esp,
│   │                            java, cloud, servidores, web, projetos, banco, markdown, reverso
│   └── custom/
│       ├── base/                os (Linux/macOS/Windows), ui (perguntas/avisos), lista (telas), setup, cores
│       ├── interface/           dashboard, wk_labels, searchcount, tabelas, links, guias
│       ├── codigo/              painel, runner, cmake, esp, cpp, ai, aprender, banco
│       ├── projetos/            templates, snippets, uteis
│       ├── web/                 liveserver, browser, requests
│       ├── reverso/             engenharia reversa (índice no init.lua)
│       ├── manutencao/          devcheck (dependências do sistema, script avulso), espaco (disco)
│       ├── rede/                VPN, Tor, hotspot, chisel, saída para a internet
│       └── servidores/          painel, ssh, rede, monitor, túneis, este_pc/, seguranca/,
│                                compartilhar/, publicar/
├── templates/<categoria>/       templates de arquivo e de projeto (.tree)
├── snippets/<filetype>.json     snippets (formato VS Code)
└── tests/                       run.lua + um arquivo por área; vps.sh = servidor de teste
```

## Desfazer ou mudar cada personalização

| Quero… | Onde |
|---|---|
| reativar um plugin desligado | apagar a linha dele em `lua/plugins/disable.lua` |
| voltar o `vim-dadbod` | em `lua/plugins/banco.lua`, apagar os três `enabled = false` e o spec do blink.cmp |
| fundo sólido no tema | `transparent = false` em `lua/plugins/ui.lua` |
| outro tema | `<leader>uC` para experimentar; fixe em `lua/plugins/ui.lua` |
| nome, ícone ou cor de um grupo de atalhos | tabela `M.groups` em `lua/custom/interface/atalhos/grupos.lua` (cores: azure, blue, cyan, green, grey, orange, purple, red, yellow) |
| texto de um atalho no painel | `lua/custom/interface/wk_labels.lua` (até ~29 colunas para caber); apagar a linha volta ao original |
| trocar o painel de atalhos pelo which-key (padrão do LazyVim) | apagar `lua/plugins/atalhos.lua` e o bloco do painel em `lua/config/autocmds.lua` |
| voltar a tela inicial do LazyVim | apagar o bloco do dashboard (`folke/snacks.nvim`) em `ui.lua` |
| mudar uma seção da tela inicial | a função dela (`M.project`, `M.menu`, `M.recent`, `M.projects`, `M.machine`) em `lua/custom/interface/dashboard.lua`; a ordem é a lista `sections` em `ui.lua` |
| tirar LSPs/CMake da barra | bloco `lualine` em `ui.lua` |
| contador de busca no canto (padrão) | apagar `lua/plugins/noice.lua` e a linha do `searchcount` em `lua/custom/base/setup.lua` |
| voltar as cores completas do C++ | apagar a chamada `slim_cpp_highlights()` em `setup.lua` |
| voltar as consultas originais do tree-sitter | apagar o bloco "Tree-sitter: queries de injeção enxutas" em `setup.lua` |
| religar o luarocks do lazy | apagar `rocks = { enabled = false }` em `lua/config/lazy.lua` |
| núcleos usados pelo clangd/CMake | `lua/custom/base/cores.lua` |
| autor e e-mail dos templates | criar `lua/uteis.lua` com `return { author = "...", email = "..." }` |
| um atalho seu | `lua/config/keymaps.lua` (ex.: `vim.keymap.set("n", "<leader>Uh", "<cmd>echo 'oi'<cr>", { desc = "Diz oi" })`) |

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
   ideias para mostrar → rodapé de navegação.
2. Ponha o link no `00-indice.md` e ajuste o rodapé do guia anterior.
3. `nvim --headless -u NONE -l tests/run.lua interface` confere links, âncoras,
   atalhos citados e o índice.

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
- consultas mais leves para C++ e JS/TS (`ts/*.scm`);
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
| Guias | todo link e âncora existe, todo atalho citado existe, todo guia está no índice |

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
Actions → *portabilidade* → **Run workflow**. Situação atual: ✔ Ubuntu · ✔ macOS · ✔ Windows.

Se o GitHub avisar de Node.js em desuso numa action, troque a versão dela em
`.github/workflows/portabilidade.yml` pela mais nova; não afeta os testes.

---

[← Anterior: Instalação e manutenção](15-instalacao-e-manutencao.md) · [Índice](00-indice.md) · [Próximo: Quando algo dá errado →](17-quando-algo-da-errado.md)
