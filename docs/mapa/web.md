# Mapa: web

<!-- Gerado por scripts/mapa.lua. Não edite: mude o código e gere de novo. -->

[Índice](00-indice.md)

## `lua/custom/web/depurar_no_navegador.lua`

Apoio ao debug no navegador (configurações do nvim-dap em plugins/web.lua)

- **Quem usa:** `lua/plugins/web.lua`
- **Depende de:** `lua/custom/web/live_server.lua`
- **Testes que citam:** `tests/web.lua`
- **Funções públicas:**
  - `chrome()`: Caminho de um navegador baseado em Chromium, se houver
  - `firefox()`: Caminho do Firefox, se houver
  - `web_root()`
  - `default_url()`: URL provável do servidor de desenvolvimento do projeto
  - `ask_url()`: Pergunta a URL (valor padrão detectado); usado como função no dap.

## `lua/custom/web/live_server.lua`

LIVE SERVER (clone do "Live Server" do VS Code, sem npm)

- **Quem usa:** `lua/custom/base/inicializacao.lua`, `lua/custom/servidores/seguranca/init.lua`, `lua/custom/web/depurar_no_navegador.lua`, `lua/plugins/web.lua`
- **Depende de:** `lua/custom/base/sistema_operacional.lua`, `lua/custom/servidores/compartilhar/init.lua`, `lua/custom/servidores/compartilhar/servidor_pasta.lua`, `lua/custom/servidores/seguranca/acessos_abertos.lua`, `lua/custom/servidores/seguranca/porta_temporaria.lua`
- **Testes que citam:** `tests/base.lua`, `tests/celular.lua`, `tests/web.lua`
- **Funções públicas:**
  - `serve_client(client, remote)`
  - `notify_clients(kind)`
  - `url(file)`
  - `start(root, no_open)`
  - `stop()`
  - `stop_lan()`
  - `start_lan(ttl)`: liga o Live Server (se preciso) e o mostra na rede local por `ttl` segundos (nil = sem prazo)
  - `lan_toggle()`: \<leader>Wl: pergunta o prazo e mostra na rede local (de novo: tira da rede)
  - `toggle()`
  - `open()`
  - `status()`: Componente para a lualine

## `lua/custom/web/requisicoes_http.lua`

Coleção de requisições HTTP por projeto (arquivos .http do kulala)

- **Quem usa:** `lua/custom/base/inicializacao.lua`, `lua/plugins/web.lua`
- **Depende de:** nenhum módulo da config
- **Testes que citam:** `tests/web.lua`
- **Funções públicas:**
  - `root()`
  - `scan(root)`
  - `base_url(root)`: porta provável do servidor
  - `generate()`: Gera/atualiza http/api.http com as rotas do projeto
  - `open()`: Abre um arquivo da coleção (ou cria um novo)
