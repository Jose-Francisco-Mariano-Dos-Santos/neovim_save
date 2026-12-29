# Mapa: interface

<!-- Gerado por scripts/mapa.lua. Não edite: mude o código e gere de novo. -->

[Índice](00-indice.md)

## `lua/custom/interface/atalhos/grupos.lua`

ATALHOS · GRUPOS: fonte única dos nomes/ícones/cores dos grupos de atalho e da tradução dos rótulos. Usado pelo painel próprio (init.lua). É o mesmo conteúdo que antes vivia na configuração do which-key (lua/plugins/aparencia.lua).

- **Quem usa:** `lua/custom/interface/atalhos/init.lua`
- **Depende de:** `lua/custom/interface/atalhos/rotulos.lua`
- **Testes que citam:** `tests/atalhos.lua`
- **Funções públicas:**
  - `setup_highlights()`: define os grupos de destaque AtalhosXxx (chamado uma vez no setup)
  - `hl(color)`: grupo de destaque da cor de um grupo ("cyan" → "AtalhosCyan")
  - `label(desc)`: tradução curta do rótulo (reaproveita a tabela já existente)

## `lua/custom/interface/atalhos/init.lua`

ATALHOS · PAINEL PRÓPRIO (substitui o which-key para o menu do \<leader>). Em Lua puro: ao apertar \<leader>, abre um painel com as continuações; cada tecla vai filtrando até chegar num atalho, que é então executado. Sem plugin, sem binário — roda igual em Linux, macOS e Windows.

- **Quem usa:** `lua/config/autocmds.lua`
- **Depende de:** `lua/custom/interface/atalhos/grupos.lua`
- **Testes que citam:** `tests/atalhos.lua`
- **Funções públicas:**
  - `open(opts)`
  - `_collect(prefix, mode)`: expostos para os testes (tests/atalhos.lua)
  - `setup(opts)`: Setup

## `lua/custom/interface/atalhos/no_lugar_do_which_key.lua`

Substituto mínimo do which-key (desligado em lua/plugins/atalhos.lua) para os extras do LazyVim que chamam `require("which-key").add` sem conferir se ele existe, como o de Java: sem isto, o erro interrompia o resto da preparação (debug e testes). Só registra os atalhos.

- **Quem usa:** `lua/plugins/java.lua`
- **Depende de:** nenhum módulo da config
- **Testes que citam:** `tests/atalhos.lua`
- **Funções públicas:**
  - `add(spec, parent)`: aceita o mesmo formato: { "tecla", ação, desc=, mode=, buffer= }, com listas aninhadas
  - `setup()`: entra só quando o which-key de verdade não está ligado

## `lua/custom/interface/atalhos/rotulos.lua`

