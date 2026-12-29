# Detectar invasão

[← Manual](../00-indice.md) · Guia: [Blue Team](../../guias/20-blue-team.md)

> [!NOTE]
> Estas ferramentas respondem "alguém entrou ou está tentando?". Nenhuma prova que a máquina está
> limpa: cada uma vê um tipo de sinal. Quatro delas ligam um **serviço** ao instalar (ClamAV,
> Fail2ban, CrowdSec e auditd); para desligar, `sudo systemctl disable --now <serviço>`.

## Qual usar

| Quero… | Ferramenta | Por quê |
|---|---|---|
| saber se um arquivo é malicioso conhecido | ClamAV | compara com uma lista de assinaturas |
| achar um processo que se esconde do `ps` | Unhide | pergunta ao kernel por vários caminhos e compara |
| saber **o que** mudou no disco | AIDE | fotografa os arquivos e aponta a diferença |
| saber **quem** mudou, e com que programa | auditd | o kernel registra na hora |
| barrar quem erra a senha sem parar | Fail2ban | lê o log e bloqueia o IP por um tempo |
| o mesmo, com lista de IPs da comunidade | CrowdSec | aprende com os outros, mas troca dados com a central |

Num servidor, comece por Fail2ban **ou** CrowdSec (um basta) e pelo AIDE.

## ClamAV

Antivírus de linha de comando. Rende mais em arquivos que você **recebe** ou repassa: anexos,
downloads, pasta de envio de um site.

```sh
clamscan -r -i ~/Downloads           # entra nas subpastas e mostra só os infectados
```

| No resumo | Significa |
|---|---|
| `Infected files: 0` | nada **conhecido**; um programa malicioso novo passa |
| `Known viruses: 0` | as assinaturas não foram baixadas: o resultado não vale nada |
| `FOUND` depois do nome | bateu com a assinatura mostrada |

| Quero | Comando |
|---|---|
| separar em vez de apagar | `mkdir -p ~/quarentena` e `clamscan -r -i --move=$HOME/quarentena ~/Downloads` |
| pular uma pasta | `--exclude-dir=node_modules` |
| ver se as assinaturas estão em dia | `systemctl status clamav-freshclam` |
| usar num script | saída `0`: nada · `1`: achou · `2`: erro |

> [!WARNING]
> Não use `--remove`: ele apaga na hora, e falso positivo existe. Mova, confira o nome da
> assinatura e só depois apague.

## Unhide

Um *rootkit* é um programa que altera o sistema para se esconder. O Unhide compara o que o `ps`
mostra com o que o kernel responde: o que só aparece de um lado é suspeito.

```sh
sudo unhide sys proc                 # a varredura padrão; leva minutos
sudo unhide-tcp                      # portas abertas que o ss não mostra
```

| Achado | Faça |
|---|---|
| some quando você roda de novo | era um processo que nasceu e morreu no meio da varredura: ignore |
| `Found FAKE PID` com `runc` ou outro nome de container | é o Docker trabalhando: pare os containers e repita |
| o mesmo PID volta sempre | leve a sério: veja `sudo ls -l /proc/<pid>/exe` e siga o quadro abaixo |

Com pressa, `quick` (erra mais). Para ir a fundo, `sudo unhide -m -d sys procall brute reverse`: o
`-d` confere duas vezes o teste `brute`. O `sysinfo` costuma errar em kernels atuais.

> [!TIP]
> Suspeita firme? Tire a máquina da rede, **não reinicie** (a memória se perde) e copie os dados
> antes de limpar. Se o kernel foi alterado, nada que roda nele é confiável: reinstale.

## AIDE

Guarda tamanho, permissão e *hash* (uma impressão digital do conteúdo) de cada arquivo e depois
mostra o que mudou. Só ajuda se a base foi criada **antes** do problema.

```sh
sudo aideinit                                     # cria a base do sistema; demora
sudo aide --config /etc/aide/aide.conf --check    # compara
```

| Na lista | Significa |
|---|---|
| `f++++` | arquivo novo |
| `f----` | arquivo removido |
| `f > … H` | cresceu (`>`; `<` é diminuiu) e o conteúdo mudou (`H`) |
| `f = p.. …` | mesmo tamanho, permissão diferente (`p`) |

A saída do comando soma `1` (novos), `2` (removidos) e `4` (alterados): `5` é novo mais alterado.

| Mudança | Costuma ser |
|---|---|
| muitos arquivos em `/usr` logo após `apt upgrade` | a própria atualização: confira a data e refaça a base |
| `/etc/passwd`, `/etc/sudoers`, `authorized_keys`, `/etc/cron*` sem você ter mexido | sinal sério: descubra quem foi |

Depois de conferir **cada** item, aceite o estado atual com `sudo aideinit -y -f`. Guarde uma cópia
do `/var/lib/aide/aide.db` fora da máquina: quem vira administrador também refaz a base. No Debian,
o `dailyaidecheck.timer` já confere todo dia.

