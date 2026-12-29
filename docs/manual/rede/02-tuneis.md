# Túneis: SSH, cloudflared e chisel

[← Manual](../00-indice.md) · Guia: [Independência de rede](../../guias/18-independencia-de-rede.md#pôr-uma-app-no-ar-de-qualquer-rede)

> [!NOTE]
> `<leader>kit`, `<leader>kie` e `<leader>kic` criam túneis por você, com prazo e na
> tela de Segurança (`<leader>kz`). Aqui está como cada um funciona, para fazer à mão.

## Qual túnel?

| Quero | Use |
|---|---|
| acessar **aqui** algo que só existe **lá** (banco do servidor) | `ssh -L` |
| mostrar **lá** algo que roda **aqui** | `ssh -R` |
| navegar inteiro saindo pelo servidor | `ssh -D` |
| um link público agora, sem servidor | `cloudflared` |
| passar por rede que só deixa HTTP(S) | `chisel` |
| ligar várias máquinas sempre | [VPN](03-vpn-e-tor.md) |

## SSH

### `-L`: trazer para cá

```sh
ssh -N -L 15432:127.0.0.1:5432 vps
```

Leia: "a porta 15432 **daqui** leva a `127.0.0.1:5432` **visto do servidor**". O destino
pode ser outra máquina que só ele alcança: `-L 8080:10.0.0.5:80`.

### `-R`: levar para lá

```sh
ssh -N -R 9000:127.0.0.1:3000 vps
```

A app da sua porta 3000 aparece na 9000 **do servidor**, só para ele. Para abrir ao
mundo é preciso `GatewayPorts clientspecified` no `sshd_config` e `-R 0.0.0.0:9000:…`.
Melhor: deixe em `127.0.0.1` e ponha o Caddy na frente, com HTTPS.

### `-D`: sair por lá

```sh
ssh -N -D 1080 vps
curl --proxy socks5h://127.0.0.1:1080 https://ifconfig.me
```

O `h` de `socks5h` faz o **nome** também ser resolvido do outro lado.

| Opção | Faz |
|---|---|
| `-N` | sem abrir um shell |
| `-f` | vai para segundo plano |
| `-o ExitOnForwardFailure=yes` | falha se a porta já estiver ocupada |
| `-J ponte` | passa por outro servidor antes |

**Túnel fixo**, que volta sozinho (`~/.config/systemd/user/tunel.service`):

```ini
[Service]
ExecStart=/usr/bin/ssh -N -o ExitOnForwardFailure=yes -o ServerAliveInterval=30 -L 15432:127.0.0.1:5432 vps
Restart=always
RestartSec=10

[Install]
WantedBy=default.target
```

`systemctl --user enable --now tunel`.

## cloudflared

| Comando | Faz |
|---|---|
| `cloudflared tunnel --url http://localhost:3000` | link temporário, sem conta |
| `cloudflared tunnel login` | autoriza um domínio seu |
| `cloudflared tunnel create casa` | túnel fixo |
| `cloudflared tunnel route dns casa app.exemplo.com` | liga o domínio |
| `cloudflared tunnel run casa` | põe no ar |

`~/.cloudflared/config.yml` do túnel fixo:

```yaml
tunnel: casa
credentials-file: /home/voce/.cloudflared/ID.json
ingress:
  - hostname: app.exemplo.com
    service: http://localhost:3000
  - service: http_status:404
```

A última regra, sem `hostname`, é obrigatória.

> [!WARNING]
> Link temporário é **público**: quem tiver o endereço entra. Não exponha painel de
> banco nem app sem senha.

## chisel

```sh
# no servidor
chisel server --port 8080 --reverse --auth usuario:senha
# aqui: a porta 3000 daqui vira a 9000 de lá
chisel client --auth usuario:senha https://vps.exemplo.com R:127.0.0.1:9000:127.0.0.1:3000
```

| Formato | Equivale a |
|---|---|
| `127.0.0.1:15432:127.0.0.1:5432` | `ssh -L` |
| `R:127.0.0.1:9000:127.0.0.1:3000` | `ssh -R` |
| `socks` | `ssh -D` (na porta 1080; precisa de `--socks5` no servidor) |

> [!WARNING]
> O primeiro endereço é opcional, mas sem ele o chisel escuta em **todas** as interfaces
> (`0.0.0.0`), ao contrário do SSH: `15432:127.0.0.1:5432` mostra o banco à rede inteira.

- [ ] Sempre use `--auth`: sem ela, qualquer um usa o seu servidor
- [ ] Ponha atrás do Caddy para ter HTTPS na 443
- [ ] Use só em rede onde você tem permissão

## Problemas

| Sintoma | Causa |
|---|---|
| `Address already in use` | a porta local está ocupada: `<leader>kp` |
| `connect failed: Connection refused` ao usar | o túnel está de pé; o **destino** não escuta |
| cai quando fica parado | `ServerAliveInterval 30` |
| `administratively prohibited` | o servidor proíbe: `AllowTcpForwarding` |

## Pratique

- [ ] Abra o banco de um servidor aqui com `-L`
- [ ] Mostre uma app sua lá com `-R`
- [ ] Confira no `<leader>kz` o que ficou aberto e feche

---

[← Diagnóstico](01-diagnostico.md) · [Manual](../00-indice.md) · [VPN e Tor →](03-vpn-e-tor.md)
