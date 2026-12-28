# Mapa: rede

<!-- Gerado por scripts/mapa.lua. Não edite: mude o código e gere de novo. -->

[Índice](00-indice.md)

## `lua/custom/rede/chisel.lua`

REDE · CHISEL: túnel TCP/HTTP por cima de HTTP(S). Quando a rede bloqueia SSH e até o cloudflared, o chisel costuma passar porque parece tráfego web comum. Precisa de um SERVIDOR chisel seu (numa VPS pública): no servidor: chisel server --port 8080 --reverse neste PC: chisel client https://vps:8080…

- **Quem usa:** `lua/custom/rede/init.lua`, `lua/custom/rede/publicar_de_qualquer_rede.lua`, `lua/custom/servidores/compartilhar/init.lua`, `lua/custom/servidores/este_pc/acesso_remoto.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/janela_de_lista.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/manutencao/devcheck.lua`, `lua/custom/servidores/executar_com_previa.lua`, `lua/custom/servidores/seguranca/acessos_abertos.lua`
- **Testes que citam:** `tests/compartilhar.lua`, `tests/este_pc.lua`, `tests/rede.lua`, `tests/telas.lua`
- **Funções públicas:**
  - `bin()`
  - `ensure(cb)`
  - `server()`: servidor chisel salvo (usado pela cascata de Compartilhar) ou nil
  - `stop(server_url, remote_port, local_port)`: fecha um reverse tunnel específico (usado pelo close de Compartilhar)
  - `client_reverse(server_url, remote_port, local_port, cb, on_stop, on_fail)`: reverse tunnel: a `local_port` deste PC vira a `remote_port` do servidor chisel
  - `open()`

## `lua/custom/rede/conexao_atual.lua`

REDE · SAÍDA: como ESTA máquina chega na internet agora — IP público, país, DNS, se há VPN/proxy/Tor ativos e um teste simples de vazamento (o IP visto direto é diferente do IP visto pelo proxy/VPN?). Só leitura: nada aqui muda a rede; quem muda é proxy.lua/vpn.lua/tor.lua.

- **Quem usa:** `lua/custom/rede/init.lua`, `lua/custom/rede/proxy.lua`, `lua/custom/rede/tor.lua`, `lua/custom/rede/vpn.lua`, `lua/plugins/web.lua`
- **Depende de:** `lua/custom/base/acao_segura.lua`, `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/janela_de_lista.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/servidores/executar_com_previa.lua`
- **Testes que citam:** `tests/rede.lua`, `tests/telas.lua`
- **Funções públicas:**
  - `is_vpn_name(name)`: o nome da interface tem cara de VPN?
  - `vpn_from(ifaces)`: das interfaces do sistema (formato do uv.interface_addresses), as que são VPN
  - `vpn_interfaces()`: interfaces ativas com cara de VPN → { {name, ip} }
  - `vpn_in_use(ifaces, exit_ip)`: a VPN por onde a internet sai de verdade: a interface dona do IP `exit_ip`. Uma VPN
  - `exit_ip()`: IP desta máquina na rota para a internet. "Conectar" um UDP só consulta a rota:
  - `local_proxies(cb)`: quais de M.LOCAL estão ligados → cb({ {port, name, tor?} })
  - `proxy_name(url)`: "Tor", "Xray"… se `url` aponta para um dos proxies locais conhecidos
  - `tor_test_cmd(port)`: pergunta ao site do Tor, pela porta `port`, se é Tor mesmo → comando do curl
  - `tor_ip(text)`: resposta do site → IP de saída, ou nil se não passou pelo Tor
  - `env_proxy()`: proxy ativo nas variáveis de ambiente do Neovim (o que proxy.lua liga)
  - `tasks(locals)`
  - `summary(s)`: guardado para as teclas y (copiar IP) e R (copiar relatório)
  - `mac_script(conn, cb)`: MAC aleatório numa conexão salva; a volta devolve o valor que estava gravado → cb(script|nil)
  - `open()`
  - `status()`

## `lua/custom/rede/hotspot.lua`

REDE · HOTSPOT / INTERNET DO CELULAR: quando a rede local bloqueia tudo, a saída mais simples é usar a internet do celular (cabo USB ou Wi-Fi do celular) ou criar um hotspot deste PC. Usa o NetworkManager (nmcli).

- **Quem usa:** `lua/custom/rede/init.lua`, `lua/custom/rede/publicar_de_qualquer_rede.lua`
- **Depende de:** `lua/custom/base/acao_segura.lua`, `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/janela_de_lista.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/servidores/executar_com_previa.lua`
- **Testes que citam:** `tests/rede.lua`, `tests/telas.lua`
- **Funções públicas:**
  - `parse_devices(text)`: saída de `nmcli -t`: campos separados por ":"; dentro deles, ":" vem como "\:" e "\" como "\\"
  - `use_command(d)`: comando que faz a internet sair por `d`. Só no dispositivo, até ele desconectar: a
  - `undo_use(d)`: volta de `use_command`: a placa retoma o que está salvo; ligada agora, desliga
  - `wifi_script(ssid, devs)`: conectar a outro Wi-Fi: sem internet na rede nova, volta para a de antes
  - `hotspot_card(devs)`: qual placa Wi-Fi cria o hotspot: uma livre; senão a conectada, que cai
  - `running(cb)`: hotspots deste PC ligados agora → cb({ {dev, conn} })
  - `stop(after)`: desliga o hotspot e volta para o Wi-Fi que caiu quando ele foi criado
  - `create(after)`: cria o hotspot; se a placa Wi-Fi está em uso, avisa que a conexão cai
  - `open()`

## `lua/custom/rede/init.lua`

