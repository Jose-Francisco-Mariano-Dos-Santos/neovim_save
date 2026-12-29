# systemd e logs

[← Manual](../00-indice.md) · Guia: [Gerenciar](../../guias/07-gerenciar.md#serviços-e-firewall-deste-pc)

> [!NOTE]
> O systemd liga, vigia e registra os serviços do Linux. `<leader>kS` mostra os deste
> PC, e o menu do servidor, os de lá.

## Serviços

| Comando | Faz |
|---|---|
| `systemctl status app` | estado e as últimas linhas do log |
| `systemctl --failed` | tudo que falhou |
| `sudo systemctl restart app` | reinicia · `reload` relê a configuração sem parar |
| `sudo systemctl enable --now app` | liga agora **e** em todo início |
| `sudo systemctl disable --now app` | o contrário |
| `systemctl cat app` | o arquivo do serviço, com as alterações |
| `sudo systemctl edit app` | altera sem tocar no original |
| `systemctl list-dependencies app` | de que ele precisa |
| `systemctl list-timers` | tarefas agendadas |
| `systemd-analyze blame` | o que atrasa o início |

`--user` faz tudo isso só para você, sem `sudo`.

## Criar um serviço

`/etc/systemd/system/loja.service`:

```ini
[Unit]
Description=API da loja
After=network-online.target
Wants=network-online.target

[Service]
User=loja
WorkingDirectory=/opt/loja
EnvironmentFile=/opt/loja/.env
ExecStart=/opt/loja/bin/loja --porta 8080
Restart=on-failure
RestartSec=3
# proteção
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
ReadWritePaths=/opt/loja/dados
MemoryMax=512M

[Install]
WantedBy=multi-user.target
```

```sh
sudo systemd-analyze verify /etc/systemd/system/loja.service
sudo systemctl daemon-reload
sudo systemctl enable --now loja
systemd-analyze security loja        # nota de exposição do serviço
```

> [!TIP]
> `ExecStart` precisa do caminho **completo** e não passa por um shell: `|`, `>` e
> `&&` não funcionam ali. Precisa deles? `ExecStart=/bin/sh -c '…'`.

## Agendar: timers no lugar do cron

`backup.timer` ao lado de um `backup.service` com `Type=oneshot`:

```ini
[Timer]
OnCalendar=*-*-* 03:00:00
Persistent=true
RandomizedDelaySec=10m

[Install]
WantedBy=timers.target
```

`Persistent=true` roda depois se a máquina estava desligada na hora.
`systemd-analyze calendar 'Mon..Fri 09:00'` mostra quando será a próxima vez.
Agende o **timer**: `sudo systemctl enable --now backup.timer`.

**Uma vez só:** `systemd-run --user --on-active=30m notify-send 'pausa'`.

## journalctl: os logs

| Comando | Mostra |
|---|---|
| `journalctl -u app -f` | ao vivo |
| `journalctl -u app -n 100 --no-pager` | as últimas 100 linhas |
| `journalctl -u app --since '1 hour ago'` | por tempo (também `--since today`) |
| `journalctl -p err -b` | só erros, desde que ligou |
| `journalctl -b -1 -e` | o fim da sessão **anterior**: por que reiniciou? |
| `journalctl -k` | kernel |
| `journalctl -g 'timeout'` | procura um texto |
| `journalctl -o cat` / `-o json-pretty` | só a mensagem / todos os campos |
| `journalctl _PID=1234` | de um processo |
| `journalctl --disk-usage` | espaço · `sudo journalctl --vacuum-time=14d` limpa |

## Serviço não sobe

1. `systemctl status app`: leia o código de saída.
2. `journalctl -u app -n 50 --no-pager`: a mensagem da própria app.
3. Rode o `ExecStart` à mão, com o mesmo usuário: `sudo -u loja /opt/loja/bin/loja`.

| Código | Causa |
|---|---|
| `203/EXEC` | caminho errado, sem permissão de execução, ou `#!` inválido |
| `200/CHDIR` | o `WorkingDirectory` não existe |
| `217/USER` | o usuário não existe |
| `oom-kill` | faltou memória |
| `status=9/KILL` | morto à força: falta de memória, ou demorou demais para parar |
| `start-limit-hit` | caiu vezes demais: corrija e `systemctl reset-failed app` |

## Saúde da máquina

| Pergunta | Comando |
|---|---|
| está sobrecarregada? | `uptime` (compare a carga com `nproc`) |
| falta memória? | `free -h` (olhe `available`) |
| quem usa CPU / memória? | `ps aux --sort=-%cpu \| head` / `--sort=-%mem` |
| disco cheio? | `df -h` e também `df -i` (quantidade de arquivos) |
| o que ocupa? | `sudo du -xh --max-depth=1 / \| sort -h` |
| apaguei e o espaço não voltou | `sudo lsof +L1`: um programa ainda segura o arquivo |
| o kernel matou alguém? | `journalctl -k -g 'out of memory'` |

## Pratique

- [ ] Crie um serviço de usuário para um programa seu
- [ ] Erre o caminho do `ExecStart` e ache o `203/EXEC` no log
- [ ] Agende uma tarefa com timer e confira em `list-timers --user`

---

[← SSH](01-ssh.md) · [Manual](../00-indice.md) · [Docker →](03-docker.md)
