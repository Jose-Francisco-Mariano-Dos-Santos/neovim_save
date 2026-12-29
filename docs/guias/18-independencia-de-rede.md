# Independência de rede e anonimato

[← Índice](00-indice.md)

> [!NOTE]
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
| `<leader>kis` | **Saída**: como esta máquina chega na internet agora (IP direto × via proxy), país/provedor, DNS, o que está ligado e o que está **em uso** (VPN, Tor, Xray, WARP), **teste de vazamento** e **MAC aleatório** |
| `<leader>kiP` | **Publicar de qualquer rede** (cascata: cloudflared → pinggy → chisel → celular) |
| `<leader>kip` | **Proxy do terminal**: perfis http/socks5, SOCKS via `ssh -D`, `proxychains` |
| `<leader>kiv` | **VPN**: WireGuard, OpenVPN, Tailscale (subir/derrubar, status, importar) |
| `<leader>kio` | **Tor**: SOCKS 9050 (e o da Central, 9150), identidade nova, `torsocks`, usar como proxy do editor |
| `<leader>kih` | **Hotspot / internet do celular**: trocar a saída, criar e desligar hotspot |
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

```sh
# na VPS (uma vez):
chisel server --port 8080 --reverse --auth usuario:senha
# neste PC, antes de abrir o nvim: o chisel lê a senha daqui
export AUTH=usuario:senha
```

> [!WARNING]
> Sem `--auth`, qualquer pessoa que ache a porta usa a sua VPS como saída.

No `<leader>kic`: tecla `S` grava a URL, `A` abre o túnel (porta da sua app → porta no
servidor). A URL é `http://suavps:8080`: o chisel já cifra o que passa por dentro. Use
`https://` só se houver um HTTPS na frente dele, como o
[Caddy](../manual/servidores/06-caddy-e-https.md), que também disfarça melhor o tráfego. O binário se instala sozinho em
`~/.local/bin` se faltar.

## Fazer o editor sair por um proxy: `<leader>kip`