REDE · INDEPENDÊNCIA DE CONEXÃO — reúne tudo que trata da SAÍDA desta máquina para a internet: proxy, VPN, Tor, hotspot, chisel, túneis, compartilhar e publicar de qualquer rede. Atalhos em \<leader>ki*.

- **Quem usa:** `lua/custom/base/inicializacao.lua`, `lua/plugins/rede.lua`
- **Depende de:** `lua/custom/rede/chisel.lua`, `lua/custom/rede/conexao_atual.lua`, `lua/custom/rede/hotspot.lua`, `lua/custom/rede/proxy.lua`, `lua/custom/rede/publicar_de_qualquer_rede.lua`, `lua/custom/rede/tor.lua`, `lua/custom/rede/vpn.lua`, `lua/custom/servidores/compartilhar/init.lua`, `lua/custom/servidores/portas_e_rede_local.lua`, `lua/custom/servidores/servicos.lua`, `lua/custom/servidores/tuneis_ssh.lua`
- **Testes que citam:** `tests/rede.lua`
- **Funções públicas:**
  - `open(section)`

## `lua/custom/rede/proxy.lua`

REDE · PROXY (pelo terminal): liga um proxy para os programas que o Neovim abre, escrevendo as variáveis http_proxy/https_proxy/all_proxy/no_proxy. Valem para quem as lê (curl, git por https, npm, pip…). O ssh NÃO lê: deploy, túneis e git por ssh continuam saindo direto. Os perfis ficam salvos em s…

- **Quem usa:** `lua/custom/rede/init.lua`, `lua/custom/rede/tor.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/janela_de_lista.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/rede/conexao_atual.lua`, `lua/custom/servidores/executar_com_previa.lua`, `lua/custom/servidores/seguranca/acessos_abertos.lua`, `lua/custom/servidores/ssh.lua`
- **Testes que citam:** `tests/rede.lua`, `tests/telas.lua`
- **Funções públicas:**
  - `load()`
  - `save(data)`
  - `env_url(url)`: socks5:// → socks5h://: o nome do site também é resolvido pelo proxy (senão o DNS
  - `disable()`
  - `test(url, cb)`: testa um proxy de verdade: curl pelo proxy até o ipify → cb(ok, ip_ou_erro)
  - `enable(url)`: liga o proxy `url` (http://… ou socks5://…) para os processos do Neovim
  - `start_ssh_socks(dest, port, cb)`
  - `run_ssh_socks(dest, port, cb)`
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

REDE · TOR: ligar/desligar o Tor (SOCKS em 127.0.0.1:9050; o da Central e o do Tor Browser ficam na 9150 e também são reconhecidos), usá-lo como proxy do Neovim, pedir uma identidade nova e embrulhar comandos com torsocks. Funciona de três jeitos, conforme o que este PC permite: • usuário → systemc…

- **Quem usa:** `lua/custom/rede/init.lua`
- **Depende de:** `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/janela_de_lista.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/rede/conexao_atual.lua`, `lua/custom/rede/proxy.lua`, `lua/custom/servidores/este_pc/acesso_onion.lua`, `lua/custom/servidores/executar_com_previa.lua`
- **Testes que citam:** `tests/mapa.lua`, `tests/rede.lua`, `tests/telas.lua`
- **Funções públicas:**
  - `modes()`: modos disponíveis NESTE PC (na ordem do menos para o mais invasivo)
  - `command(how, action)`: "newnym" = identidade nova. O jeito certo é o sinal NEWNYM pela porta de
  - `check(cb)`: os Tor ligados neste PC, em qualquer porta → cb({ {port, name, ip?} }); ip só se a
  - `open()`

## `lua/custom/rede/vpn.lua`

REDE · VPN: subir/derrubar WireGuard (wg-quick), OpenVPN e Tailscale. Só mostra o que existe neste PC. Subir/derrubar roda num terminal (wg-quick e openvpn precisam de administrador; o Neovim mostra o comando antes).

- **Quem usa:** `lua/custom/rede/init.lua`, `lua/custom/servidores/este_pc/acesso_remoto.lua`
- **Depende de:** `lua/custom/base/acao_segura.lua`, `lua/custom/base/avisos_e_perguntas.lua`, `lua/custom/base/janela_de_lista.lua`, `lua/custom/base/sistema_operacional.lua`, `lua/custom/rede/conexao_atual.lua`, `lua/custom/servidores/executar_com_previa.lua`
- **Testes que citam:** `tests/rede.lua`, `tests/telas.lua`
- **Funções públicas:**
  - `wg_dirs()`: WireGuard: de onde vêm as configs
  - `parse_conf_list(text)`: "/etc/wireguard/casa.conf\n..." ou "casa.conf\n..." → { "casa" }
  - `parse_wg_links(text)`: saída de `ip -o link show type wireguard` → { "wg0" }
  - `parse_nm_wireguard(text)`: saída de `nmcli -t -f NAME,TYPE,DEVICE connection show` → { {name, on, dev?} } só WireGuard
  - `merge_wg(confs, active, nm)`: junta as fontes numa lista só, sem repetir nome
  - `wg_command(item, action)`: comando que liga/desliga um túnel WireGuard da lista
  - `wg_script(item, action)`: ligar vai protegido (sem internet pela VPN = desliga sozinho); desligar já é a volta
  - `wg_import_script(path, dir)`: importa um .conf. Já existe outro com o mesmo nome: pergunta no terminal (a pasta é só
  - `parse_tailscale(text)`: saída de `tailscale status --json` → { up, ip? }
  - `tailscale_state(cb)`: estado do Tailscale ("tailscale status" → online? IP). Público: reusado pelo
  - `open()`
  - `status()`: lualine: "" ou "󰖂 wg0"