Rótulos do painel de atalhos (lua/custom/interface/atalhos/) em português e curtos (até ~29 colunas, para caber na coluna sem cortar). O nome do arquivo vem de quando o painel era o which-key. Só muda o TEXTO exibido no painel: os atalhos e as descrições originais (usadas no picker de keymaps, :map…

- **Quem usa:** `lua/custom/interface/atalhos/grupos.lua`
- **Depende de:** nenhum módulo da config
- **Testes que citam:** nenhum pelo nome

## `lua/custom/interface/contador_de_busca.lua`

Contador de busca [atual/total] numa etiqueta flutuante logo acima do resultado encontrado (em vez do canto da tela / fim da linha).

- **Quem usa:** `lua/custom/base/inicializacao.lua`
- **Depende de:** nenhum módulo da config
- **Testes que citam:** nenhum pelo nome
- **Funções públicas:**
  - `close()`
  - `show()`
  - `setup()`

## `lua/custom/interface/guias.lua`

GUIAS: páginas "como fazer" por objetivo (docs/guias/*.md desta config), do zero ao resultado, com ideias de como mostrar o que foi feito.

- **Quem usa:** `lua/custom/base/inicializacao.lua`, `lua/plugins/projetos.lua`
- **Depende de:** nenhum módulo da config
- **Testes que citam:** `tests/interface.lua`
- **Funções públicas:**
  - `list()`: os guias, em ordem (nomes de arquivo)
  - `manual_list()`: as páginas do manual, o índice primeiro (caminho a partir de docs/manual/: "rede/02-tuneis.md")
  - `open(name)`: abre um guia (sem nome = o índice) numa aba nova
  - `manual(name)`: abre uma página do manual (sem nome = o índice) numa aba nova

## `lua/custom/interface/links_markdown.lua`

Seguir links markdown com o cursor em cima: [texto](#secao) título deste arquivo [texto](outra.md#secao) outro arquivo (caminho relativo a este) [texto](main.cpp#L42) linha 42 (também main.cpp:42) [texto](exercicios/01-x/) pasta [texto](https://...) navegador Âncoras no padrão do GitHub: "## Por qu…

- **Quem usa:** `lua/custom/base/inicializacao.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`
- **Testes que citam:** `tests/interface.lua`
- **Funções públicas:**
  - `at(line, col)`: Destino do link markdown que contém a coluna `col` (1-based), ou nil
  - `slug(text)`: Âncora de um título, como o GitHub gera
  - `heading(lines, anchor)`: Linha (1-based) do título com essa âncora em `lines`, ou nil
  - `parse(target, base_dir)`: Divide o destino em { url } ou { path, line, anchor }
  - `follow(target)`: Segue `target` a partir do buffer atual. Devolve false se não deu.
  - `under_cursor()`: Link sob o cursor; se houver, segue e devolve true
  - `setup()`

## `lua/custom/interface/paineis_ide.lua`

PAINÉIS DE IDE: as janelas de ferramenta com a posição e as teclas do JetBrains, usando o que a config já tem. A mesma tecla abre e fecha.

- **Quem usa:** `lua/plugins/aparencia.lua`
- **Depende de:** `lua/custom/codigo/painel_do_projeto.lua`
- **Testes que citam:** `tests/config_completa.lua`, `tests/interface.lua`
- **Funções públicas:**
  - `project()`
  - `problems()`
  - `structure()`
  - `run()`
  - `debug()`
  - `git()`
  - `terminal()`
  - `keys()`: atalhos no formato do lazy.nvim (lua/plugins/aparencia.lua)

## `lua/custom/interface/tabelas_markdown.lua`

Tabelas markdown dentro de comentários (e docstrings) de qualquer linguagem, desenhadas com bordas e colunas alinhadas:

- **Quem usa:** `lua/custom/base/inicializacao.lua`
- **Depende de:** nenhum módulo da config
- **Testes que citam:** `tests/interface.lua`
- **Funções públicas:**
  - `cells(s)`: Divide "| a | b \| c |" em { "a", "b \| c" } (a barra escapada não divide)
  - `delimiter(s)`: Alinhamento de cada coluna pela linha separadora, ou nil se não for uma
  - `split(line)`: " // | a |" → " // ", "| a |". O que vem antes da barra precisa parecer
  - `find(lines, is_comment)`: Acha as tabelas em `lines` (0-based nas linhas devolvidas).
  - `layout(b)`: Linhas desenhadas de uma tabela: { top, header, sep, row..., bottom },
  - `update(buf)`
  - `setup()`

## `lua/custom/interface/tela_inicial.lua`

Tela inicial (snacks.dashboard) em seções sem moldura: título + régua fina, uma linha em branco entre seções. painel 1: Projeto e Menu painel 2: Recentes, Projetos e Máquina Em janela estreita o snacks empilha o painel 2 embaixo do 1. Regras do desenho: o que se usa para agir (menu, recentes) tem í…

- **Quem usa:** `lua/plugins/aparencia.lua`
- **Depende de:** `lua/custom/base/sistema_operacional.lua`, `lua/custom/projetos/templates.lua`
- **Testes que citam:** nenhum pelo nome
- **Funções públicas:**
  - `project()`: Projeto: onde estou (pasta e tipo), ramo, último commit e situação do remoto
  - `machine()`: Máquina: memória e disco (barra), rede, portas abertas à rede e Docker.
  - `menu()`: Menu: uma linha por atalho (ícone, descrição e a tecla à direita)
  - `recent()`: Recentes: teclas 1, 2, 3...
  - `projects()`: Projetos: as teclas continuam a contagem de Recentes
  - `startup()`: rodapé: "⚡ Neovim carregou 4/52 plugins em 140ms" (versão em PT do section "startup")
  - `keys()`

## `lua/custom/interface/tema_jetbrains.lua`

TEMA JETBRAINS: as cores da interface escura das IDEs da JetBrains (a "New UI") aplicadas sobre o tokyonight, que já é carregado: só troca a paleta, sem plugin novo e sem custo na abertura.

- **Quem usa:** `lua/plugins/aparencia.lua`
- **Depende de:** nenhum módulo da config
- **Testes que citam:** `tests/interface.lua`
- **Funções públicas:**
  - `is_transparent()`
  - `opts()`: opções do tokyonight
  - `toggle_transparent()`
  - `lualine()`: barra de status plana, uma cor só, como a do JetBrains
  - `bufferline()`: abas planas; a ativa tem o traço azul embaixo
