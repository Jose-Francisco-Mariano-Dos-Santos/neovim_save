# VPN, Tor e proxy

[← Manual](../00-indice.md) · Guia: [Independência de rede](../../guias/18-independencia-de-rede.md)

> [!NOTE]
> `<leader>kiv`, `<leader>kio` e `<leader>kip` ligam e desligam, com volta automática se
> a internet cair. Sempre confira o resultado em `<leader>kis`.

## O que cada um esconde

| | VPN | Tor | Proxy |
|---|---|---|---|
| quem vê seu IP | o dono da VPN | só o primeiro nó | o dono do proxy |
| o site vê | o IP da VPN | um nó de saída | o IP do proxy |
| o que passa por ele | **tudo** | só o que você mandar | só o que você mandar |
| velocidade | boa | baixa | varia |
| UDP (jogo, chamada) | sim | não | em geral não |

> [!WARNING]
> Nenhum deles esconde quem você é se você entra na sua conta. E a VPN só muda **em
> quem** você confia: do provedor de internet para o dono da VPN.

## WireGuard: a sua própria VPN

```sh
umask 077; wg genkey | tee chave | wg pubkey > chave.pub    # em cada máquina
```

**Servidor**, `/etc/wireguard/wg0.conf`:

```ini
[Interface]
Address = 10.8.0.1/24
ListenPort = 51820
PrivateKey = <chave do servidor>

[Peer]
PublicKey = <chave.pub do notebook>
AllowedIPs = 10.8.0.2/32
```

**Notebook:**

```ini
[Interface]
Address = 10.8.0.2/24
PrivateKey = <chave do notebook>

[Peer]
PublicKey = <chave.pub do servidor>
Endpoint = 203.0.113.10:51820
AllowedIPs = 10.8.0.0/24
PersistentKeepalive = 25
```

`AllowedIPs` decide o que entra no túnel:

| Valor no notebook | Efeito |
|---|---|
| `10.8.0.0/24` | só fala com as máquinas da VPN |
| `0.0.0.0/0, ::/0` | **toda** a internet sai pelo servidor (que precisa de `net.ipv4.ip_forward=1` e NAT) |

| Comando | Faz |
|---|---|
| `sudo wg-quick up wg0` / `down wg0` | liga / desliga |
| `sudo wg show` | estado: o *latest handshake* prova que conectou |
| `sudo systemctl enable wg-quick@wg0` | liga no início |

**Sem *handshake*?** Porta UDP fechada no provedor, chave pública trocada, ou
`Endpoint` errado. O WireGuard não responde nada a quem tem chave inválida.
**Conecta, mas sites travam?** Ponha `MTU = 1280` no `[Interface]`.

## Tailscale: sem configurar nada

| Comando | Faz |
|---|---|
| `sudo tailscale up` | entra na sua rede |
| `tailscale status` | máquinas · `direct` ou `relay` |
| `tailscale ping maquina` | testa o caminho |
| `sudo tailscale set --ssh` | SSH controlado pela sua conta |
| `tailscale serve 3000` | mostra a porta às **suas** máquinas |
| `tailscale funnel 3000` | mostra à internet |
| `sudo tailscale set --exit-node=maquina` | sai pela internet dela (vazio desfaz) |

Ideal quando os dois lados estão atrás de roteador e você não tem VPS.

## Tor

| Comando | Faz |
|---|---|
| `torsocks curl https://check.torproject.org/api/ip` | confere |
| `curl --proxy socks5h://127.0.0.1:9050 URL` | sem o torsocks |
| `torsocks -i ssh servidor` | circuito separado para este comando |

| Vaza | Evite com |
|---|---|
| nome do site no DNS | `socks5h`, nunca `socks5` |
| UDP e ping | não passam pelo Tor |
| impressão digital do navegador | o Tor Browser, não o Firefox com proxy |
| programa estático (muitos em Go) | o torsocks não pega: use a opção de proxy dele |

O nó de **saída** lê o que não for HTTPS.

**Publicar algo sem abrir porta** (serviço `.onion`), no `/etc/tor/torrc`:

```text
HiddenServiceDir /var/lib/tor/loja/
HiddenServicePort 80 127.0.0.1:8080
```

Depois de reiniciar o tor, o endereço está em `/var/lib/tor/loja/hostname`.

## Proxy

| Programa | Como usar |
|---|---|
| maioria no terminal | `export https_proxy=http://127.0.0.1:8080` (minúsculas) |
| exceções | `export no_proxy=localhost,127.0.0.1,.local` |
| git por HTTPS | `git config --global http.proxy socks5h://127.0.0.1:1080` |
| ssh | `ProxyCommand nc -X 5 -x 127.0.0.1:1080 %h %p` |
| Docker (baixar imagens) | configuração do **serviço** do Docker: `systemctl edit docker` |
| quem ignora tudo isso | `proxychains4 programa` |

O `nc` do comando acima é o do OpenBSD (`netcat-openbsd` no Debian).

## Pratique

- [ ] Compare seu IP direto, com VPN e pelo Tor em `<leader>kis`
- [ ] Explique o `AllowedIPs` das duas pontas
- [ ] Rode o teste de vazamento

---

[← Túneis](02-tuneis.md) · [Manual](../00-indice.md) · [PlatformIO →](../placas/01-platformio.md)
