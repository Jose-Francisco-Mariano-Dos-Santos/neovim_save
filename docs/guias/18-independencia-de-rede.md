# Independência de rede e anonimato

[← Índice](00-indice.md)

> **Você vai precisar:** nada para começar (o link pela internet instala o
> `cloudflared` sozinho). Para o resto, `:DevCheck` oferece o que faltar:
> wireguard-tools, openvpn, tailscale, tor, torsocks, proxychains-ng, chisel,
> NetworkManager. Cada atalho só cobra a ferramenta quando você usa.
> **No fim você sabe:** pôr uma app no ar **de qualquer rede** (mesmo escola,
> empresa ou Wi-Fi que bloqueia tudo), fazer o tráfego do editor sair por um
> proxy/VPN/Tor, usar a internet do celular quando a rede não deixa nada passar,
> e conferir por onde a sua máquina está saindo (com teste de vazamento).

Tudo isto vive no subgrupo **`<leader>ki`** ("internet/independência") dentro de
`<leader>k`, e também no comando **`:Rede`**. Aperte `<leader>ki` e **espere**: o
painel mostra as opções. Nada aqui muda a sua rede sem você mandar, e todo
compartilhamento entra na tela de Segurança (`<leader>kz`), com prazo.

## Os atalhos: `<leader>ki`

