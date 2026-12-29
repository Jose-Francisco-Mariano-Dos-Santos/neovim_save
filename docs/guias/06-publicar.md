# Publicar

[← Índice](00-indice.md)

> [!NOTE]
> **Você vai precisar:** para link temporário, nada (o `cloudflared` é instalado na
> hora). Para servidor fixo: uma VPS Linux com SSH (a da Oracle é grátis), `rsync`
> ou `tar` neste PC (`:DevCheck` grupo Servidores e rede).
> **No fim você sabe:** mandar um link de algo que roda no seu PC, preparar uma VPS
> com segurança, publicar com HTTPS (com ou sem domínio) e atualizar com um atalho.

## Qual caminho

| Quem precisa ver | Por quanto tempo | Use |
|---|---|---|
| Você, no celular, mesma rede | agora | [Mostrar no celular](05-web-e-apis.md#mostrar-no-celular) |
| Alguém de fora | horas | link temporário: `<leader>kie` ([receita](#receita-link-temporário-em-2-minutos)) |
| Qualquer pessoa | sempre | servidor (VPS) + `<leader>kw` ([receita](#receita-vps-do-zero-até-https)) |
| Só você, de qualquer lugar | sempre | VPS em modo **Privado** + túnel ([receita](#receita-painel-privado)) |

## Receita: link temporário em 2 minutos

Sem servidor, sem conta, sem abrir porta no roteador.

1. Rode a app (ex.: `npm run dev` na 5173).
2. `<leader>kie` → **App (porta)** → escolha 5173 → prazo (ex.: 1 hora).
3. Em ~10 s o link `https://….trycloudflare.com` está **copiado**. Mande.
4. Ao vencer, o Neovim pergunta se fecha (sem resposta em 2 minutos, fecha sozinho).
   Ao sair do Neovim, fecha também.
5. A mesma porta de novo: ele avisa que já está aberta e oferece manter o link ou **trocar** (fecha o antigo).

Tudo que está aberto fica em `<leader>kz`, com `x` para fechar na hora.

### Compartilhar uma pasta

`<leader>kie` → **Pasta** serve arquivos (fotos, um executável, um PDF) para quem tiver o link:

| Opção | Quem acessa | O que fica exposto |
|---|---|---|
| **Pasta** | internet **ou** rede local | só a pasta escolhida, **somente leitura** |
| **App (porta)** | internet | só aquela app; nada do resto do PC |

**Como a pasta é protegida:**
- o endereço leva um **código aleatório** (`https://…/9f3a7c1e02bd/`); sem ele, tudo dá 404;
- `..` (mesmo codificado, `%2e%2e`) e links simbólicos para fora dão 404;
- **arquivos ocultos nunca são servidos:** `.env`, `.git`, `.ssh`…;
- só leitura (GET/HEAD); o resto dá 405;
- pastas recusadas: a home inteira, `/`, `~/.ssh`, `~/.config`, `~/.local` e as do sistema;
- antes de abrir, avisa se houver arquivo com cara de sensível (`*.pem`, `*.key`, `id_rsa`, "senha").

**Exemplo: mandar as fotos da viagem.**
1. `<leader>kie` → **Pasta** → `~/Imagens/viagem`.
2. **Internet** → **1 hora**.
3. Em ~10 s o link está **copiado**. A pessoa vê a lista e baixa o que quiser; a
   tela de Segurança conta os acessos.

**Rede local** no passo 2 dá um endereço `http://192.168.x.x:<porta>/<código>/` para quem está no mesmo Wi-Fi.

**Como o link funciona:** usa o `cloudflared` (grátis, **sem conta**); o túnel **sai**
do seu PC, então não precisa abrir porta no roteador (funciona até com CGNAT). O
endereço muda a cada vez. Em rede que bloqueia a Cloudflare (escolas, empresas), ou
se o `cloudflared` falhar, o Neovim troca sozinho para o **link reserva** do pinggy.io pela porta 443
(`https://….free.pinggy.net/<código>/`, no máximo 1 hora). Se até isso for
bloqueado, a cascata ainda tenta o seu servidor **chisel** e, por fim, a internet
do celular — veja [Independência de rede](18-independencia-de-rede.md) (`<leader>kiP`).

### Mandar um arquivo direto para um servidor

Sem link: `<leader>Ucg` compacta a pasta em `.tar.gz` e `<leader>Ue` →
`ubuntu@1.2.3.4:~/` envia por `scp`. Do outro lado: `tar xzf arquivo.tar.gz`.

## Receita: VPS do zero até HTTPS

A VPS grátis da Oracle (Free Tier) serve bem. Qualquer servidor Linux com SSH também.

**1. Ter o servidor**
- Com o `oci` configurado: `<leader>kv` cria a VPS e já a cadastra ([Oracle Cloud](#oracle-cloud-free-tier)).
- Sem ele: crie pelo painel da Oracle (o `<leader>kv` mostra onde clicar) e
  cadastre em `<leader>kr` → **+ Adicionar servidor** (só o IP no campo host).
- No menu do servidor: **Copiar minha chave SSH**.

**2. Preparar** — `<leader>kb`, na ordem, aceitando cada prévia com `<CR>` (detalhes em [Preparar um servidor](#preparar-um-servidor)).

**3. Publicar** — abra um arquivo do projeto e `<leader>kw`:
1. nome da app, servidor, **Container**;
2. porta em que a app escuta (detecta o padrão);
3. bancos que ela usa (ex.: Postgres; ela recebe `DATABASE_URL` sozinha);
4. forma de publicar: **Sem domínio, com HTTPS (sslip.io)**;
5. primeiro deploy: sim.

No fim: **"No ar: https://app.1-2-3-4.sslip.io"**.

**Atualizar depois:** mudou o código, `<leader>kw` → **▶ Deploy agora**.

## Preparar um servidor

**A ideia:** no servidor fica só o essencial (segurança e Docker); todo o resto roda
em containers (bancos, proxy com HTTPS, Cloudflare Tunnel, as suas apps). **Todo
script aparece antes numa prévia editável:** `<CR>` executa, `q` cancela.

Funciona em Ubuntu, Debian, Oracle Linux, RHEL e parecidos, Fedora e Amazon Linux
(neste, o fail2ban pode não existir: o passo diz isso).

`<leader>kb` inspeciona o servidor (sistema, usuário, sudo, firewall, Docker, se é
Oracle) e marca com **✓** os passos já feitos. Rode na ordem:

| Passo | O que faz | Por quê |
|---|---|---|
| 1. Usuário com sudo + chave | cria o seu usuário, soma as suas chaves às que ele já tiver, **testa o login** e pergunta se passa a usá-lo | não trabalhar como root; **diga sim** |
| 2. Endurecer SSH | desliga login por senha e de root; só deixa rodar se você já entra com outro usuário; se o `sshd` recusar a configuração, volta a anterior | robôs param de tentar; você nunca fica trancado para fora |
| 3. Firewall | escolha "SSH + 80/443" se vai ter sites (ufw no Ubuntu/Debian, firewalld no Oracle Linux). Lista as portas em uso que vão fechar; marque as que continuam abertas | só o necessário aberto |
| 4. fail2ban | bloqueia por 1 h quem erra o login 5 vezes; um `jail.local` seu não é alterado | menos tentativas e menos lixo no log |
| 5. Docker + Compose | instala e limita os logs dos containers (10 MB × 3); um `daemon.json` seu não é alterado, e reiniciar com containers rodando é perguntado | onde tudo vai rodar |
| 6. SSH também na 443 | o SSH passa a atender nas duas portas; se recusar a mudança, volta tudo como estava. Não serve para servidor com sites em HTTPS: a 443 é do proxy | entrar de redes que só liberam sites (escola, empresa) |

Na Oracle, abra 80/443 **também** na Security List: menu do servidor →
**Oracle Cloud: abrir portas**.

## O deploy por dentro

**Na primeira vez**, `<leader>kw` pergunta:

| Pergunta | Detalhe |
|---|---|
| Nome da app | vira o nome do container/serviço (nomes de serviços, como `redis` e `caddy`, são recusados) |
| Servidor | um dos cadastrados |
| Como rodar | **Container** (recomendado; se não houver `Dockerfile`, oferece criar para Node, Maven, Gradle ou Go) ou **serviço systemd** (o Java ou o Node precisa estar no servidor; Maven, Gradle e o `npm run build` rodam **neste PC** antes do envio) |
| Porta | detectada: Node 3000, Java/Go 8080. Se já for de outra app do servidor, pede outra |
| Bancos que a app usa | já sugeridos pelo `compose.yaml` do projeto; banco que não estava no servidor é ligado sozinho |
| Como publicar | uma das [5 formas](#as-5-formas-de-publicar) |

**O que o deploy faz:**
1. Envia o código para `~/apps/<nome>`, **sem** `.git`, `node_modules`, `target`,
   `build`, `dist` e `.env` (com `rsync` nos dois lados, manda só o que mudou; no
   Windows ou sem ele no servidor, `tar` + `ssh`, numa pasta temporária que só troca no fim).
   - Arquivo de `build/` ou `dist/` que **está no git** é código seu e vai.
   - **Só existe no servidor** (uploads, banco SQLite, código que você apagou aqui)?
     Aparece uma lista: tudo **fica**, e você marca o que apagar.
   - **`.env.production`, `.env.local`…** podem ter senhas: ele avisa e você escolhe
     quais vão. Next.js e Vite precisam do `.env.production` para compilar.
2. Compara com o que já roda lá: app, banco, proxy ou site que não está na lista
   deste PC (publicado de outro computador, ou removido só da lista) aparece para
   você dizer o que **fica** e o que **sai**.
3. No servidor, atualiza a stack, reconstrói e reinicia a app e libera as portas.
4. Avisa: **"No ar: https://…"**. Se a resposta que chega aqui não é a mesma que a app
   dá dentro do servidor, avisa: pode ser a página de bloqueio da rede em que você está.

Os arquivos anteriores da stack ficam em `~/stack/copias` (as 10 últimas). No envio
por `tar`, se a app nova não responder, o código anterior continua em `~/apps/.<nome>.antigo`.

**Variáveis que a app recebe sozinha:** `PORT` e as dos bancos marcados. O banco de
cada app tem o nome dela (`minha-loja` → `minha_loja`):

| Banco | Variáveis |
|---|---|
| Postgres | `DATABASE_URL` (`postgresql://app:senha@postgres:5432/minha_loja`) |
| MySQL | `DATABASE_URL`, `MYSQL_URL` |
| Oracle | `DATABASE_URL`, `ORACLE_URL` (cada app é um usuário) |
| SQL Server | `DATABASE_URL`, `MSSQL_URL` |
| MongoDB | `MONGODB_URL` |
| Cassandra | `CASSANDRA_HOSTS`, `CASSANDRA_PORT`, `CASSANDRA_DC`, `CASSANDRA_KEYSPACE`, `CASSANDRA_USER`, `CASSANDRA_PASSWORD` |
| Redis | `REDIS_URL` |

Com banco relacional, também `SPRING_DATASOURCE_URL/USERNAME/PASSWORD` (Spring) e
`DB_CONNECTION`, `DB_HOST`, `DB_PORT`, `DB_DATABASE`, `DB_USERNAME`, `DB_PASSWORD`
(Laravel). Com mais de um relacional, `DATABASE_URL` aponta para o primeiro nesta
ordem: Postgres, MySQL, Oracle, SQL Server. Trocar: `<leader>kw` → **Bancos desta app**.

> [!WARNING]
> **A app precisa escutar em `0.0.0.0`** (não só `localhost`) na porta configurada,
> ou ler a variável `PORT`. Os templates já fazem isso.

## As 5 formas de publicar

| Forma | Endereço | Para |
|---|---|---|
| 1. Domínio próprio + HTTPS | `https://api.seusite.com.br` | produção |
| 2. sslip.io | `https://app.1-2-3-4.sslip.io` | mostrar hoje, sem domínio |
| 3. Cloudflare Tunnel | `https://app.seusite.com.br` | nenhuma porta aberta no servidor |
| 4. IP:porta | `http://1.2.3.4:9000` | só ver se sobe (sem HTTPS) |
| 5. Privado | `http://localhost:4000` via túnel | painel interno, banco, testes |

Cada app do mesmo servidor pode usar uma forma diferente; troque em `<leader>kw` → **Mudar forma de publicar**.
Ao sair de **IP:porta**, a porta antiga é fechada no firewall do servidor no próximo Aplicar ou
deploy (menos se for a do SSH, 80, 443 ou de outra app).

### Receita: domínio próprio

1. No painel do domínio (Registro.br, Cloudflare…), crie um registro **A**:
   nome `api` (ou `@`), valor = IP do servidor. Na Cloudflare, nuvem **cinza** (DNS only) na primeira vez.
2. `<leader>kw` → **Mudar forma de publicar** → **Domínio próprio + HTTPS** → `api.seusite.com.br`.
3. Na primeira vez, escolha o proxy (**Caddy**, recomendado, ou Nginx + certbot) e o e-mail.
4. Deploy. O certificado sai sozinho assim que o DNS responder (o Caddy tenta de
   novo sozinho; no Nginx, rode **Aplicar** em `<leader>kx`).

Se o DNS ainda não aponta, aparece o registro exato que falta criar.

### sslip.io: HTTPS sem domínio

O endereço `app.203-0-113-5.sslip.io` sempre aponta para `203.0.113.5`, sem
cadastro. `<leader>kw` → **Sem domínio, com HTTPS** → deploy. O campo *host* do
servidor precisa ser o **IP**; se o IP mudar, o endereço muda.

### Cloudflare Tunnel: sem abrir portas

Precisa de conta Cloudflare e de um domínio gerenciado por ela.

1. https://one.dash.cloudflare.com → **Networks → Tunnels → Create a tunnel** → **Cloudflared** → um nome.
2. Copie o **token** (o texto depois de `--token`).
3. `<leader>kw` → **Cloudflare Tunnel** → cole o token (vai só para `~/stack/.env` no servidor;
   se você fechar o Neovim antes do deploy, ele pede o token de novo).
4. Deploy.
5. No painel do túnel → **Public Hostname → Add**: subdomínio e, em *Service*, `HTTP` → `localhost:<porta da app>`.

Um túnel serve várias apps (um hostname por porta). Trocar o token: `<leader>kx` → desmarque e marque **Cloudflare Tunnel**.

### IP:porta: teste rápido

1. `<leader>kw` → **IP:porta** → porta pública (ex.: 9000) → deploy.
2. Acesse `http://IP:9000` (na Oracle, abra a porta também).

A porta não pode ser a do SSH, a de outra app, nem 80/443 quando o proxy já as usa.
Num site só com `index.html`, abra o `index.html` antes do `<leader>kw`. **Sem HTTPS,
senhas e cookies trafegam abertos**: use só para testar.

### Receita: painel privado

Para um painel de administração, um banco, um ambiente de testes:

1. `<leader>kw` → forma **Privado**: a app escuta só em `127.0.0.1` do servidor.
2. `<leader>kit` → novo túnel para a porta da app.
3. `http://localhost:<porta>` no seu PC, enquanto o túnel estiver ligado.

## Oracle Cloud (Free Tier)

**Dois firewalls:** além do firewall do servidor, a Oracle tem um **fora** da VPS (a
*Security List*). As portas 80/443 (ou outra) precisam ser abertas nos dois.

**Com o `oci` CLI (automático):** instale pelo `:DevCheck` (Servidores e rede) e configure uma vez:

1. `oci setup config`.
2. Informe o OCID do usuário e o da tenancy (painel → ícone de perfil → *My profile* / *Tenancy*).
3. Região (ex.: `sa-saopaulo-1`); deixe ele gerar a chave de API.
4. Painel → *My profile* → **API keys → Add API key** → cole `~/.oci/oci_api_key_public.pem`.
5. Teste: `oci iam region list`.

Depois, `<leader>kv`:
1. nome e **shape** — **A1.Flex ARM** (grátis até 4 núcleos e 24 GB no total) ou **E2.1.Micro** (AMD, 1 GB);
2. sistema: Ubuntu 24.04/22.04 (usuário `ubuntu`) ou Oracle Linux 9 (`opc`);
3. subnet pública, Availability Domain e a sua chave SSH;
4. ele cria, espera ficar pronta, **cadastra o servidor** e oferece abrir 80/443;
5. espere ~1 minuto e rode `<leader>kb`.

**Sem o CLI:** `<leader>kv` e **Oracle Cloud: abrir portas** mostram o passo a passo
do painel (onde clicar, o que escolher). Depois cadastre em `<leader>kr`.

| Problema na Oracle | O que fazer |
|---|---|
| "Out of host capacity" (comum no A1 grátis) | outro Availability Domain, menos núcleos, ou mais tarde |
| "Nenhuma subnet pública" | *Networking → Virtual cloud networks → Start VCN Wizard → Create VCN with Internet Connectivity* |
| Imagem não roda | a VPS A1 é **ARM**; Postgres, Redis, Caddy, Nginx têm versão ARM e as apps são construídas lá |

## Antes de publicar, confira

| Item | Por quê |
|---|---|
| A app escuta em `0.0.0.0` ou lê `PORT` | senão o container não recebe nada (os templates já fazem) |
| Segredos em `.env`, não no código | o deploy **não envia** `.env`; o de produção se edita em `<leader>kw` → **Editar .env** |
| Rota `/health` | o monitor e você sabem se está vivo ([Gerenciar](07-gerenciar.md#saber-quando-cai)) |
| `<leader>aR` no código | uma revisão antes de expor ([IA](08-ia-e-estudo.md)) |

## Problemas comuns

| Sintoma | O que fazer |
|---|---|
| Site não abre depois do deploy | 80/443 na Security List (Oracle)? DNS aponta para o IP? app em `0.0.0.0` e na porta certa? `<leader>kw` → **Logs ao vivo** |
| HTTPS não sai (Nginx) | confira o DNS e rode **Aplicar** de novo em `<leader>kx` |
| "sem acesso SSH não interativo" | falta a chave: menu do servidor → **Copiar minha chave SSH** |
| Deploy: "é preciso rsync ou tar" | `:DevCheck`; no Windows 10/11 o `tar` já vem |
| `root` recusado | servidores preparados não aceitam root: cadastre o seu usuário (o deploy oferece **Corrigir IP/porta/usuário**) |

## Ideias para mostrar

- Link HTTPS no README do projeto + badge "no ar": quem avalia clica e vê.
- Mesma VPS, várias apps: portfólio, API, painel privado. Cada uma com uma forma
  de publicar diferente, todas no `<leader>ks`.
- Página de status: veja [Ideias de projetos](09-ideias-de-projetos.md#página-de-status-dos-seus-serviços).

## Pratique

- [ ] Mostre uma app sua por link temporário e feche em `<leader>kz` antes do prazo
- [ ] Compartilhe uma pasta e confira que um arquivo oculto dentro dela dá 404
- [ ] Passe a lista [Antes de publicar, confira](#antes-de-publicar-confira) num projeto seu
- [ ] Com uma VPS: publique, mude uma palavra na página e faça o deploy de novo

> [!TIP]
> **A fundo, no manual:** [Caddy e HTTPS](../manual/servidores/06-caddy-e-https.md) · [Compose](../manual/servidores/04-compose.md) · [SSH](../manual/servidores/01-ssh.md) · [GitHub Actions](../manual/servidores/07-github-actions.md)

---

[← Anterior: Web e APIs](05-web-e-apis.md) · [Índice](00-indice.md) · [Próximo: Gerenciar →](07-gerenciar.md)
