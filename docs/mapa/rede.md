# Mapa: rede

<!-- Gerado por scripts/mapa.lua. Não edite: mude o código e gere de novo. -->

[Índice](00-indice.md)

## `lua/custom/rede/chisel.lua`

REDE · CHISEL: túnel TCP/HTTP por cima de HTTP(S). Quando a rede bloqueia SSH e até o cloudflared, o chisel costuma passar porque parece tráfego web comum. Precisa de um SERVIDOR chisel seu (numa VPS pública): no servidor: chisel server --port 8080 --reverse neste PC: chisel client https://vps:8080…

- **Quem usa:** `lua/custom/rede/init.lua`, `lua/custom/rede/publicar_de_qualquer_rede.lua`, `lua/custom/servidores/compartilhar/init.lua`, `lua/custom/servidores/este_pc/acesso_remoto.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/janela_de_lista.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/manutencao/devcheck.lua`, `lua/custom/servidores/executar_com_previa.lua`, `lua/custom/servidores/seguranca/acessos_abertos.lua`
- **Testes que citam:** `tests/este_pc.lua`, `tests/rede.lua`, `tests/telas.lua`
- **Funções públicas:**
  - `bin()`
  - `ensure(cb)`
  - `server()`: servidor chisel salvo (usado pela cascata de Compartilhar) ou nil
  - `stop(server_url, remote_port, local_port)`: fecha um reverse tunnel específico (usado pelo close de Compartilhar)
  - `client_reverse(server_url, remote_port, local_port, cb, on_stop)`: reverse tunnel: a `local_port` deste PC vira a `remote_port` do servidor chisel
  - `open()`

## `lua/custom/rede/conexao_atual.lua`

REDE · SAÍDA: como ESTA máquina chega na internet agora — IP público, país, DNS, se há VPN/proxy/Tor ativos e um teste simples de vazamento (o IP visto direto é diferente do IP visto pelo proxy/VPN?). Só leitura: nada aqui muda a rede; quem muda é proxy.lua/vpn.lua/tor.lua.

- **Quem usa:** `lua/custom/rede/init.lua`, `lua/custom/rede/vpn.lua`, `lua/plugins/web.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/janela_de_lista.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/servidores/executar_com_previa.lua`
- **Testes que citam:** `tests/rede.lua`, `tests/telas.lua`
- **Funções públicas:**
  - `is_vpn_name(name)`: o nome da interface tem cara de VPN?
  - `vpn_from(ifaces)`: das interfaces do sistema (formato do uv.interface_addresses), as que são VPN
  - `vpn_interfaces()`: interfaces ativas com cara de VPN → { {name, ip} }
  - `env_proxy()`: proxy ativo nas variáveis de ambiente do Neovim (o que proxy.lua liga)
  - `open()`
  - `status()`

## `lua/custom/rede/hotspot.lua`

REDE · HOTSPOT / INTERNET DO CELULAR: quando a rede local bloqueia tudo, a saída mais simples é usar a internet do celular (cabo USB ou Wi-Fi do celular) ou criar um hotspot deste PC. Usa o NetworkManager (nmcli).

- **Quem usa:** `lua/custom/rede/init.lua`, `lua/custom/rede/publicar_de_qualquer_rede.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/janela_de_lista.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/servidores/executar_com_previa.lua`
- **Testes que citam:** `tests/telas.lua`
- **Funções públicas:**
  - `open()`

## `lua/custom/rede/init.lua`

REDE · INDEPENDÊNCIA DE CONEXÃO — reúne tudo que trata da SAÍDA desta máquina para a internet: proxy, VPN, Tor, hotspot, chisel, túneis, compartilhar e publicar de qualquer rede. Atalhos em \<leader>ki*.

- **Quem usa:** `lua/custom/base/inicializacao.lua`, `lua/plugins/rede.lua`
- **Depende de:** `lua/custom/rede/chisel.lua`, `lua/custom/rede/conexao_atual.lua`, `lua/custom/rede/hotspot.lua`, `lua/custom/rede/proxy.lua`, `lua/custom/rede/publicar_de_qualquer_rede.lua`, `lua/custom/rede/tor.lua`, `lua/custom/rede/vpn.lua`, `lua/custom/servidores/compartilhar/init.lua`, `lua/custom/servidores/portas_e_rede_local.lua`, `lua/custom/servidores/servicos.lua`, `lua/custom/servidores/tuneis_ssh.lua`
- **Testes que citam:** `tests/rede.lua`
- **Funções públicas:**
  - `open(section)`

## `lua/custom/rede/proxy.lua`

