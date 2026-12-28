# Mapa: arsenal

<!-- Gerado por scripts/mapa.lua. Não edite: mude o código e gere de novo. -->

[Índice](00-indice.md)

## `lua/custom/arsenal/blue_team.lua`

BLUE TEAM: o catálogo de defesa (só dados). Auditar e endurecer o PC, detectar invasão, vigiar a rede, ler logs, forense e segurança do próprio código. Os campos de cada ferramenta estão explicados em catalogo.lua.

- **Quem usa:** ninguém pelo nome inteiro
- **Depende de:** nenhum módulo da config
- **Testes que citam:** nenhum pelo nome

## `lua/custom/arsenal/catalogo.lua`

CATÁLOGO DO ARSENAL: junta os times (red_team.lua, blue_team.lua) e sabe percorrer e conferir a lista de cada um. Não instala nem abre nada.

- **Quem usa:** `lua/custom/arsenal/init.lua`, `lua/custom/arsenal/relatorio.lua`
- **Depende de:** nenhum módulo da config
- **Testes que citam:** `tests/arsenal.lua`
- **Funções públicas:**
  - `get(id)`: catálogo de um time: { id, title, key, accent, notice, sections, tools }
  - `each(team, fn)`: Percorre as categorias na ordem da tela, chamando fn(categoria, ferramenta, id).
  - `lint(team)`: Confere o catálogo de um time e devolve os problemas (vazio = tudo certo).

## `lua/custom/arsenal/init.lua`

ARSENAL: o painel das ferramentas de segurança. O mesmo painel serve ao Red Team (atacar com autorização) e ao Blue Team (defender); \<Tab> troca de time. Mostra o que já está neste PC, abre, e instala o que falta sempre com prévia do comando. Este arquivo é só a tela e as teclas:

- **Quem usa:** `lua/custom/base/inicializacao.lua`, `lua/plugins/arsenal.lua`
- **Depende de:** `lua/custom/arsenal/catalogo.lua`, `lua/custom/arsenal/instalacao.lua`, `lua/custom/arsenal/relatorio.lua`, `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/janela_de_lista.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/servidores/executar_com_previa.lua`
- **Testes que citam:** `tests/arsenal.lua`
- **Funções públicas:**
  - `open(id)`: Abre o painel de um time.
  - `command(id, arg)`: Comandos :RedTeam e :BlueTeam: sem argumento abre o painel; "report", o relatório.

## `lua/custom/arsenal/instalacao.lua`

INSTALAÇÃO DO ARSENAL: o que já está neste PC e como instalar o que falta, SEMPRE de fonte oficial: gerenciador de pacotes, go/cargo/pipx/gem/npm ou o instalador do próprio projeto. Só decide: quem mostra a prévia e roda é o painel (init.lua).

- **Quem usa:** `lua/custom/arsenal/init.lua`, `lua/custom/arsenal/relatorio.lua`
- **Depende de:** `lua/custom/base/sistema_operacional.lua`
- **Testes que citam:** `tests/arsenal.lua`
- **Funções públicas:**
  - `options(t, sys)`: Jeitos oficiais de instalar `t` neste sistema: primeiro os que já dá para
  - `install_cmd(t, sys)`: Comando oficial para instalar `t` NESTE sistema (nil = não há caminho aqui) e
  - `find(t)`: Caminho do executável de `t` no PATH, ou nil. Com `native`, pula scripts
  - `status(t, sys)`: Estado da ferramenta: pronta, dá para instalar, ou sem instalação aqui.
  - `run_cmd(t)`: Linha de shell que abre `t`. Usa o caminho completo do executável: o `sudo`
  - `only_help(t)`: a ferramenta só mostra a ajuda e termina (não tem tela própria)
  - `repo_url(t)`: endereço do repositório oficial, para conferir o código

## `lua/custom/arsenal/red_team.lua`

RED TEAM: o catálogo de ataque (só dados), na ordem de um teste: reconhecer, entrar, avançar. Os campos de cada ferramenta estão explicados em catalogo.lua.

- **Quem usa:** ninguém pelo nome inteiro
- **Depende de:** nenhum módulo da config
- **Testes que citam:** nenhum pelo nome

## `lua/custom/arsenal/relatorio.lua`

RELATÓRIO DO ARSENAL: quantas ferramentas de um time estão prontas neste PC e a lista, por categoria, do que está instalado e do que falta.

- **Quem usa:** `lua/custom/arsenal/init.lua`
- **Depende de:** `lua/custom/arsenal/catalogo.lua`, `lua/custom/arsenal/instalacao.lua`, `lua/custom/servidores/executar_com_previa.lua`
- **Testes que citam:** `tests/arsenal.lua`
- **Funções públicas:**
  - `counts(team)`: Quantas ferramentas do time já estão neste PC.
  - `report(team)`: Relatório em markdown do que está pronto e do que falta, por categoria.
  - `show(team)`: Mostra o relatório numa janela de leitura (markdown).
