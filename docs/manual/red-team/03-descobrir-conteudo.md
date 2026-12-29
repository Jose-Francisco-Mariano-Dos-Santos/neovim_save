# Descobrir conteúdo: o que não tem link

[← Manual](../00-indice.md) · Guia: [Red Team](../../guias/19-red-team.md)

> [!NOTE]
> Um rastreador só acha o que tem link. Aqui se faz o contrário: testar uma lista de nomes prováveis
> (`/admin`, `/backup.zip`) e ver o que existe. Rode no seu site antes que outro rode.

> [!WARNING]
> **Só contra o que é seu ou com autorização por escrito.** São milhares de pedidos: em site pequeno,
> sem limite, o teste **derruba o serviço**. O laboratório desta página fica em `127.0.0.1`.

## Qual usar

| Quero… | Ferramenta | Por quê |
|---|---|---|
| controle fino, em qualquer parte do pedido | ffuf | a palavra entra onde você puser `FUZZ` |
| entrar nas pastas achadas sozinho | feroxbuster | recursivo e filtra a página de erro sem pedir |
| algo simples, que avisa quando não vai funcionar | Gobuster | testa a página de erro antes de começar |
| começar sem escolher lista | dirsearch | traz lista e extensões prontas |
| achar parâmetros escondidos (`?debug=`) | Arjun | os outros procuram páginas, este procura opções |