## auditd

Registra no kernel quem abriu, mudou ou executou o quê. Você escreve a regra **antes**, dá um
nome a ela (`key`) e depois procura pelo nome. Pratique numa VM.

```sh
mkdir -p ~/lab/auditd && echo a > ~/lab/auditd/segredo.txt
sudo auditctl -a always,exit -F arch=b64 -F path=$HOME/lab/auditd/segredo.txt -F perm=wa -F key=lab
echo b >> ~/lab/auditd/segredo.txt
sudo ausearch -k lab -i              # -i troca números por nomes
```

`perm=wa` vigia escrita (`w`) e atributos (`a`). Os guias antigos usam `-w arquivo -p wa -k nome`:
ainda funciona, mas o projeto desaconselha, porque deixa o sistema mais lento.

| Campo | Diz |
|---|---|
| `auid` | quem fez **login**: continua o mesmo depois do `sudo`. É o mais útil |
| `uid` | com que usuário o programa rodou |
| `exe`, `comm` | o programa |
| `success` | `no` é tentativa barrada, que também interessa |

| Quero | Comando |
|---|---|
| só os últimos 10 minutos | `sudo ausearch -k lab -i -ts recent` |
| resumo de logins com falha | `sudo aureport -l --failed` |
| programas mais executados | `sudo aureport -x --summary` |
| ver as regras ativas | `sudo auditctl -l` |
| manter depois de reiniciar | a regra, sem o `auditctl`, em `/etc/audit/rules.d/lab.rules` e `sudo augenrules --load` |

Para desfazer, repita a regra com `-d` no lugar do `-a` e rode `rm -r ~/lab/auditd`. Vigie poucos
arquivos importantes: regra em pasta movimentada enche o disco e esconde o que interessa.

## Fail2ban