| Atalho | Faz |
|---|---|
| `<leader>kis` | **Saída**: como esta máquina chega na internet agora (IP direto × via proxy), país/provedor, DNS, VPN/Tor ativos, **teste de vazamento** e **MAC aleatório** |
| `<leader>kiP` | **Publicar de qualquer rede** (cascata: cloudflared → pinggy → chisel → celular) |
| `<leader>kip` | **Proxy do terminal**: perfis http/socks5, SOCKS via `ssh -D`, `proxychains` |
| `<leader>kiv` | **VPN**: WireGuard, OpenVPN, Tailscale (subir/derrubar, status, importar) |
| `<leader>kio` | **Tor**: SOCKS 9050, identidade nova, `torsocks`, usar como proxy do editor |
| `<leader>kih` | **Hotspot / internet do celular**: trocar a saída, criar hotspot |
| `<leader>kic` | **Chisel**: túnel TCP sobre HTTP(S), passa onde SSH e cloudflared são bloqueados |
| `<leader>kit` | **Túneis SSH** (porta de um servidor → local) |
| `<leader>kie` | **Compartilhar** pasta ou app ([Publicar](06-publicar.md#compartilhar-uma-pasta)) |
| `<leader>kin` | **Rede local**: IPs, gateway, DNS, IP público |
| `<leader>kif` | **Firewall** deste PC (ufw) |

Na barra de status aparece `󰖂 wg0` (VPN) ou `󰖟 proxy` quando a sua saída **não**
é direta — um lembrete de que o tráfego está passando por algum lugar.

## Pôr uma app no ar de qualquer rede

A ideia é sempre conseguir mostrar a sua app, do mais simples ao que fura mais
bloqueio. Rode a app (ex.: `<leader>rr`) e depois `<leader>kiP` (ou
`<leader>kie` → App). A cascata tenta, nesta ordem:

| Passo | O que é | Quando entra |
|---|---|---|
| 1. **cloudflared** | link `https://….trycloudflare.com`, grátis, sem conta | sempre primeiro |
| 2. **pinggy (porta 443)** | link reserva por SSH na 443 | a rede bloqueia a porta 7844 da Cloudflare (escola/empresa) |
| 3. **chisel** | túnel por cima de HTTP(S) para um servidor **seu** | até o link reserva é bloqueado |
| 4. **celular** | trocar a saída para o hotspot do telefone | a rede não deixa **nada** sair |

Tudo tem prazo e aparece em Segurança (`<leader>kz`), que mostra **por qual
caminho** ficou no ar ("internet · chisel"). Para algo ficar **sempre** no ar,
use uma VPS: [Publicar](06-publicar.md) (`<leader>kw`).

### Chisel: seu próprio ponto de saída

Quando a rede bloqueia SSH e o cloudflared, o chisel costuma passar porque
parece tráfego web. Precisa de uma VPS sua rodando o servidor:

```
# na VPS (uma vez):
chisel server --port 8080 --reverse
```

No `<leader>kic`: tecla `S` grava a URL (`https://suavps:8080`), `A` abre o túnel
(porta da sua app → porta no servidor). O binário se instala sozinho em
`~/.local/bin` se faltar.

## Fazer o editor sair por um proxy: `<leader>kip`

Liga um proxy para **tudo** que o Neovim dispara (terminal, deploy, git, curl),
escrevendo `http_proxy`/`https_proxy`/`all_proxy`. Perfis:

| Tipo | Exemplo | Para quê |
|---|---|---|
| `http://host:porta` | `http://127.0.0.1:8080` | proxy HTTP comum |
| `socks5://host:porta` | `socks5://127.0.0.1:9050` | SOCKS (ex.: o Tor) |
| `ssh://usuário@host` | eu crio com `ssh -D` | SOCKS seguro por um servidor seu |

Teclas na tela: `A` novo perfil · `Enter` liga · `x` desliga · `t` **testa** (mostra
por qual IP você sai) · `e` edita o `no_proxy` · `p` roda um comando por
`proxychains` (para programas que ignoram as variáveis). Ao ligar, o editor
confere sozinho se o proxy responde e avisa se não — assim você não fica com todo
comando falhando em silêncio.

## VPN: `<leader>kiv`

Mostra só o que existe no seu PC e sobe/derruba num terminal (com o comando à
vista antes, porque WireGuard e OpenVPN pedem administrador):

- **WireGuard** — lista as configs de `/etc/wireguard`; `Enter` liga/desliga;
  `A` importa um `.conf` (se já houver outro com o mesmo nome, pergunta e guarda o antigo).
- **OpenVPN** — escolhe um `.ovpn` e sobe.
- **Tailscale** — `tailscale up`/`down`, com o IP da malha.

## Tor: `<leader>kio`

SOCKS em `127.0.0.1:9050`. Liga de três jeitos, conforme o que o PC permite — a
tela só oferece os possíveis:

- **usuário** (`systemctl --user`) — não precisa de root;
- **sistema** (`sudo systemctl`) — vale para o PC todo;
- **agora** — roda o `tor` num terminal (usuário, sem root). `x` e `n` neste modo mexem
  só no Tor aberto por esta tela, não no da Central nem no do endereço `.onion`.

Teclas: `s` liga · `x` desliga · `n` identidade nova (novo circuito) · `t` usa o
Tor como proxy do editor · `w` roda um comando por `torsocks`.

## Internet do celular: `<leader>kih`

Quando a rede bloqueia tudo, a saída mais simples é o celular. A tela mostra a
rota padrão de agora e os dispositivos (um celular por cabo USB aparece como
`usb…`/`gsm`). Teclas: `w` conecta a um Wi-Fi (hotspot do telefone), `h` cria um
hotspot deste PC, `Enter` num dispositivo o usa como saída. Usa o NetworkManager
(`nmcli`).

> Dica: no celular, ligue por cabo e ative **ancoragem USB** (USB tethering) —
> costuma ser mais estável que o Wi-Fi do hotspot.

## Ver por onde você sai (e se vaza): `<leader>kis`

Uma tela só de leitura que responde "por onde esta máquina está saindo agora":
IP direto, IP **via proxy** (para comparar), país e provedor, servidores DNS,
interfaces, e se há VPN/Tor ativos. O **teste de vazamento** avisa se o proxy
está ligado mas o IP é o mesmo do direto (ou seja, não está passando). Teclas:
`y` copia o IP, `R` copia o relatório inteiro (para colar num chamado), `m`
randomiza o MAC de uma conexão Wi-Fi (`nmcli`).

## Qual usar quando a rede bloqueia

| A rede… | Use |
|---|---|
| deixa sair HTTP/HTTPS normal | **cloudflared** (`<leader>kiP`) — já é o primeiro passo |
| bloqueia a porta 7844 da Cloudflare | **pinggy 443** (automático na cascata) |
| bloqueia SSH e cloudflared | **chisel** (`<leader>kic`) com uma VPS sua |
| bloqueia **tudo** | **internet do celular** (`<leader>kih`) |
| você quer trocar/esconder o IP de saída | **VPN** (`<leader>kiv`) ou **Tor** (`<leader>kio`) + conferir em `<leader>kis` |
| um CLI ignora o proxy | **proxychains** (`<leader>kip` → `p`) |

## Problemas comuns

| Sintoma | Causa provável | Saída |
|---|---|---|
| o link da Cloudflare não abre | rede bloqueia a 7844 | a cascata já cai no pinggy; se falhar, chisel ou celular |
| todo comando do editor falha depois de ligar o proxy | proxy fora do ar | `<leader>kip` → `x` desliga; `t` testa antes |
| "o tor não está instalado" | falta o pacote | `:DevCheck` (grupo rede) instala |
| o atalho de VPN/Tor/chisel não aparece | a ferramenta não está no PATH | `:DevCheck`; são todos opcionais |
| o celular não dá internet por USB | ancoragem USB desligada no telefone | ative "USB tethering" nas configurações do celular |

## Ideias para mostrar

- **Demo à prova de rede**: publique a mesma app por `<leader>kiP` no Wi-Fi da
  escola e pelo celular, e mostre em Segurança (`<leader>kz`) por qual caminho
  cada link subiu.
- **Antes/depois do IP**: abra `<leader>kis`, ligue uma VPN ou o Tor, e mostre o
  IP e o país mudando — com o teste de vazamento confirmando.

---

[← Gerenciar](07-gerenciar.md) · [Índice](00-indice.md) · [Publicar →](06-publicar.md)
