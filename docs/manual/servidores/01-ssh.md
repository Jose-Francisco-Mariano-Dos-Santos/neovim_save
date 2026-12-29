# SSH

[← Manual](../00-indice.md) · Guia: [Gerenciar](../../guias/07-gerenciar.md#cadastrar-um-servidor)

> [!NOTE]
> Tudo em `<leader>k` que fala com servidor usa SSH, então o que você configurar no
> `~/.ssh/config` vale também para os painéis.

## O arquivo `~/.ssh/config`

```sshconfig
Host vps
  HostName 203.0.113.10
  User ubuntu
  IdentityFile ~/.ssh/id_ed25519
  IdentitiesOnly yes

Host interno
  HostName 10.0.0.5
  User admin
  ProxyJump vps

Host *
  ServerAliveInterval 30
  ServerAliveCountMax 4
```

| Opção | Resolve |
|---|---|
| `Host vps` | `ssh vps` no lugar do endereço inteiro (`scp`, `rsync` e git também) |
| `ProxyJump` | servidor que só se alcança passando por outro |
| `ServerAliveInterval` | conexão que cai quando fica parada |
| `IdentitiesOnly` | "Too many authentication failures" |

A **primeira** opção encontrada vale: deixe o `Host *` no fim.

**Reaproveitar a conexão** (abre na hora da segunda vez em diante; Linux e macOS):

```sshconfig
Host *
  ControlMaster auto
  ControlPath ~/.ssh/cm-%C
  ControlPersist 10m
```

## Chaves

| Comando | Faz |
|---|---|
| `ssh-keygen -t ed25519 -C 'notebook'` | cria, com um nome para reconhecer depois |
| `ssh-copy-id vps` | autoriza no servidor |
| `ssh-keygen -p -f ~/.ssh/id_ed25519` | põe ou troca a senha da chave |
| `ssh-add ~/.ssh/id_ed25519` | guarda no agente: digita a senha uma vez |
| `ssh-keygen -lf chave.pub` | impressão digital |
| `ssh-keygen -R servidor` | esquece a identidade antiga (só se você **recriou** o servidor) |

> [!WARNING]
> "REMOTE HOST IDENTIFICATION HAS CHANGED" sem você ter recriado o servidor pode ser
> alguém no meio do caminho. Confirme a impressão digital pelo painel do provedor
> antes de apagar o registro.

Evite `ForwardAgent yes`: quem for administrador do servidor pode usar sua chave
enquanto você está conectado. `ProxyJump` resolve o mesmo caso sem esse risco.

## Dentro da sessão

Depois de um `Enter`, o `~` abre os comandos do próprio ssh:

| Teclas | Faz |
|---|---|
| `~.` | **encerra** uma conexão congelada |
| `~#` | lista os encaminhamentos |
| `~?` | ajuda |

## Rodar e copiar

| Comando | Faz |
|---|---|
| `ssh vps 'df -h; free -h'` | roda e volta |
| `ssh -t vps htop` | programa de tela cheia |
| `ssh vps 'bash -s' < script.sh` | roda um script daqui, lá |
| `ssh vps 'tar cz /etc/app' > app.tgz` | traz uma pasta comprimida |
| `scp arq vps:/tmp/` · `scp -r pasta vps:` | copia |
| `rsync -avzP pasta/ vps:pasta/` | copia **só o que mudou**; o `P` mostra o andamento e retoma o que parou |
| `rsync -avzn --delete a/ vps:a/` | `-n` só mostra o que faria |

> [!TIP]
> No rsync a barra muda tudo: `pasta/` copia o **conteúdo**; `pasta` copia a própria
> pasta. Com `--delete`, rode sempre antes com `-n`.

Túneis (`-L`, `-R`, `-D`) têm página própria: [Túneis](../rede/02-tuneis.md).

## Não conecta: descobrir por quê

`ssh -v vps` conta cada passo. `ssh -G vps` mostra a configuração que será usada.

| Mensagem | Causa provável |
|---|---|
| `Connection timed out` | firewall, IP errado ou a rede bloqueia a 22 |
| `Connection refused` | chegou, mas nada escuta: `sshd` parado ou outra porta |
| `Permission denied (publickey)` | usuário errado, ou a chave não está autorizada |
| `UNPROTECTED PRIVATE KEY FILE` | `chmod 600 ~/.ssh/id_ed25519` |
| `Too many authentication failures` | muitas chaves no agente: `IdentitiesOnly yes` |

No servidor, a pasta `~/.ssh` precisa ser `700` e o `authorized_keys`, `600`. O motivo
exato aparece em `journalctl -u ssh` (ou `sshd`).

## Endurecer um servidor

`<leader>kh` e **Preparar servidor** fazem isso. À mão, em `/etc/ssh/sshd_config.d/10-seguro.conf`:

```sshconfig
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin no
AllowUsers ubuntu
```

- [ ] Teste a chave **antes** de desligar a senha
- [ ] `sudo sshd -t` confere a configuração
- [ ] `sudo systemctl reload ssh`
- [ ] Mantenha a sessão atual aberta e entre por **outra** janela para confirmar

## Pratique

- [ ] Dê um apelido ao servidor no `~/.ssh/config`
- [ ] Copie uma pasta com `rsync -n` antes e sem o `-n` depois
- [ ] Leia um `ssh -v` e aponte a linha em que a chave é aceita

---

[← MongoDB e Redis](../bancos/03-mongodb-e-redis.md) · [Manual](../00-indice.md) · [systemd e logs →](02-systemd-e-logs.md)
