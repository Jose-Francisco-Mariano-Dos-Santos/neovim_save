# Vulnerabilidades web: achar, confirmar, corrigir

[← Manual](../00-indice.md) · Guia: [Red Team](../../guias/19-red-team.md)

> [!NOTE]
> Aqui a pergunta muda de "o que existe" para "o que está errado". As ferramentas dão uma lista de
> suspeitas; o trabalho é separar o que é falha, confirmar uma vez e corrigir o código.

> [!WARNING]
> **Só contra o que é seu ou com autorização por escrito**, e de preferência numa cópia de teste. Estas
> ferramentas mandam ataques de verdade: podem gravar lixo, disparar e-mails e derrubar o site.

## Qual usar

| Quero… | Ferramenta | Por quê |
|---|---|---|
| procurar milhares de falhas conhecidas | Nuclei | cada teste é um arquivo que dá para ler |
| examinar o **meu** site inteiro, com relatório | OWASP ZAP | navega e analisa; tem modo que só observa |
| uma olhada no servidor e em arquivos esquecidos | Nikto | um comando, sem configurar |
| examinar um WordPress | WPScan | conhece plugins e temas |
| confirmar que um campo aceita script (XSS) | dalfox | testa num navegador simulado, não só no texto |
| confirmar que um campo chega ao banco (SQLi) | sqlmap | elimina o falso positivo sozinho |

**Severidade não é risco.** A ferramenta não sabe o que o site guarda. Um "medium" que entrega o código
fonte é urgente; um "high" num serviço que só você acessa pode esperar.

## O laboratório

Uma loja com cinco defeitos de propósito, e a versão corrigida no mesmo arquivo (`CERTO=1`):

```sh
mkdir -p ~/lab/loja && cd ~/lab/loja
cat > loja.py <<'FIM'
import html
import os
import sqlite3
from http.server import BaseHTTPRequestHandler, HTTPServer
from urllib.parse import parse_qs, urlparse

CERTO = bool(os.environ.get("CERTO"))
db = sqlite3.connect(":memory:")
db.execute("CREATE TABLE produto (id INTEGER, nome TEXT)")
db.executemany("INSERT INTO produto VALUES (?, ?)", [(1, "Caneca"), (2, "Camiseta")])


def produto(id):
    if CERTO:
        return db.execute("SELECT nome FROM produto WHERE id = ?", (id,)).fetchone()
    return db.execute("SELECT nome FROM produto WHERE id = " + id).fetchone()


class Loja(BaseHTTPRequestHandler):
    def do_GET(self):
        url = urlparse(self.path)
        q = {k: v[0] for k, v in parse_qs(url.query).items()}
        codigo, corpo = 200, ""
        if url.path == "/":
            corpo = '<a href="/produto?id=1">Caneca</a> <a href="/busca?q=caneca">Buscar</a>'
        elif url.path == "/produto":
            try:
                achado = produto(q.get("id", "0"))
            except sqlite3.Error:
                achado = None
            corpo = "Produto: " + achado[0] if achado else "Produto nao encontrado"
        elif url.path == "/busca":
            termo = q.get("q", "")
            corpo = "Voce buscou: " + (html.escape(termo) if CERTO else termo)
        elif url.path == "/.git/config" and not CERTO:
            corpo = "[core]\n\trepositoryformatversion = 0\n"
        else:
            codigo, corpo = 404, "nada aqui"
        self.send_response(codigo)
        self.send_header("Content-Type", "text/plain" if "git" in url.path else "text/html; charset=utf-8")
        self.send_header("Set-Cookie", "sessao=abc123" + ("; HttpOnly; SameSite=Lax" if CERTO else ""))
        if CERTO:
            self.send_header("Content-Security-Policy", "default-src 'self'; frame-ancestors 'none'")
            self.send_header("X-Content-Type-Options", "nosniff")
        self.end_headers()
        self.wfile.write(corpo.encode())


HTTPServer(("127.0.0.1", 8000), Loja).serve_forever()
FIM
python3 loja.py 2>acessos.log & LOJA=$!
```

Para limpar no fim: `kill $LOJA; cd; rm -r ~/lab/loja`.

## Nuclei

```sh
nuclei -update-templates                              # baixa os testes (só na primeira vez)
nuclei -u http://127.0.0.1:8000 -id git-config,http-missing-security-headers -ni -duc
nuclei -u http://127.0.0.1:8000 -tags exposure,misconfig -rl 20 -ni -duc -stats     # leva minutos
```

Cada linha traz `[teste] [protocolo] [severidade] endereço`. Aqui, um `git-config` *medium* e vários
`http-missing-security-headers` *info*. O `-ni` evita testes que usam um servidor de fora.

