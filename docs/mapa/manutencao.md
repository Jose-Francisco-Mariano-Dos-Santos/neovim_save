# Mapa: manutencao

<!-- Gerado por scripts/mapa.lua. Não edite: mude o código e gere de novo. -->

[Índice](00-indice.md)

## `lua/custom/manutencao/devcheck.lua`

DEVCHECK — tudo o que esta config precisa fora do Neovim

- **Quem usa:** `lua/custom/base/inicializacao.lua`, `lua/custom/rede/chisel.lua`
- **Depende de:** nenhum módulo da config
- **Testes que citam:** `tests/devcheck.lua`, `tests/macos.lua`, `tests/placas.lua`
- **Funções públicas:**
  - `manager()`
  - `pm_functions(pm)`: Parte do script que escolhe, entre as alternativas, o pacote que existe (Linux)
  - `extra_dirs()`: Pastas onde os instaladores (deste arquivo, do sistema ou de outros) põem
  - `where(bin)`: Onde está `bin`: no PATH, ou numa das pastas de M.extra_dirs()
  - `container_engine()`: docker ou podman (o laboratório Linux usa qualquer um)
  - `found(tool)`
  - `first(pkg)`: "a|b c" → "a c": a primeira alternativa de cada pacote (para mostrar/copiar)
  - `pkg_for(tool, pm)`
  - `script_for(tool)`: instalador próprio deste sistema (script bash no Linux/mac, PowerShell no Windows)
  - `visible(tool)`: a ferramenta aparece neste sistema? (as do laboratório aparecem em todos)
  - `status(later)`: `later`: não espera as checagens demoradas (check_later): elas vêm com checking = true
  - `install_script(tools)`: Script bash que instala as ferramentas pedidas
  - `manual_for(tool)`: como instalar à mão (texto) quando não há pacote neste sistema
  - `pending_for(tool)`: já instalado, mas ainda não vale (ex.: grupo novo antes de sair e entrar na sessão)
  - `install_script_other(tools, pm)`: macOS (Homebrew + instaladores bash) e Windows (winget + instaladores PowerShell).
  - `how(tool, pm, short)`: Como conseguir a ferramenta que falta (texto curto, igual na janela e no terminal)
  - `offpath_hint(dir)`: aviso para o que foi achado numa pasta fora do PATH
  - `refresh_path(registry)`: Depois de instalar: o PATH desta sessão passa a ver o que acabou de entrar
  - `window_lines(status, pm)`: Janela dentro do Neovim (:DevCheck)
  - `open()`
  - `run_install(chosen, pm, flags)`: mostra o script, pergunta e roda; depois confere de novo
  - `cli(args)`

## `lua/custom/manutencao/espaco_em_disco.lua`

ESPAÇO (:Espaco): quanto cada parte do ambiente ocupa no disco, com remoção item a item. Nada é apagado sem confirmar.

- **Quem usa:** `lua/custom/base/inicializacao.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/janela_de_lista.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/codigo/ferramentas_de_linguagem.lua`
- **Testes que citam:** `tests/espaco.lua`, `tests/telas.lua`
- **Funções públicas:**
  - `human(bytes)`: 1536 → "1,5 KB" (vírgula decimal; uma casa só a partir de GB e abaixo de 10)
  - `parse_size(text)`: tamanho como o Docker escreve ("3.81GB", "94.4MB", "2.405MB", "0B") → bytes
  - `cache_paths(c)`: o que medir e apagar de um cache: a pasta inteira ou, com `keep`, só o resto dela
  - `delete_cache(c)`: apaga o cache → true | false (sobrou alguma coisa)
  - `sizes(paths, cb)`: tamanho em bytes de várias pastas de uma vez → cb({ [caminho] = bytes })
  - `mason_wanted()`: pacotes do Mason que voltam sozinhos (pedidos pela config/extras do LazyVim)
  - `collect(cb)`: Junta tudo → cb(data). Cada parte roda em paralelo; o que falhar vem vazio.
  - `lines(data)`: data → linhas, item de cada linha, destaques
  - `removal(x)`: pergunta e comando de remoção de cada tipo de item (nil = não se remove daqui)
  - `open()`
