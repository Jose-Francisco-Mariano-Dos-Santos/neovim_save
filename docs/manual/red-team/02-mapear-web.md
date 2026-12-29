# Mapear um site: quem responde e com o quê

[← Manual](../00-indice.md) · Guia: [Red Team](../../guias/19-red-team.md)

> [!NOTE]
> Com a lista de máquinas na mão, a pergunta seguinte é: onde há um site, feito com o quê, e que páginas
> ele tem? Também serve para ver o que o **seu** site conta a qualquer visitante.

> [!WARNING]
> **Só contra o que é seu ou com autorização por escrito.** Rastrear um site envia centenas de pedidos.
> O laboratório desta página fica em `127.0.0.1`.

## Qual usar

| Quero… | Ferramenta | Por quê |
|---|---|---|
| saber quais endereços têm site, com título e tecnologia | httpx | resposta completa numa linha |
| só separar o que responde | httprobe | mínimo; bom no meio de um script |
| ver a cara de muitos sites de uma vez | gowitness | olhar 200 fotos é mais rápido que abrir 200 abas |
| detalhar as tecnologias de **um** site | WhatWeb | reconhece mais produtos |
| saber se há um filtro na frente | wafw00f | explica bloqueios estranhos |
| listar as páginas seguindo os links | katana | entende JavaScript e o `robots.txt` |
| o mesmo, bem simples | hakrawler | lê da entrada padrão, sem configurar |
| achar endereços antigos, sem tocar no site | gau | junta quatro arquivos públicos |
| o mesmo, só no Internet Archive | waybackurls | mostra a data de cada um |

## O laboratório

Um site pequeno, que conta mais do que devia. Todas as seções abaixo usam este:

```sh
mkdir -p ~/lab/web && cd ~/lab/web
cat > site.py <<'FIM'
import os
from http.server import BaseHTTPRequestHandler, HTTPServer

PAGINAS = {
    "/": '<title>Loja do laboratorio</title><a href="/sobre">Sobre</a><script src="/js/app.js"></script>',
    "/sobre": '<title>Sobre</title><a href="/sobre/equipe">Equipe</a><a href="https://exemplo.com/">Fora</a>',
    "/sobre/equipe": "<title>Equipe</title>",
    "/js/app.js": 'fetch("/api/pedidos");',
    "/api/pedidos": "[]",
    "/robots.txt": "User-agent: *\nDisallow: /interno\n",
    "/interno": "<title>Area interna</title>",
}


class Site(BaseHTTPRequestHandler):
    def version_string(self):
        return "servidor" if os.environ.get("LIMPO") else "Apache/2.4.49 (Unix)"

    def do_GET(self):
        corpo = PAGINAS.get(self.path.split("?")[0])
        self.send_response(200 if corpo else 404)
        self.send_header("Content-Type", "text/javascript" if self.path.endswith(".js") else "text/html")
        if not os.environ.get("LIMPO"):
            self.send_header("X-Powered-By", "PHP/7.4.3")
        self.end_headers()
        self.wfile.write((corpo or "nada aqui").encode())


HTTPServer(("127.0.0.1", 8080), Site).serve_forever()
FIM
python3 site.py 2>acessos.log & SITE=$!
printf '127.0.0.1:8080\n127.0.0.1:8081\n' > alvos.txt     # na 8081 não há nada
```

O `acessos.log` guarda cada pedido recebido: abra-o depois de cada ferramenta e veja o rastro dela.
Para limpar no fim: `kill $SITE; cd; rm -r ~/lab/web`.

## httpx

```sh
httpx -l alvos.txt -title -server -td -sc -silent -duc
```

Só a 8080 aparece, com o código `200`, o título, o servidor e o PHP. O `-td` (*tech detect*) deduz a
tecnologia por cabeçalhos e pelo HTML.

| Quero | Opção |
|---|---|
| ver também quem **não** respondeu | `-probe` |
| testar outras portas | `-p 80,443,8080` |
| só certos códigos | `-mc 200,403` |
| ir devagar | `-rl 10 -t 5` (o padrão é 150 pedidos por segundo) |
| guardar para outro programa | `-j -o sites.jsonl` |

> [!TIP]
> No Debian, `/usr/bin/httpx` é **outro** programa, de Python. Se a opção `-l` der erro, é ele: use o
> caminho completo, em geral `~/go/bin/httpx`.

## httprobe

```sh
echo 127.0.0.1 | httprobe -s -p http:8080 -p http:8081
```

Devolve só os endereços que responderam. O `-s` pula as portas 80 e 443; sem ele, testa as duas. Pegue
este quando só precisar filtrar uma lista; para saber algo mais, use o httpx.

## gowitness

```sh
gowitness scan file -f alvos.txt --no-https --write-db
gowitness report server                                   # http://127.0.0.1:7171
```

As fotos vão para `screenshots/`. Sem o `--write-db`, o relatório não tem o que mostrar. Na galeria,
procure telas de login, páginas padrão ("It works!") e mensagens de erro: são sites esquecidos.

Na primeira vez ele baixa um navegador; para usar o seu, `--chrome-path /usr/bin/chromium`. Ele lê o XML
do Nmap direto: `gowitness scan nmap -f antes.xml --write-db`.

## WhatWeb

```sh
whatweb http://127.0.0.1:8080
```

O nível padrão (`-a 1`) faz um pedido só. O `-a 3` faz mais, para confirmar versões, e o `-v` explica
cada achado.

**Cuidado ao ler:** isto é o que o servidor **diz**. Aqui não há Apache nem PHP: são duas linhas de
texto no `site.py`. Trate a versão como pista a confirmar, nunca como falha encontrada.

## wafw00f