| Quero | Opção |
|---|---|
| só o que importa primeiro | `-s critical,high,medium` |
| escolher pela tecnologia do site | `-as` |
| um teste específico | `-id git-config` |
| ler o teste antes de rodar | `-id git-config -td` |
| ver quais testes rodariam, sem enviar nada | `-tl`, com os mesmos filtros |
| relatório | `-me pasta` (Markdown) ou `-se saida.sarif` |

Só o `exposure,misconfig` já são milhares de pedidos, e o `-rl 20` (vinte por segundo) é o que protege o
site: comece pequeno. **Cuidado ao ler:** muitos testes só olham a versão ou
uma palavra na página. Abra o endereço e confira antes de relatar.

## OWASP ZAP

| Modo | O que faz | Onde usar |
|---|---|---|
| **passivo** | navega e analisa as respostas; não ataca | no seu site, até em produção |
| **ativo** | manda ataques em cada campo | só em cópia de teste |

O modo passivo, num arquivo que dá para repetir e pôr no CI:

```sh
cat > plano.yaml <<'FIM'
env:
  contexts:
    - name: loja
      urls: ["http://127.0.0.1:8000"]
jobs:
  - type: spider
    parameters: { maxDuration: 1 }
  - type: passiveScan-wait
  - type: report
    parameters: { template: traditional-html, reportDir: ".", reportFile: passivo.html }
FIM
zaproxy -cmd -silent -autorun "$PWD/plano.yaml"
```

Abra o `passivo.html`. Cada alerta tem **risco** e **confiança**: comece por risco alto com confiança
alta. O `-silent` impede que ele procure atualizações.

Para o modo ativo, `zaproxy -cmd -quickurl http://127.0.0.1:8000 -quickout "$PWD/ativo.html"`. Na
interface gráfica, deixe em *Protected mode*: ele só ataca o que você pôs no escopo.

## Nikto

```sh
nikto -host http://127.0.0.1:8000 -Tuning 23b -ask no
```

O `-Tuning` escolhe os testes: `2` configuração padrão, `3` informação exposta, `b` programa usado. Sem
ele, roda tudo. O `-ask no` impede que ofereça enviar resultados ao projeto; `-Pause 1` espera um segundo
entre os testes; `-output nikto.html` grava. O Debian traz a versão 2.1.5, de 2012: `-nocheck`, dos
tutoriais novos, não existe nela, e o `-maxtime` dá erro.

**Cuidado ao ler:** é barulhento e gosta de "parece desatualizado". Ele compara com a última versão que
conhece, não com as correções da sua distribuição.

## WPScan

```sh
wpscan --url https://exemplo.com --detection-mode passive -e vp,vt     # troque pelo seu site
```

| Quero | Opção |
|---|---|
| plugins (`vp`) e temas (`vt`) com falha conhecida | `-e vp,vt` |
| cópias de configuração (`cb`) e do banco (`dbe`) esquecidas | `-e cb,dbe` |
| ir devagar | `--throttle 500` (milissegundos entre pedidos) |

Sem uma chave da API ele acha plugins, mas **não diz** quais têm falha: crie uma conta em
[wpscan.com](https://wpscan.com) e ponha a chave na variável `WPSCAN_API_TOKEN` (com `--api-token`, ela
fica no histórico do terminal). O modo passivo vê só o que a página mostra e pode
deixar passar plugins; o padrão (`mixed`) acha mais e envia mais pedidos.

## dalfox

XSS é quando o site devolve o que o visitante digitou como se fosse parte da página, e o navegador executa.

```sh
dalfox scan 'http://127.0.0.1:8000/busca?q=caneca' -p q --rate-limit 20 --skip-mining --waf-bypass off --limit 1
```

| Marca | Significa |
|---|---|
| `[V]` | confirmado: virou elemento da página |
| `[R]` | o texto voltou, mas pode não executar: confira à mão |
| `[A]` | suspeita no JavaScript da página |

O `--limit 1` para na primeira prova, que já basta para corrigir. O `--dry-run` só conta os pedidos que
faria. O comando acima é da versão 3. O painel instala a **2** (`dalfox version`), em que ele fica assim, e
a prova sai como `[POC][R]`:

```sh
dalfox url 'http://127.0.0.1:8000/busca?q=caneca' -p q -w 1 --delay 50 --skip-mining-all --skip-bav --skip-headless --limit-result 1
```

## sqlmap

Injeção de SQL é quando o que o visitante digita vira parte da consulta ao banco.

```sh
sqlmap -u 'http://127.0.0.1:8000/produto?id=1' -p id --batch --technique=B --flush-session
```