Todos dependem de duas coisas: a **lista** e a **página de erro**. A lista comum é a
[SecLists](https://github.com/danielmiessler/SecLists), pasta `Discovery/Web-Content`: comece pela
`common.txt`, com menos de 5 mil nomes. Lista maior demora mais e raramente acha mais.

## Antes de tudo: calibrar

Peça uma página que não existe:

```sh
curl -s -o /dev/null -w '%{http_code} %{size_download}\n' http://127.0.0.1:8082/nao-existe-123
```

| Resposta | O que fazer |
|---|---|
| `404` | o código basta: as ferramentas funcionam como estão |
| `200` | o site diz que **tudo** existe: filtre pelo tamanho que apareceu |
| `403` ou `429` | há um limite ou filtro: diminua a velocidade |

## O laboratório

Um site com duas pastas escondidas e um defeito comum: a página de erro responde `200`.

```sh
mkdir -p ~/lab/conteudo && cd ~/lab/conteudo
cat > site.py <<'FIM'
import os
from http.server import BaseHTTPRequestHandler, HTTPServer
from urllib.parse import parse_qs, urlparse

PAGINAS = {
    "/": "<h1>Inicio</h1>",
    "/admin/": "<h1>Entrar no painel</h1><form><input name=usuario></form>",
    "/backup/": "<h1>Arquivos antigos</h1>",
    "/backup/site.zip": "conteudo de mentira",
}


class Site(BaseHTTPRequestHandler):
    def do_GET(self):
        url = urlparse(self.path)
        if url.path + "/" in PAGINAS:  # /admin manda para /admin/, como um servidor de verdade
            self.send_response(301)
            self.send_header("Location", url.path + "/")
            return self.end_headers()
        corpo = PAGINAS.get(url.path)
        if url.path == "/busca":
            corpo = "resultado" + (" modo de teste ligado" if "debug" in parse_qs(url.query) else "")
        self.send_response(404 if not corpo and os.environ.get("CERTO") else 200)
        self.send_header("Content-Type", "text/html")
        self.end_headers()
        self.wfile.write((corpo or "Ops, pagina nao encontrada").encode())


HTTPServer(("127.0.0.1", 8082), Site).serve_forever()
FIM
printf 'admin\nbackup\nlogin\nteste\nimagens\nsite\n' > palavras.txt
python3 site.py 2>acessos.log & SITE=$!
```

Para limpar no fim: `kill $SITE; cd; rm -r ~/lab/conteudo`.

## ffuf

```sh
ffuf -w palavras.txt -u http://127.0.0.1:8082/FUZZ -rate 20
ffuf -w palavras.txt -u http://127.0.0.1:8082/FUZZ -rate 20 -fs 26
```

O primeiro diz que as seis palavras existem; quatro têm o mesmo tamanho, 26, que é o da página de
erro. O segundo esconde (`-fs`) esse tamanho, e sobram `admin` e `backup`, com `301`: são pastas.

| Quero | Opção |
|---|---|
| que ele calibre sozinho | `-ac`; confira o resultado com o `curl` |
| filtrar quando o tamanho varia | `-fw 4` (palavras) ou `-fr 'nao encontrada'` (texto); o `-fl` conta linhas e, aqui, esconderia tudo |
| testar extensões | `-e .zip,.bak,.sql` |
| entrar nas pastas | `-recursion -recursion-depth 1`, com o `-fs` também |
| parar se o site começar a recusar | `-sf` |
| guardar | `-o achados.html -of html` |

O tamanho varia quando a página de erro repete o endereço pedido: aí filtre por palavras ou por texto.

## feroxbuster

```sh
feroxbuster -u http://127.0.0.1:8082 -w palavras.txt -x zip -d 2 --rate-limit 20 --no-state
```

Ele percebe sozinho a página de erro ("404-like response") e a esconde. Entra em `/backup/` e acha o
`site.zip`.

| Quero | Opção |
|---|---|
| não entrar nas pastas | `-n` |
| deixar uma parte de fora | `--dont-scan /sair` |
| diminuir quando aparecem erros | `--auto-tune` |
| procurar cópias do que achar (`.bak`, `~`) | `-B` |

O `-d` é a profundidade: o padrão é 4, e cada pasta achada repete a lista **inteira**. O
`--rate-limit` vale por pasta, então várias ao mesmo tempo somam: `-L 1` faz uma de cada vez.

## Gobuster

```sh
gobuster dir -u http://127.0.0.1:8082 -w palavras.txt -t 2 --delay 100ms
```

Aqui ele **se recusa** a começar: pediu um endereço aleatório e recebeu `200`. É o melhor aviso de que
falta calibrar. Com `--xl 26` (ignorar esse tamanho) ele roda e acha as duas pastas.

| Modo | Procura |
|---|---|
| `dir` | páginas e pastas |
| `vhost` | sites diferentes no mesmo endereço, pelo nome |
| `dns` | subdomínios: prefira o [dnsx](01-portas-e-dns.md#dnsx) |
| `fuzz` | onde você puser `FUZZ`, como o ffuf |

As opções mudaram na versão 3: em tutorial antigo, sem o nome do modo, o comando não funciona.

## dirsearch

```sh
dirsearch -u http://127.0.0.1:8082 -w palavras.txt --max-rate 20 -t 2
```

Sem o `-w`, usa a lista própria, com milhares de nomes. O `-e php,zip` troca o `%EXT%` da lista por
essas extensões; numa lista comum, só tem efeito junto com o `-f`. Grava um relatório em `reports/`.

> [!TIP]
> No Debian 13, o pacote pode parar com `No module named 'pkg_resources'`: ele usa uma biblioteca que
> não pede. Resolva com `sudo apt install python3-setuptools`.

## Arjun

Páginas às vezes aceitam opções que ninguém documentou, como um `?debug=1` esquecido.

```sh
arjun -u http://127.0.0.1:8082/busca --rate-limit 50
```

Tem de achar `debug`. Ele manda centenas de nomes por pedido e, quando a resposta muda, divide o grupo
até sobrar o culpado: por isso acha entre milhares com pouco mais de cem pedidos.

| Quero | Opção |
|---|---|
| testar um formulário | `-m POST` (ou `JSON`): só em ambiente de teste, porque pode **gravar** dados |
| site instável | `--stable` (bem mais lento) |
| usar a minha lista | `-w parametros.txt` |

Achar o parâmetro não é achar falha. Abra a página com e sem ele e veja o que muda.

## Receita: a página de erro que mente

**Situação:** a ferramenta diz que o site tem `/login`, `/teste` e `/imagens`. Tem mesmo?

**Prepare:** o laboratório do começo da página, ligado.

**Rode** duas ferramentas e depois corrija o site:

```sh
ffuf -s -w palavras.txt -u http://127.0.0.1:8082/FUZZ
gobuster dir -q -u http://127.0.0.1:8082 -w palavras.txt
kill $SITE; sleep 1
CERTO=1 python3 site.py 2>corrigido.log & SITE=$!
sleep 1
ffuf -s -w palavras.txt -u http://127.0.0.1:8082/FUZZ
gobuster dir -q -u http://127.0.0.1:8082 -w palavras.txt
grep -c '" 404' corrigido.log
```

**Confira:** antes, o ffuf lista as seis palavras e o Gobuster se recusa. Depois, os dois acham só
`admin` e `backup`, sem filtro nenhum, e o log mostra os `404`.

**Explique:** as ferramentas acreditam no código da resposta. Quem defende também: com `200` para tudo,
a varredura **não aparece** no log como erro. Com `404` de verdade, uma sequência deles é o alarme. O
`/backup` é o achado sério: tire-o do servidor, porque nome difícil não é proteção.

**Limpe:** `kill $SITE; cd; rm -r ~/lab/conteudo`.

## Como ler o que apareceu

| Código | Significa | Faça |
|---|---|---|
| `200` | existe e abriu | abra e veja se devia ser público |
| `301`, `302` | existe e manda para outro lugar | veja para onde: em geral, o login |
| `401`, `403` | existe, e você não entra | está protegido: anote, e pare aí se o acordo não cobrir |
| `500` | o pedido quebrou o programa | diminua o ritmo e avise o responsável |

## Do lado da defesa

| Rastro | Como perceber | Como corrigir |
|---|---|---|
| centenas de `404` do mesmo endereço | [GoAccess](../blue-team/04-logs-e-caca.md) no log de acesso | jail do [Fail2ban](../blue-team/02-detectar-invasao.md) que conta `404` |
| muitos pedidos por segundo | o mesmo log | limite no servidor (nginx: `limit_req`) |
| `.zip`, `.sql`, `.bak`, `.git` ao alcance | rode o ffuf no seu site com essas extensões | tirar da pasta pública |
| parâmetro de depuração ligado | Arjun no ambiente de teste | remover do código, não esconder |

## Erros comuns

| Mensagem ou sintoma | Causa |
|---|---|
| tudo existe | a página de erro responde `200`: calibre |
| nada existe, nem o que você sabe que há | o filtro esconde demais, ou falta a `/` no fim do endereço |
| Gobuster: `matches the provided options for non existing urls` | o mesmo que "tudo existe": use `--xl` |
| começou bem e passou a dar `403` ou `429` | você foi limitado: diminua o ritmo |
| Arjun: `URL doesn't seem to be a webpage` | a resposta não traz `Content-Type`, ou não é uma página |

## Pratique

- [ ] Faça a página de erro do `site.py` repetir o endereço e ache um filtro que funcione
- [ ] Encontre o `/backup/site.zip` com o ffuf, usando `-e` e a recursão
- [ ] Compare no `acessos.log` quantos pedidos cada ferramenta fez
- [ ] Procure `.zip` e `.bak` num site **seu**, com `-rate 5`

---

[← Mapear um site](02-mapear-web.md) · [Manual](../00-indice.md) · [Vulnerabilidades web →](04-vulnerabilidades-web.md)