Liga um proxy para os programas que o Neovim abre, escrevendo
`http_proxy`/`https_proxy`/`all_proxy`. Vale para quem lê essas variáveis: curl, git por
https, npm, pip. **O ssh não lê**: deploy, servidores, túneis e `git@…` continuam direto
(para eles, veja [SSH bloqueado](#ssh-bloqueado-pela-rede)). Perfis:

| Tipo | Exemplo | Para quê |
|---|---|---|
| `http://host:porta` | `http://127.0.0.1:8080` | proxy HTTP comum |
| `socks5://host:porta` | `socks5://127.0.0.1:9050` | SOCKS (ex.: o Tor) |
| `ssh://usuário@host` | eu crio com `ssh -D` | SOCKS seguro por um servidor seu |

Teclas na tela: `A` novo perfil · `Enter` liga · `x` desliga · `t` **testa** (mostra
por qual IP você sai) · `e` edita o `no_proxy` · `p` roda um comando por
`proxychains` (para programas que ignoram as variáveis). Ao ligar, o editor
confere sozinho se o proxy responde e avisa se não — assim você não fica com todo
comando falhando em silêncio. Com SOCKS, o nome do site também é resolvido pelo proxy
(`socks5h`). Desligar devolve o proxy que o sistema já tinha, se havia um. O `ssh -D` só
aparece como ligado depois de entrar no servidor, e abrir outro encerra o anterior.

## VPN: `<leader>kiv`

Mostra só o que existe no seu PC e sobe/derruba num terminal (com o comando à
vista antes, porque WireGuard e OpenVPN pedem administrador):

- **WireGuard** — lista as configs de `/etc/wireguard`; `Enter` liga/desliga;
  `A` importa um `.conf` (se já houver outro com o mesmo nome, pergunta e guarda o antigo).
- **OpenVPN** — escolhe um `.ovpn` e sobe.
- **Tailscale** — `tailscale up`/`down`, com o IP da malha.

## Tor: `<leader>kio`

Reconhece o Tor em `127.0.0.1:9050` e o da Central ou do Tor Browser em `9150`, e confirma
com o site do Tor se a saída é mesmo por ele. Liga de três jeitos, conforme o que o PC permite — a
tela só oferece os possíveis:

- **usuário** (`systemctl --user`) — não precisa de root;
- **sistema** (`sudo systemctl`) — vale para o PC todo;
- **agora** — roda o `tor` num terminal (usuário, sem root). `x` e `n` neste modo mexem
  só no Tor aberto por esta tela, não no da Central nem no do endereço `.onion`.

Teclas: `s` liga · `x` desliga · `n` identidade nova (novo circuito) · `t` usa o
Tor como proxy do editor · `w` roda um comando por `torsocks` · `b` abre o arquivo das
**pontes** do acesso `.onion` (rede que bloqueia o Tor): sem nada nele, valem as da Central.

## Internet do celular: `<leader>kih`

Quando a rede bloqueia tudo, a saída mais simples é o celular. A tela mostra a
rota padrão de agora e os dispositivos (um celular por cabo USB aparece como
`usb…`/`gsm`). Teclas: `w` conecta a um Wi-Fi (hotspot do telefone), `h` cria um
hotspot deste PC, `x` desliga o hotspot, `Enter` num dispositivo o usa como saída até ele
desconectar (nada fica gravado). Se a única placa Wi-Fi estiver em uso, criar o hotspot
derruba essa conexão: ele pergunta antes, e o `x` volta para ela. Usa o NetworkManager (`nmcli`).

**Se der errado, desfaz sozinho.** Ligar WireGuard ou Tailscale, trocar a saída, conectar a
outro Wi-Fi, criar hotspot e usar MAC aleatório agendam a volta **antes** de rodar. Se o comando
falhar, a internet cair ou o Neovim fechar no meio, a rede volta a ser como era (o terminal diz
o motivo). Sem conseguir agendar a volta, o comando nem roda. Quando o hotspot derruba o Wi-Fi
em uso, ou quando você está por SSH, é preciso digitar `ok` no prazo. A volta com a janela
fechada depende do systemd (Linux); no macOS ela só vale com o terminal aberto. O OpenVPN fica
de fora: `Ctrl+C` no terminal dele desliga.

> [!TIP]
> No celular, ligue por cabo e ative **ancoragem USB** (USB tethering) —
> costuma ser mais estável que o Wi-Fi do hotspot.

## Ver por onde você sai (e se vaza): `<leader>kis`

Uma tela só de leitura que responde "por onde esta máquina está saindo agora":
IP direto, IP **via proxy** (para comparar), país e provedor, servidores DNS,
interfaces, e se a VPN ou o proxy estão mesmo em uso (um Tor ou Tailscale só ligado
aparece à parte). Proxy fora do ar dá aviso. O **teste de vazamento** avisa se o proxy
está ligado mas o IP é o mesmo do direto (ou seja, não está passando). Teclas:
`y` copia o IP, `R` copia o relatório inteiro (para colar num chamado), `m`
randomiza o MAC de uma conexão Wi-Fi (`nmcli`).

## SSH bloqueado pela rede

Escola, empresa e Wi-Fi público costumam cortar a porta 22: o deploy falha com "timed out",
"Connection reset" ou "Connection closed". Tente nesta ordem:

1. **SSH na porta 443** do servidor, se ele permitir e nenhum site usar a 443;
2. **Tor, pela Central** (Linux): ao falhar, o Neovim oferece **Passar este servidor pelo túnel**.
   O comando mostra as linhas que entram no fim do `~/.ssh/config`, pergunta e guarda uma cópia;
3. **internet do celular** (`<leader>kih`).

Só o SSH dos servidores da lista passa pelo túnel, e só com ele ligado; o GitHub e o resto
seguem direto. No terminal: `tunel servidores` (lista), `tunel servidores add <IP>`,
`tunel servidores rm <IP>`, `tunel down` (desliga). O Tor é mais lento e só alcança servidor
com endereço público. Para abrir um programa só pelo túnel: `tunel abrir nvim`
(ou `terminal`, `claude`, `navegador`).

Servidor atrás de outro (`ProxyJump` ou `ProxyCommand` no `~/.ssh/config`): o teste antes do
deploy já passa pelo mesmo caminho.

> [!WARNING]
> Use só onde você tem permissão: escola ou empresa pode proibir túnel.

## Qual usar quando a rede bloqueia

| A rede… | Use |
|---|---|
| deixa sair HTTP/HTTPS normal | **cloudflared** (`<leader>kiP`) — já é o primeiro passo |
| bloqueia a porta 7844 da Cloudflare | **pinggy 443** (automático na cascata) |
| bloqueia SSH e cloudflared | **chisel** (`<leader>kic`) com uma VPS sua |
| bloqueia o SSH do seu servidor | [porta 443, Tor ou celular](#ssh-bloqueado-pela-rede) |
| bloqueia **tudo** | **internet do celular** (`<leader>kih`) |
| você quer trocar/esconder o IP de saída | **VPN** (`<leader>kiv`) ou **Tor** (`<leader>kio`) + conferir em `<leader>kis` |
| um CLI ignora o proxy | **proxychains** (`<leader>kip` → `p`) |

## Receita: descobrir o que a rede bloqueia e publicar assim mesmo

1. Tenha algo para mostrar, só neste PC: `python3 -m http.server 8000 --bind 127.0.0.1`
   numa pasta com um `index.html`.
2. Teste três portas de saída (`Ctrl+C` encerra cada um):

   ```sh
   curl -v --connect-timeout 5 telnet://github.com:22
   curl -v --connect-timeout 5 telnet://ssh.github.com:443
   curl -v --connect-timeout 5 telnet://region1.v2.argotunnel.com:7844
   ```

3. `Connected to` é porta aberta; `timed out` ou `refused` é bloqueio:

   | 22 | 443 | 7844 | O que esperar |
   |---|---|---|---|
   | abre | abre | abre | rede livre: o cloudflared funciona |
   | não | abre | abre | o link funciona; `git push` e deploy por SSH, não |
   | não | abre | não | a cascata cai no pinggy, pela 443 |
   | não | não | não | só pela internet do celular (`<leader>kih`) |

4. `<leader>kiP` → link automático → porta 8000 → prazo de 1 hora.
5. Abra o link no celular **fora** do Wi-Fi: é a prova de que passou pela internet.
6. `<leader>kz` mostra por qual caminho subiu. Terminou, `x` fecha.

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

## Pratique

- [ ] Rode os três testes de porta em casa e em outra rede, e compare as linhas da tabela
- [ ] Publique uma página e abra pelo celular fora do Wi-Fi
- [ ] Veja o IP em `<leader>kis`, ligue o Tor ou uma VPN e confira se mudou
- [ ] Feche tudo que abriu em `<leader>kz`

> [!TIP]
> **A fundo, no manual:** [Diagnóstico](../manual/rede/01-diagnostico.md) · [Túneis](../manual/rede/02-tuneis.md) · [VPN e Tor](../manual/rede/03-vpn-e-tor.md)

---

[← Anterior: Quando algo dá errado](17-quando-algo-da-errado.md) · [Índice](00-indice.md) · [Próximo: Red Team →](19-red-team.md)