O fim traz `Parameter: id (GET)` e o tipo da falha. **Pare aqui.** Está provado, e o próximo passo é
corrigir. Copiar dados não prova mais nada e, num teste de verdade, vira vazamento, com a lei junto.

| Opção | Por quê |
|---|---|
| `-p id` | testa só esse campo |
| `--technique=B` | compara respostas "sim" e "não": o jeito mais leve |
| `--batch` | aceita as respostas padrão |
| `--delay 1` | um segundo entre os pedidos |
| `--level` e `--risk` | deixe no 1; `--risk 3` usa `OR`, que pode **alterar todas as linhas** de uma tabela |

## Receita: achar, corrigir e provar

**Situação:** a loja vai ao ar amanhã. O que precisa mudar hoje?

**Prepare:** o laboratório do começo da página, ligado.

**Rode** as três contra a versão com defeito e depois contra a corrigida (com o dalfox 2, troque a linha dele):

```sh
testar() {
  nuclei -u http://127.0.0.1:8000 -id git-config,http-missing-security-headers -rl 20 -ni -duc -silent
  dalfox scan 'http://127.0.0.1:8000/busca?q=caneca' -p q --rate-limit 20 --skip-mining --waf-bypass off --limit 1 -S
  sqlmap -u 'http://127.0.0.1:8000/produto?id=1' -p id --batch --technique=B --flush-session | grep -E 'appears|does not seem'
}
testar
kill $LOJA; sleep 1
CERTO=1 python3 loja.py 2>corrigido.log & LOJA=$!
sleep 1; testar
```

**Confira:** antes, o `git-config`, um `[V]` do dalfox (`[POC][R]` na versão 2) e o `id` *injectable*. Depois, os três somem; o
sqlmap diz `does not seem to be injectable`. Sobram só linhas *info* do Nuclei.

**Explique:** a mudança no código é pequena:

| Falha | Antes | Depois |
|---|---|---|
| SQLi | `"... WHERE id = " + id` | `"... WHERE id = ?", (id,)`: o valor nunca vira comando |
| XSS | `termo` direto na página | `html.escape(termo)`: o `<` vira texto |
| cookie de sessão | `sessao=abc123` | mais `HttpOnly` (o JavaScript não lê) e `SameSite=Lax` (e `Secure`, com HTTPS) |
| cabeçalhos | nenhum | `Content-Security-Policy` e `X-Content-Type-Options` |
| `.git` público | a pasta do projeto é a do site | publicar só a pasta de saída |

Repare no que **não** é falha: o Nuclei ainda reclama do `x-frame-options`, mas o `frame-ancestors` do
CSP faz o mesmo papel. Zerar a lista não é o objetivo; saber responder cada linha é.

**Limpe:** `kill $LOJA; cd; rm -r ~/lab/loja; sqlmap --purge` (o último apaga o histórico do sqlmap).

## Do lado da defesa

| Rastro | Como perceber | Como corrigir |
|---|---|---|
| `SELECT`, `AND 1=1`, `<svg`, `onload` no endereço | [lnav](../blue-team/04-logs-e-caca.md) no log de acesso | corrigir o código; o filtro na frente só ganha tempo |
| milhares de `404` de um endereço | o mesmo log | [Fail2ban](../blue-team/02-detectar-invasao.md) |
| consulta montada com `+` ou f-string | [Semgrep ou Bandit](../blue-team/07-codigo-e-dependencias.md) antes do commit | consulta com parâmetros |

O mais barato é achar no código: o Semgrep vê a linha errada em segundos, sem site no ar.

## Erros comuns

| Mensagem ou sintoma | Causa |
|---|---|
| ZAP: `Address already in use` | ele usa a porta 8080: `-port 8095`, ou desligue o que está nela |
| Nuclei termina sem nada | o endereço está errado, ou o filtro não escolheu teste nenhum: veja com `-tl` |
| sqlmap repete um resultado antigo | faltou o `--flush-session` |
| Nikto: `Unknown option: nocheck` | comando de tutorial novo na versão antiga do Debian: tire a opção |
| dalfox: `unrecognized subcommand` | versões 2 e 3 têm comandos diferentes: `dalfox --version` |
| tudo volta `403` | há um filtro na frente: peça a liberação do seu endereço |

## Pratique

- [ ] Rode o ZAP passivo nas duas versões e explique cada alerta que sobrou
- [ ] Conte no `acessos.log` os pedidos de cada ferramenta
- [ ] Corrija só o XSS no `loja.py` e prove com o dalfox
- [ ] Rode o Semgrep no `loja.py` e veja o que ele aponta sem o site ligado

---

[← Descobrir conteúdo](03-descobrir-conteudo.md) · [Manual](../00-indice.md) · [OSINT, segredos e nuvem →](05-osint-segredos-e-nuvem.md)