WAF é um filtro que fica na frente do site e barra pedidos suspeitos. Saber que existe explica por que
um teste "funciona no laboratório e não lá", e deve constar no relatório.

```sh
wafw00f http://127.0.0.1:8080
```

O certo aqui é `No WAF detected`. Ele manda alguns pedidos com cara de ataque e compara as respostas:
**fica no log** e só cabe com autorização.

**Falso positivo comum:** se diz só que "parece haver" uma proteção (*Generic Detection*), basta o site
responder diferente a um endereço estranho. Só acredite quando ele disser o **nome** do produto.

Num teste autorizado, havendo WAF, peça ao responsável que libere o seu endereço: você quer testar o
site, não o filtro.

## katana

```sh
katana -u http://127.0.0.1:8080 -d 3 -rl 10 -silent -duc
katana -u http://127.0.0.1:8080 -d 3 -rl 10 -jc -kf all -silent -duc
```

O primeiro segue os links. O segundo lê também os arquivos JavaScript (`-jc`) e o `robots.txt` e o
`sitemap.xml` (`-kf`), e por isso acha o `/interno`, que nenhuma página cita.

| Quero | Opção |
|---|---|
| limitar a profundidade | `-d 2`: cada nível multiplica os pedidos |
| parar depois de um tempo | `-ct 5m` |
| não tocar numa parte | `-cos 'logout\|excluir'` |
| site que só existe com JavaScript | `-headless` (abre um navegador; bem mais lento) |

> [!WARNING]
> Um rastreador clica em **tudo**. Com sessão aberta, isso inclui "excluir" e "sair". Rastreie sem
> login, ou com uma conta de teste num ambiente de teste.

## hakrawler

```sh
echo http://127.0.0.1:8080 | hakrawler -d 3 -u
```

O `-u` tira os repetidos. Ele mostra também o link para fora (`exemplo.com`), mas não entra nele: serve
para ver de que terceiros a página depende.

## gau

```sh
gau --o antigos.txt exemplo.com                           # troque pelo seu domínio
```

Pergunta a arquivos públicos da web que endereços já viram no domínio. O alvo não recebe nada. Procure
no resultado o que já devia ter saído do ar: `.sql`, `.zip`, `.bak`, `/teste`, e parâmetros com cara de
senha (`token=`).

| Quero | Opção |
|---|---|
| incluir subdomínios | `--subs` |
| ignorar imagens e estilos | `--blacklist png,jpg,css,svg` |
| só a partir de uma data | `--from 202601` |

## waybackurls

```sh
echo exemplo.com | waybackurls -dates | sort -r | head
```

Só o Internet Archive, com a data da captura. Para saber quais ainda existem, no **seu** domínio:
`httpx -l antigos.txt -mc 200 -rl 10 -silent -duc`.

Achou um segredo num endereço antigo? Troque o segredo: a cópia pública não é sua para apagar. Veja
[Proteger segredos](../blue-team/08-proteger-segredos.md).

## Receita: o que o site conta sem ninguém perguntar

**Situação:** um visitante qualquer consegue saber que programas o site usa?

**Prepare:** o laboratório do começo da página, ligado.

**Rode** antes e depois de esconder os cabeçalhos:

```sh
whatweb --color=never http://127.0.0.1:8080
kill $SITE; sleep 1
LIMPO=1 python3 site.py 2>>acessos.log & SITE=$!
sleep 1; whatweb --color=never http://127.0.0.1:8080
katana -u http://127.0.0.1:8080 -kf all -silent -duc
```

**Confira:** antes aparecem `Apache[2.4.49]` e `PHP[7.4.3]`; depois, só `HTTPServer[servidor]`. O título
continua, porque é público de propósito. O katana ainda acha o `/interno`.

**Explique:** a versão ajuda quem ataca a escolher a falha certa e não ajuda nenhum visitante. Esconder
**não corrige** nada: só tira o site das buscas automáticas. Atualizar é o que resolve. O `/interno`
mostra o outro engano: o `robots.txt` é um pedido aos buscadores e, para uma pessoa, é um mapa. Área
interna se protege com login.

**Limpe:** `kill $SITE; cd; rm -r ~/lab/web`.

## Do lado da defesa

| Rastro | Como perceber | Como corrigir |
|---|---|---|
| um endereço pede dezenas de páginas em segundos | [GoAccess ou lnav](../blue-team/04-logs-e-caca.md) no log de acesso | limite de pedidos no servidor web |
| `User-Agent` de ferramenta (`WhatWeb/0.5.5`) | filtro no log | não conte com isso: é um campo que qualquer um troca |
| versão nos cabeçalhos | `curl -I` no seu site | nginx: `server_tokens off;` · Apache: `ServerTokens Prod` · PHP: `expose_php = Off` |
| site esquecido no ar | gowitness na sua rede todo mês | desligar |

## Erros comuns

| Mensagem ou sintoma | Causa |
|---|---|
| httpx: opção `-l` desconhecida | é o `httpx` do Python |
| gowitness: o relatório abre vazio | faltou o `--write-db` |
| katana devolve só a primeira página | o site monta tudo com JavaScript: `-headless` |
| hakrawler não mostra nada | falta o `http://`, ou o site redireciona para outro domínio (`-subs`) |

## Pratique

- [ ] Rode cada ferramenta e conte no `acessos.log` quantos pedidos ela fez
- [ ] Acrescente ao `site.py` uma página sem link e veja quem a encontra
- [ ] Rode o WhatWeb num site **seu** e tire a versão dos cabeçalhos
- [ ] Rode o gau no **seu** domínio e procure um endereço que não devia ter existido

---

[← Portas e DNS](01-portas-e-dns.md) · [Manual](../00-indice.md) · [Descobrir conteúdo →](03-descobrir-conteudo.md)
