# Mapa: projetos

<!-- Gerado por scripts/mapa.lua. Não edite: mude o código e gere de novo. -->

[Índice](00-indice.md)

## `lua/custom/projetos/buscar_e_substituir.lua`

PROJETOS · BUSCA: pré-filtro do buscar-e-substituir (\<leader>sr, lua/plugins/editor.lua). A busca usa a regex do Vim, arquivo por arquivo; em projeto grande isso trava. O pré-filtro acha um trecho LITERAL que toda linha casada tem de conter e pede ao rg só os arquivos com esse trecho.

- **Quem usa:** `lua/plugins/editor.lua`
- **Depende de:** nenhum módulo da config
- **Testes que citam:** `tests/rede.lua`
- **Funções públicas:**
  - `literal_seed(pattern)`: O trecho literal mais longo (3+ letras/dígitos/_) que TODA linha casada pela
  - `escape_replace(text)`: texto novo → lado direito do :s///. "&" e "~" são texto (no Vim virariam o trecho

## `lua/custom/projetos/executar_e_compactar.lua`

UTEIS.NVIM Execução de comandos, verificação de dependências e empacotamento (zip/tar/scp). Templates ficam em custom/projetos/templates.lua.

- **Quem usa:** `lua/custom/projetos/templates.lua`, `lua/plugins/projetos.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/codigo/executar_projeto.lua`
- **Testes que citam:** `tests/bancos.lua`, `tests/linguagens.lua`, `tests/projetos.lua`, `tests/servidores_prontos.lua`

## `lua/custom/projetos/snippets.lua`

SNIPPETS PERSONALIZADOS: Arquivos: ~/.config/nvim/snippets/\<filetype>.json (formato VS Code) ~/.config/nvim/snippets/all.json (vale em qualquer arquivo) O blink.cmp já lê essa pasta: digite o prefixo e o snippet aparece no autocomplete. Depois de salvar/remover, o blink é recarregado na hora.

- **Quem usa:** `lua/custom/base/inicializacao.lua`, `lua/plugins/projetos.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`
- **Testes que citam:** `tests/web.lua`
- **Funções públicas:**
  - `load(ft)`: snippets do arquivo. Ausente ou vazio = {}; com erro = nil e o motivo: quem for
  - `save(ft, data)`: grava → true | false. O arquivo só é trocado com o novo inteiro no disco
  - `reload_blink()`: Recarrega o registro de snippets do blink.cmp (inclui arquivos novos)
  - `new(selection)`: Criar
  - `new_from_selection()`: Usado no modo visual
  - `list()`: Listar / inserir / editar / remover

## `lua/custom/projetos/templates.lua`

TEMPLATES: Pasta: ~/.config/nvim/templates/\<categoria>/\<nome> * arquivo comum (ex: cpp/main_hello.cpp) -> template de ARQUIVO * arquivo .tree (ex: projects/react.tree) -> template de ESTRUTURA (manifesto)

- **Quem usa:** `lua/custom/base/inicializacao.lua`, `lua/custom/interface/tela_inicial.lua`, `lua/plugins/projetos.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/codigo/executar_projeto.lua`, `lua/custom/projetos/executar_e_compactar.lua`
- **Testes que citam:** `tests/bancos.lua`, `tests/codigo.lua`, `tests/graficos.lua`, `tests/linguagens.lua`, `tests/projetos.lua`, `tests/servidores_prontos.lua`
- **Funções públicas:**
  - `list()`
  - `pick(filter, on_choice)`: Seletor de templates com preview
  - `apply_to_buffer(item, buf)`: Aplica template de arquivo no buffer atual
  - `create_tree(text, dir, cb)`: Cria a estrutura em `dir`. Se algum arquivo já existe (ex: projeto com o
  - `new()`: Ponto de entrada principal (:Template / \<leader>Tn)
  - `apply()`: :TemplateApply / \<leader>Ta. O modelo toma o lugar do texto inteiro: se já há
  - `to_manifest(paths)`: Gera o texto do manifesto para uma lista de caminhos
  - `save_manifest(paths)`: Salva o manifesto: no buffer atual (se vazio) ou em templates/\<categoria>/\<nome>.tree
  - `export(root)`: :TemplateExport — seletor de pastas e arquivos (Tab marca vários)
