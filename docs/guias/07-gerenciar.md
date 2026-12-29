# Gerenciar servidores e apps

[← Índice](00-indice.md)

> [!NOTE]
> **Você vai precisar:** `ssh` neste PC e uma chave SSH autorizada no servidor
> (`:DevCheck` grupo Servidores e rede). Para ver bancos: as telas do grupo Back-end.
> **No fim você sabe:** ver de uma vez o que está no ar, mexer no servidor sem
> decorar comandos, abrir o banco do servidor no seu PC, ser avisado quando algo
> cai e saber o que o seu próprio PC está expondo.

## Os atalhos de servidores e rede

No painel de atalhos, os de `<leader>k` aparecem agrupados por assunto (**Este PC**,
**K8s**, **Monitor**, **Painel**, **Publicar**, **Servidor**). Também: `:Servers [seção]`.

| Atalho | Abre |
|---|---|
| `<leader>ks` | **Painel**: visão geral de tudo |
| `<leader>kp` | portas deste PC: o que escuta, de qual programa, se só local ou na rede |
| `<leader>kin` | rede local: interfaces e IPs, gateway, DNS, IP público, nome da máquina |
| `<leader>kr` | servidores SSH: lista, adicionar, menu de cada um |
| `<leader>km` | checagens e monitor |
| `<leader>kit` | túneis SSH |
| `<leader>kS` / `<leader>kif` | serviços / firewall **deste PC** |
| `<leader>ko` | executar um comando num servidor |
| `<leader>kie` | compartilhar pasta ou app ([Publicar](06-publicar.md#compartilhar-uma-pasta)) |
| `<leader>kz` | segurança: o que este PC está expondo |
| `<leader>kh` / `<leader>kA` | SSH **deste PC** / chaves autorizadas |
| `<leader>kb` `<leader>kx` `<leader>kw` `<leader>kv` | preparar servidor · stack de containers · publicar · VPS Oracle |

**Teclas que valem em quase todas as telas** (o rodapé mostra as de cada uma):
`q`/`Esc` fecha, `r` atualiza, `a` liga/desliga a atualização automática, `?` ajuda.

| Tela | Teclas próprias |
|---|---|
| Portas | `K` mata o processo (pede confirmação), `o` abre no navegador, `y` copia |
| Checagens | `A` adiciona, `d` remove, `m` liga/desliga o monitor |
| Túneis | `<CR>` liga/desliga, `A` novo, `o` abre, `d` remove |
| Portas de um servidor remoto | `t` cria túnel para a porta, `c` testa daqui, `o` abre |

> [!NOTE]
> **Rede que bloqueia tudo?** Os itens de conexão (rede local `<leader>kin`,
> túneis `<leader>kit`, firewall `<leader>kif`, compartilhar `<leader>kie`) ficam
> reunidos no subgrupo `<leader>ki`, junto com proxy, VPN, Tor, hotspot e chisel.
> Veja [Independência de rede](18-independencia-de-rede.md) (`:Rede`).

## O painel: `<leader>ks`

Uma tela que vai se completando enquanto os status chegam:

```text
 2 servidor(es) · 1 no ar · 2 container(s) rodando · 3 app(s) publicada(s)

 SERVIDORES (2)
 ◐ vps        ubuntu@1.2.3.4       no ar · 2 de 4 container(s) rodando
 ○ morto      root@10.255.255.1    fora do ar / SSH não responde

 APPS PUBLICADAS (3)
 ● api        vps · sslip.io+HTTPS   https://api.1-2-3-4.sslip.io   HTTP 200 · 85 ms
 ○ teste      vps · IP:porta         http://1.2.3.4:9000             container parado
 ◌ admin      vps · privado          localhost:4000 via túnel (t)    container rodando

 ESTE PC NA REDE LOCAL (192.168.0.10 · wlp2s0)
 ● 5173   node      http://192.168.0.10:5173   aberto na rede
 ◐ 3000   node      só neste PC (127.0.0.1) — o celular não vê · ? explica
```

| Ícone | Significa |
|---|---|
| `●` | no ar, respondendo |
| `○` | fora, parado, sem resposta |
| `◐` | atenção: responde, mas falta algo (sem chave SSH, container parado, app só em localhost) |
| `…` | ainda verificando |
| `◌` | privado (só por túnel) |

**De onde vem cada status:**
- **Servidor:** `docker ps` via SSH. Se o SSH falha, testa a porta 22 para separar
  "fora do ar" de "falta a chave". "2 de 4 containers" = 2 parados (`◐`).
- **App:** acessa o endereço público e mostra o código HTTP e o tempo, ou o motivo
  em português (sem resposta, conexão recusada, DNS não resolve, container parado).
- **Este PC:** programas escutando em portas ≥ 1024, com o endereço da rede local pronto.

| Tecla | Faz |
|---|---|
| `Enter` | no servidor: menu dele · na app: menu de deploy · na porta: copia o endereço · no túnel/monitor: liga/desliga |
| `o` / `y` | abre no navegador / copia o endereço |
| `l` | libera a porta no firewall deste PC **só para a rede local** |
| `n` / `v` | novo servidor / criar VPS na Oracle |
| `w` / `x` / `t` | publicar o projeto atual / containers / túneis |
| `d` | remover o servidor ou a app selecionada (pergunta como) |
| `m` | menu completo (o mesmo de `:Servers`) |
| `a` / `r` | atualizar sozinho a cada 30 s / agora |
| `?` | ajuda: ícones, rede local e formas de publicar |

**Remover (`d`):**

| Selecionado | O que acontece |
|---|---|
| app | você escolhe: **desligar no servidor e tirar da lista** (mantém `~/apps/<nome>`), **só tirar da lista** (continua rodando), ou **desligar e apagar tudo** (inclusive o `.env`, com confirmação) |
| servidor | sai da lista **com as apps e túneis dele**; nada é apagado lá. Para desligar as apps, remova cada uma **antes** |
| host do `~/.ssh/config` | só é ocultado (o arquivo não muda); para mostrar de novo, `:Servers ocultos` |

## Cadastrar um servidor

1. `<leader>kr` → **+ Adicionar servidor**.
2. Nome, host/IP, usuário, porta SSH e chave (vazio = a padrão do ssh).
   - No host vai **só o endereço**. Se digitar `IP:porta`, `http://…` ou `usuario@IP`,
     ele separa sozinho e avisa. Porta 5500 ou 3000 é de app, não de SSH (que costuma ser 22).
   - Avisa quando o IP é da rede local e pergunta antes de cadastrar **este próprio PC**.
3. No menu do servidor: **Copiar minha chave SSH** (`ssh-copy-id`). As telas usam SSH
   **sem senha** e precisam disso.

Os hosts do seu `~/.ssh/config` aparecem sozinhos. Qualquer máquina com SSH vale
como "servidor", inclusive outro PC da sua casa.

## Mexer no servidor sem decorar comando

Menu do servidor (`<leader>kr` → servidor, ou `Enter` nele no painel):

| Opção | Mostra / faz |
|---|---|
| Abrir SSH | um terminal lá |
| Status | carga, memória, disco, rede, processos que mais gastam CPU |
| Portas escutando | o que está aberto lá |
| Serviços (systemd) | os que rodam, os que **falharam** e os que você parou por aqui: status, logs ao vivo, iniciar, reiniciar, parar |
| Docker | logs, shell no container, reiniciar, parar, iniciar, uso de CPU/memória |
| Firewall (ufw) | regras, liberar porta ou IP, remover regra (a do SSH pede `SIM`), ativar (libera antes as portas que o SSH usa de verdade) |
| Preparar servidor · Stack · Oracle: abrir portas | [Publicar](06-publicar.md#preparar-um-servidor) |
| Novo túnel · Testar uma porta daqui · Copiar minha chave | |
| Chaves SSH autorizadas | quem entra **nesse servidor** (avisa antes de remover a sua ou a última) |
| Remover da lista | com as apps e túneis dele (no `~/.ssh/config`: ocultar) |

**Um comando rápido com a saída numa janela:** `<leader>ko` → servidor → comando.

| Exemplo | Para |
|---|---|
| `df -h` | espaço em disco |
| `docker ps` | containers rodando |
| `journalctl -n 50 --no-pager` | últimas linhas do log do sistema |
| `free -h` | memória |
| `docker system prune -f` | limpar imagens e containers parados |

Na janela: `r` repete, `e` edita o comando, `h` mostra o histórico daquele servidor,
`y` copia a saída. Para algo interativo (`htop`, `sudo` com senha, editores), use **Abrir SSH**.

## O dia a dia de uma app publicada

Abra um arquivo do projeto e `<leader>kw`:

| Opção | Quando |
|---|---|
| **▶ Deploy agora** | mudou o código (envia só o que mudou, reconstrói, reinicia) |
| **Logs ao vivo** | algo deu errado; veja o erro na hora |
| **Abrir no navegador** | conferir |
| **Editar .env de produção** | trocar uma chave de API, uma URL (o deploy nunca sobrescreve) |
| **Bancos desta app** | passou a usar Redis, por exemplo |
| **Mudar forma de publicar** | de sslip.io para domínio próprio |
| **Remover** | só da lista, desligar no servidor, ou desligar e apagar tudo |

## A stack de containers do servidor: `<leader>kx`

Tudo fica em `~/stack` no servidor, num `compose.yaml` gerado pelo Neovim.

| Item | Faz |
|---|---|
| **Bancos de dados** | lista de marcar (abaixo) |
| **Abrir um banco no editor** | túnel + senha + a tela do banco, já conectada |
| **Proxy/HTTPS** | Caddy (HTTPS automático, recomendado) ou Nginx + certbot |
| **E-mail** | para os avisos do Let's Encrypt (opcional) |
| **Cloudflare Tunnel** | publicar sem abrir portas (pede o token) |
| **▶ Aplicar** | grava as configs e sobe tudo (`docker compose up -d`) |
| **Status / Logs / Ver senhas** | `docker compose ps`, logs ao vivo, `~/stack/.env` |

| Banco | Porta | Observação |
|---|---|---|
| Postgres 16 | 5432 | |
| MySQL 8.4 | 3306 | |
| Oracle Free 23ai | 1521 | ≥ 2 GB de RAM; minutos para subir na 1ª vez |
| SQL Server 2022 | 1433 | ≥ 2 GB de RAM, só x86-64; edição Express |
| MongoDB 8 | 27017 | em x86-64 a CPU precisa de AVX (o Aplicar confere) |
| Cassandra 5 | 9042 | ≥ 2 GB de RAM |
| Redis 7 | 6379 | um só, compartilhado |

- Nenhum vem marcado; marcar só grava a escolha, e o banco sobe no próximo **Aplicar** (ou deploy).
- **Um container por tipo de banco, um banco por app**: duas apps no mesmo MySQL não disputam tabelas.
- Desmarcar e aplicar remove o container; **os dados ficam no volume**. Remover uma app não apaga o banco dela.
- **Segurança:** o Docker ignora o firewall quando publica portas, por isso bancos e
  apps escutam só em `127.0.0.1` e só o proxy expõe 80/443. Senhas só em `~/stack/.env`.

## Ver o banco do servidor no seu PC

1. `<leader>kx` → **Abrir um banco no editor** → escolha (Postgres, MySQL, Mongo…).
2. O Neovim abre um túnel SSH (porta local = porta do banco + 10000, ex.: 15432; ocupada, usa a próxima livre), lê
   a senha no servidor e abre a tela do banco já conectada (lazysql, dblab no Oracle, vi-mongo, iredis).
3. Rode consultas como se o banco fosse local (`<leader>Dr` roda um `.sql` nele).
   A senha fica só na memória desta sessão. Mais em [Bancos de dados](10-bancos-de-dados.md).

Nenhuma porta de banco fica aberta na internet: tudo passa pelo SSH. À mão:
`<leader>kit` → novo túnel (a pergunta da porta lista os bancos da stack) e a senha em **Ver senhas**.

## Túneis SSH

Um túnel traz uma porta do servidor para o seu PC (`ssh -L`): o Postgres de lá
aparece em `localhost:15432` aqui. Em `<leader>kit`: `A` cria, `<CR>` liga/desliga,
`o` abre, `d` remove. Túneis salvos ligam com um `<CR>`; todos são desligados ao sair do Neovim.

## Saber quando cai

1. `<leader>km` → `A` → cadastre `https://sua-app/health` (ou `IP:5432` para um banco).
2. `m` liga o **monitor**: checa a cada 60 s, **avisa quando cai e quando volta**, e a
   barra de status mostra `󰒍 N fora`.

| Alvo | Conta como no ar quando |
|---|---|
| URL (`https://…`) | responde com HTTP 200–399 |
| `host:porta` | a porta TCP aceita a conexão |

Sem o `curl` neste PC, de uma URL só dá para conferir a porta (a tela diz isso).

## Receita: a app caiu, do aviso ao conserto

Um servidor `vps` com a app `api` publicada, e a checagem já criada como acima.

1. O aviso chega: a barra mostra `󰒍 1 fora`. Abra `<leader>ks`.
2. Leia o ícone, que já separa os casos:

   | No painel | Onde está o problema | Vá para |
   |---|---|---|
   | servidor `○` | a máquina ou a rede | o painel do provedor: ela está ligada? |
   | servidor `◐` (1 de 2 rodando) | um container parou | passo 3 |
   | servidor `●`, app com HTTP 502 | o proxy não alcança a app | passo 3 |
   | servidor `●`, app com HTTP 500 | erro no código | passo 3, e depois o deploy |

3. `Enter` no servidor → **Docker** → o container da `api` → **logs**. Leia a **última**
   mensagem antes de parar, não a primeira.
4. Conserte a causa que o log mostrou:

   | O log diz | Conserto |
   |---|---|
   | variável de ambiente faltando | `<leader>kw` → **Editar .env de produção** e **Deploy agora** (reiniciar não relê o `.env`) |
   | não conecta no banco | `<leader>kx` → **Status**: o banco está de pé? |
   | `no space left on device` | `<leader>ko` → `df -h` e depois `docker system prune -f` |
   | erro do seu código | corrija aqui e `<leader>kw` → **Deploy agora** |

5. Sem deploy no passo 4? No mesmo menu do Docker, **reiniciar**. `r` no painel: a app volta a `●` e o monitor avisa.
6. Anote em duas linhas o que caiu e por quê. Na segunda vez, você já sabe onde olhar.

## O que este PC está expondo

`<leader>kz` lista tudo que está aberto, em duas seções:

| Seção | Exemplos | Teclas |
|---|---|---|
| **Aberto pelo Neovim** | links temporários, Live Server na rede, SSH deste PC, túneis | mostram **quando fecham** e quantos acessos; `x` fecha, `+` dá mais 30 min, `X` fecha tudo |
| **Aberto por fora** | apps que você rodou com `--host`, containers publicados, SSH do sistema | mostram **há quanto tempo**; `K` encerra (com confirmação; de outro usuário, só com `sudo`), `h` cuida do SSH |

| Símbolo | Risco |
|---|---|
| `✖` | alto: na internet, ou SSH aceitando senha |
| `▲` | médio: aberto na rede local |
| `●` | baixo: só neste PC |
| `✔` | nada exposto |

**Vigia automático:** a cada 15 minutos confere o PC e avisa **uma vez** quando algo
está aberto na rede há mais de 2 horas. Nos prazos do que o Neovim abriu, pergunta
(fechar, +30 min, +2 h, sem prazo) e **fecha sozinho** sem resposta em 2 minutos. O
que foi aberto por fora **nunca** é encerrado sozinho (pode ser seu); só avisa.

**Neovim fechado à força** (`kill`, travamento): os programas dos links continuam
rodando. Cerca de 1 minuto depois da próxima abertura ele avisa quais são e pergunta se encerra.

**Link que cai sozinho** sai da lista e você é avisado. **Porta liberada no ufw** para um
compartilhamento é fechada quando ele termina; se você sair do Neovim antes (o `sudo` pede
senha), a próxima abertura avisa e oferece fechar.

Programas de outro usuário ou do sistema aparecem sem nome (`site (HTTP)`, `Samba`…): só o
administrador vê qual é (`sudo ss -tlnp`).

## Serviços e firewall deste PC

| | Linux | macOS | Windows |
|---|---|---|---|
| **Serviços** (`<leader>kS`) | systemd: status, logs, reiniciar, parar | launchd: status, logs ao vivo, reiniciar, parar | serviços do Windows: status, eventos da última hora, reiniciar/parar |
| **Firewall** (`<leader>kif`) | ufw: regras, liberar porta/IP, remover, ativar | firewall por aplicativo: estado, ativar, permitir programa | Firewall do Windows: regras, liberar porta só na rede local, remover as do Neovim |
| **Portas** (`<leader>kp`) | `ss` | `lsof` | `netstat` + `tasklist` |

Parar sempre pergunta. O que derrubaria a sua sessão (`lightdm`, `gdm`, `dbus`, `systemd-logind`,
serviços essenciais do Windows, `com.apple.*`) **não roda por aqui**. Reiniciar a rede ou o Docker
pergunta antes, e o SSH só reinicia com a configuração válida. `K` numa porta também recusa o
próprio Neovim, programas da sessão gráfica e um número de processo que já mudou de dono.

No Windows, ações de administrador abrem uma janela do PowerShell elevada: aceite o aviso (UAC).

## Entrar neste PC de outro aparelho

**Na mesma rede (`<leader>kh`):**
1. No outro aparelho: `ssh-keygen -t ed25519` e copie `~/.ssh/id_ed25519.pub`.
2. Aqui: `<leader>kh` → cole a chave → prazo (1 h, 4 h, 1 dia ou até desligar) → revise a prévia → `Enter`.
3. Ele instala o servidor SSH se faltar, deixa **só chave** (sem senha, sem root),
   autoriza a chave e libera a porta 22 **só para a rede local**.
4. No outro aparelho, rode o comando mostrado no fim (ex.: `ssh voce@192.168.0.10`).

| Sistema | Como liga |
|---|---|
| Linux | instala o `openssh-server` e libera no ufw |
| macOS | liga o *Login Remoto* |
| Windows | instala o **OpenSSH Server** e cria regra no Firewall só para a rede local (janela de administrador) |

A chave só é gravada quando a prévia roda: cancelar não deixa nada.

Com o SSH ligado, `<leader>kh` oferece **desligar**, **endurecer**, **autorizar outra chave** ou **acesso de outra rede**.

- **Endurecer** vale na hora, sem derrubar quem está conectado. Sem nenhuma chave
  autorizada ele para antes de mexer, e se o `sshd` recusar a configuração volta a de antes.
- **Chave com um nome que já existe:** ele pergunta se é **outro aparelho** (os dois entram)
  ou **chave nova do mesmo** (a antiga deixa de entrar).

**De outra rede (link de 1 hora pela porta 443):** `<leader>kh` → **Acesso de outra
rede** → **Abrir por 1 hora**. O comando copiado roda no outro computador (precisa do
`openssl`; no Windows, Git Bash):

```sh
ssh -o ProxyCommand="openssl s_client -quiet -connect HOST:443 -servername HOST" voce@HOST
```

Passa pela 443, então funciona em rede que bloqueia a 22. O SSH continua cifrado de
ponta a ponta. Só funciona **com chave** e aparece em `<leader>kz` como risco alto.

> [!WARNING]
> **Não abra o SSH de casa para a internet pelo roteador.** Para uso eventual, o
> acesso de outra rede; para algo fixo, uma VPS.

### Quem pode entrar: `<leader>kA`

Mostra cada chave de `~/.ssh/authorized_keys` com nome e impressão digital (`SHA256:…`).

| Tecla | Faz |
|---|---|
| `a` | adiciona: recebe do outro aparelho por `curl` (sem digitar), cola, ou usa uma chave deste PC |
| `d` | remove o acesso na hora (pede confirmação) |
| `c` | renomeia (o nome é só um lembrete) |
| `y` | copia a impressão digital |

`●` = chave válida · `✖` = linha quebrada (apague). Para conferir se é o aparelho
certo: `ssh-keygen -lf ~/.ssh/id_ed25519.pub` nele e compare. Antes de cada mudança
fica uma cópia em `~/.ssh/authorized_keys.bak-nvim`.

## Rotina de 5 minutos por semana

1. `<leader>ks`: tudo `●`? Algum `◐`?
2. Menu de cada servidor → **Status**: disco acima de 80%? Limpe imagens velhas
   (`<leader>ko` → `docker system prune -f`).
3. `<leader>kz`: nada aberto que você esqueceu.
4. `<leader>kw` → **Logs** das apps principais: erros repetidos?
5. `<leader>kA`: alguma chave de aparelho que você não usa mais?

## Levar os servidores para outra máquina

Os servidores, checagens, túneis e deploys ficam fora do git (têm IPs). Para levar:
`:Servers exportar` → `:Servers importar` ([Instalação e manutenção](15-instalacao-e-manutencao.md#seus-dados-ficam-fora-do-git)).

## Ideias para mostrar

- Print do `<leader>ks` com 3 apps `●` em formas de publicar diferentes: mostra
  que você sabe operar, não só programar.
- Escreva um "runbook" em markdown (o que fazer quando a app cai) com os atalhos
  acima: é o tipo de documento que equipes de verdade mantêm.

## Pratique

- [ ] Ache em `<leader>kp` uma porta aberta na rede e descubra de qual programa é
- [ ] Cadastre uma checagem de um site em `<leader>km` e outra de uma porta que não existe: leia os dois motivos
- [ ] Com um servidor (vale outro PC da casa): rode `df -h` nele com `<leader>ko`
- [ ] Pare um container de teste e siga a [receita](#receita-a-app-caiu-do-aviso-ao-conserto) até ele voltar
- [ ] Faça a rotina de 5 minutos uma vez, marcando o que encontrou

> [!TIP]
> **A fundo, no manual:** [SSH](../manual/servidores/01-ssh.md) · [systemd e logs](../manual/servidores/02-systemd-e-logs.md) · [Docker](../manual/servidores/03-docker.md) · [Diagnóstico](../manual/rede/01-diagnostico.md)

---

[← Anterior: Publicar](06-publicar.md) · [Índice](00-indice.md) · [Próximo: IA e estudo →](08-ia-e-estudo.md)