Lê os logs e, quando um IP erra demais, bloqueia-o no firewall por um tempo. Uma *jail* junta três
coisas: que log ler, que linha é falha e quando bloquear. No Debian, a do SSH já vem ligada. É o
que trava o ataque de senha da página de [Senhas e wordlists](../red-team/08-senhas-e-wordlists.md#hydra).

```sh
sudo fail2ban-client status sshd     # falhas e IPs bloqueados
```

Suas mudanças vão no `/etc/fail2ban/jail.local`, nunca no `jail.conf`, que a atualização troca:

```ini
[DEFAULT]
# ponha aqui o seu IP, para não se trancar do lado de fora
ignoreip = 127.0.0.1/8 ::1 192.0.2.10
bantime  = 1h
# quem volta fica mais tempo
bantime.increment = true

[sshd]
enabled  = true
maxretry = 4
```

| Quero | Comando |
|---|---|
| conferir a configuração antes de aplicar | `sudo fail2ban-client -t` |
| aplicar | `sudo fail2ban-client reload` |
| desbloquear um IP | `sudo fail2ban-client set sshd unbanip 192.0.2.10` |
| desbloquear todos | `sudo fail2ban-client unban --all` |

### Testar um filtro antes de ligar

O `fail2ban-regex` mostra o que o filtro pega, sem bloquear ninguém. Seis falhas e um acesso certo:

```sh
mkdir -p ~/lab/f2b && cd ~/lab/f2b
{
  for i in $(seq 6); do
    echo "2026-03-10T02:00:0$i.000000+00:00 servidor sshd[90$i]: Failed password for invalid user admin from 203.0.113.50 port 4000$i ssh2"
  done
  echo '2026-03-10T02:01:00.000000+00:00 servidor sshd[950]: Accepted publickey for ana from 198.51.100.7 port 50000 ssh2: ED25519 SHA256:abc'
} > auth.log
fail2ban-regex auth.log sshd
```

A última linha tem de dizer `7 lines, 1 ignored, 6 matched, 0 missed`: as falhas contam, e o
acesso certo é reconhecido e deixado de lado. Num filtro seu, olhe as `missed`: são as linhas que
ele não entendeu. Limpe com `rm -r ~/lab/f2b`.

### Um filtro para o login do seu site

O `<HOST>` marca onde está o IP. Este conta cada `POST /login` respondido com 401 (senha errada):

```ini
# /etc/fail2ban/filter.d/site-login.conf
[Definition]
failregex = ^<HOST> .* "POST /login[^"]*" 401

# no fim do /etc/fail2ban/jail.local
[site-login]
enabled  = true
port     = http,https
logpath  = /var/log/nginx/access.log
backend  = polling
maxretry = 5
findtime = 5m
```

Troque o `logpath` pelo log do seu site: se o arquivo não existir, o Fail2ban recusa a configuração inteira
(`Have not found any log file`). Rode `sudo fail2ban-client -t` antes do `reload`. Para desfazer, apague os
dois trechos e recarregue.

Contra quem varre o site atrás de páginas que não existem, o filtro é `^<HOST> .* "[A-Z]+ [^"]*" 404`. Aí use
`maxretry = 30`: um link quebrado seu também dá 404, e você bloquearia visitantes.

## CrowdSec

Faz o papel do Fail2ban em duas peças: o `crowdsec` **detecta** e decide, e um *bouncer*
**bloqueia**. Só com o primeiro, ninguém é barrado; no Debian, o do firewall é o pacote
`crowdsec-firewall-bouncer`.

```sh
sudo cscli decisions list            # quem está bloqueado agora, e por qual cenário
sudo cscli alerts list               # o que foi detectado
```

| Quero | Comando |
|---|---|
| liberar um IP | `sudo cscli decisions delete --ip 192.0.2.10` |
| bloquear à mão | `sudo cscli decisions add --ip 203.0.113.50 --duration 24h` |
| ver cenários e coleções ligados | `sudo cscli scenarios list` · `sudo cscli collections list` |
| testar se ele entende um log | `sudo cscli explain --file access.log --type nginx` |
| confirmar que está lendo os logs | `sudo cscli metrics` |
| detectar sem bloquear, para avaliar | `sudo cscli simulation enable crowdsecurity/ssh-bf` e `sudo systemctl reload crowdsec` |

Ele envia os IPs que atacaram você para a central e recebe a lista dos outros. Se a política do
lugar não permite, use o Fail2ban. Para ver um ataque ser detectado e escrever o seu cenário:
[O CrowdSec teria visto?](09-laboratorio.md#caso-2-o-crowdsec-teria-visto)

## Receita: apareceu um arquivo estranho

**Situação:** o site mudou e ninguém do time publicou nada. O que foi alterado, e é perigoso?

**Prepare** uma pasta, com o AIDE vigiando só ela (dispensa `sudo`):

```sh
mkdir -p ~/lab/aide/dados && cd ~/lab/aide
echo um > dados/config.txt; echo dois > dados/igual.txt; echo tres > dados/script.sh
chmod 644 dados/*
cat > aide.conf <<FIM
database_in=file:$PWD/base.db
database_out=file:$PWD/base.nova.db
$PWD/dados p+u+g+s+m+c+sha256
FIM
aide -c aide.conf --init && mv base.nova.db base.db
```

Agora o "invasor" age. O EICAR é um texto inofensivo que todo antivírus acusa de propósito:

```sh
echo mudou >> dados/config.txt
chmod 755 dados/script.sh
curl -fsS -o dados/novo.txt https://secure.eicar.org/eicar.com.txt
```

**Rode:** `aide -c aide.conf --check` e depois `clamscan -r dados`.

**Confira:** o AIDE aponta três arquivos, e o `igual.txt` não aparece. A pasta `dados` também entra
na lista (linha com `d`), porque ganhou um arquivo. O ClamAV acusa só o `novo.txt`.

| Arquivo | No AIDE |
|---|---|
| `novo.txt` | em *Added entries* |
| `config.txt` | em *Changed entries*, com tamanho e SHA256 diferentes |
| `script.sh` | em *Changed entries*, só com `Perm` diferente |

**Explique:** o AIDE diz que mudou, não se é ruim; o ClamAV diz se é conhecido, não quem pôs ali.
Num caso real, um `config.txt` alterado e "limpo" no antivírus ainda pode ser o problema. O passo
seguinte é ver o log do servidor na hora da mudança ([Logs e caça](04-logs-e-caca.md)).

**Limpe:** `rm -r ~/lab/aide`.

## Erros comuns

| Mensagem ou sintoma | Causa |
|---|---|
| `No supported database files found in /var/lib/clamav` | assinaturas não baixadas: espere o `clamav-freshclam` terminar |
| `freshclam` diz que o log está em uso | o serviço já cuida disso: não rode à mão |
| AIDE: não abre a base | falta o `aideinit`, ou trocar a base nova pela antiga |
| auditd: a regra existe e nada aparece | `auditctl -l` mostra `never,task`? Ela desliga as outras |
| CrowdSec não sobe, ou o `cscli` responde coisas estranhas | ele usa a porta 8080, comum em site de teste: desligue o outro programa |
| Fail2ban bloqueou você | entre por outro IP ou pelo console, dê `unbanip` e ajuste o `ignoreip` |

## Pratique

- [ ] Faça a receita e diga qual ferramenta mostrou cada mudança
- [ ] Mude `Failed` para `Falhou` em uma linha do `auth.log` e veja o número de `missed`
- [ ] Rode o Unhide duas vezes e compare: o que sumiu na segunda?
- [ ] Numa VM, descubra com o `ausearch` que programa mudou o `segredo.txt`

---

[← Auditar e endurecer](01-auditar-e-endurecer.md) · [Manual](../00-indice.md) · [Vigiar a rede →](03-vigiar-a-rede.md)