REDE · PROXY (pelo terminal): liga um proxy para TUDO que o Neovim dispara (vim.system, :terminal, jobs) escrevendo as variáveis de ambiente http_proxy/https_proxy/all_proxy/no_proxy. Os perfis ficam salvos em stdpath("state")/rede_proxy.json.

- **Quem usa:** `lua/custom/rede/init.lua`, `lua/custom/rede/tor.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/janela_de_lista.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/servidores/executar_com_previa.lua`, `lua/custom/servidores/ssh.lua`
- **Testes que citam:** `tests/rede.lua`, `tests/telas.lua`
- **Funções públicas:**
  - `load()`
  - `save(data)`
  - `disable()`
  - `test(url, cb)`: liga o proxy `url` (http://… ou socks5://…) para os processos do Neovim
  - `enable(url)`
  - `start_ssh_socks(dest, port, cb)`: SOCKS local via ssh -D (porta dinâmica no 127.0.0.1)
  - `proxychains_terminal(url)`: proxychains: embrulha um comando para programas que ignoram as variáveis
  - `open()`

## `lua/custom/rede/publicar_de_qualquer_rede.lua`

REDE · PUBLICAR DE QUALQUER REDE: um só lugar para pôr uma app/pasta deste PC na internet, tentando os caminhos do mais simples ao que fura mais bloqueio. A ordem (cascata): 1. cloudflared (link grátis, sem conta) → \<leader>kie 2. pinggy (443) (quando a Cloudflare é bloqueada) → automático no passo…

- **Quem usa:** `lua/custom/rede/init.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/rede/chisel.lua`, `lua/custom/rede/hotspot.lua`, `lua/custom/servidores/compartilhar/init.lua`, `lua/custom/servidores/executar_com_previa.lua`
- **Testes que citam:** `tests/telas.lua`
- **Funções públicas:**
  - `open()`

## `lua/custom/rede/tor.lua`

REDE · TOR: ligar/desligar o Tor (SOCKS em 127.0.0.1:9050), usá-lo como proxy do Neovim, pedir uma identidade nova e embrulhar comandos com torsocks. Funciona de três jeitos, conforme o que este PC permite: • usuário → systemctl --user (não precisa de root; se houver a unit) • sistema → sudo system…

- **Quem usa:** `lua/custom/rede/init.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/janela_de_lista.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/rede/proxy.lua`, `lua/custom/servidores/executar_com_previa.lua`
- **Testes que citam:** `tests/mapa.lua`, `tests/rede.lua`, `tests/telas.lua`
- **Funções públicas:**
  - `modes()`: modos disponíveis NESTE PC (na ordem do menos para o mais invasivo)
  - `command(how, action)`: "newnym" = identidade nova. O jeito certo é o sinal NEWNYM pela porta de
  - `open()`

## `lua/custom/rede/vpn.lua`

REDE · VPN: subir/derrubar WireGuard (wg-quick), OpenVPN e Tailscale. Só mostra o que existe neste PC. Subir/derrubar roda num terminal (wg-quick e openvpn precisam de administrador; o Neovim mostra o comando antes).

- **Quem usa:** `lua/custom/rede/init.lua`, `lua/custom/servidores/este_pc/acesso_remoto.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/janela_de_lista.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/rede/conexao_atual.lua`, `lua/custom/servidores/executar_com_previa.lua`
- **Testes que citam:** `tests/rede.lua`, `tests/telas.lua`
- **Funções públicas:**
  - `wg_dirs()`: WireGuard: de onde vêm as configs
  - `parse_conf_list(text)`: "/etc/wireguard/casa.conf\n..." ou "casa.conf\n..." → { "casa" }
  - `parse_wg_links(text)`: saída de `ip -o link show type wireguard` → { "wg0" }
  - `parse_nm_wireguard(text)`: saída de `nmcli -t -f NAME,TYPE,DEVICE connection show` → { {name, on, dev?} } só WireGuard
  - `merge_wg(confs, active, nm)`: junta as fontes numa lista só, sem repetir nome
  - `wg_command(item, action)`: comando que liga/desliga um túnel WireGuard da lista
  - `wg_import_script(path, dir)`: importa um .conf. Já existe outro com o mesmo nome: pergunta no terminal (a pasta é só
  - `parse_tailscale(text)`: saída de `tailscale status --json` → { up, ip? }
  - `tailscale_state(cb)`: estado do Tailscale ("tailscale status" → online? IP). Público: reusado pelo
  - `open()`
  - `status()`: lualine: "" ou "󰖂 wg0"
