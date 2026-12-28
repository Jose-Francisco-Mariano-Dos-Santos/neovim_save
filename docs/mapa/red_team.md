# Mapa: red_team

<!-- Gerado por scripts/mapa.lua. Não edite: mude o código e gere de novo. -->

[Índice](00-indice.md)

## `lua/custom/red_team/init.lua`

RED TEAM · ferramentas de teste de intrusão (TUIs e consoles). Reúne utilitários conhecidos e de código aberto, agrupados por objetivo, mostrando quais já estão neste PC e instalando os que faltam SEMPRE de fonte oficial: o gerenciador de pacotes do sistema, o `go`/`cargo`/`pipx` ou o instalador do…

- **Quem usa:** `lua/custom/base/inicializacao.lua`, `lua/plugins/red_team.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/janela_de_lista.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/servidores/executar_com_previa.lua`
- **Testes que citam:** `tests/red_team.lua`
- **Funções públicas:**
  - `install_cmd(t, sys)`: Comando oficial para instalar `t` NESTE sistema (nil = não há caminho aqui).
  - `status(t, sys)`
  - `run_cmd(t)`: como abrir a ferramenta quando já está instalada
  - `repo_url(t)`: endereço do repositório oficial, para conferir o código
  - `each(fn)`: Percorre as seções na ordem da tela, chamando fn(section_title, tool, id).
  - `counts()`: quantas das ferramentas listadas já estão neste PC
  - `report()`: Relatório em texto (markdown) do que está pronto e do que falta, por seção.
  - `show_report()`: Mostra o relatório de M.report() numa janela de leitura (markdown).
  - `open()`
  - `lint()`: Confere o modelo de dados e devolve a lista de problemas (vazia = tudo certo).
