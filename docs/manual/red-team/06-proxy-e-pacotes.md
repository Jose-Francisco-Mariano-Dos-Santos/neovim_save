# Proxy e pacotes: ver o que passa

[← Manual](../00-indice.md) · Guia: [Red Team](../../guias/19-red-team.md)

> [!NOTE]
> Há dois jeitos de ver uma conversa: ficar **no meio** dela (proxy), e aí você lê e muda tudo, ou só
> **escutar** a placa de rede, e aí o que está cifrado continua fechado.

> [!WARNING]
> **Só o tráfego dos seus aparelhos, ou com autorização por escrito.** Interceptar a comunicação dos
> outros é crime, também na rede da sua casa.

## Qual usar

| Quero… | Ferramenta | Por quê |
|---|---|---|
| ver e alterar o que um programa meu manda por HTTPS | mitmproxy | abre a conversa, com um certificado seu |
| montar um pedido à mão e repetir | wuzz | tela única, sem sair do terminal |
| capturar num servidor, sem instalar quase nada | tcpdump | está em todo lugar; grava em arquivo |
| analisar a captura e tirar campos | tshark (Wireshark) | entende milhares de protocolos |
| o mesmo, navegando com o teclado | termshark | a tela do Wireshark no terminal |
| fazer um programa usar um proxy que ele não conhece | proxychains-ng | não precisa de opção no programa |

**bettercap** e **Responder** aparecem só como conceito: o que demonstram e como se defender.

## mitmproxy

```sh
mitmproxy -p 8888 --listen-host 127.0.0.1                      # tela; ? mostra as teclas, q sai
curl -x http://127.0.0.1:8888 http://127.0.0.1:8001/           # em outro terminal
```

O mesmo programa tem três caras: `mitmproxy` (tela), `mitmweb` (navegador) e `mitmdump` (sem tela, para
scripts). Sem o `--listen-host`, ele aceita ligações da rede inteira.

| Quero | Como |
|---|---|
| guardar e reler | `mitmdump -w fluxo.mitm` e `mitmdump -nr fluxo.mitm` |
| só alguns pedidos | um filtro no fim: `'~m POST'`, `'~d lab.local'`, `'~u /api'` |
| ver cabeçalhos e corpo no `mitmdump` | `--flow-detail 3` |
| não abrir um site (banco, por exemplo) | `--ignore-hosts 'banco\.exemplo\.com'` |

**HTTPS:** o programa só aceita se confiar no certificado que o mitmproxy cria em `~/.mitmproxy/`. Dê o
certificado a **um** programa, em vez do sistema todo:

```sh
curl -x http://127.0.0.1:8888 --cacert ~/.mitmproxy/mitmproxy-ca-cert.pem https://exemplo.com/
```

> [!WARNING]
> Se instalar esse certificado no celular ou no sistema, **remova ao terminar**. Quem tiver o arquivo
> `mitmproxy-ca.pem` consegue se passar por qualquer site para aquele aparelho.

## wuzz

```sh
wuzz -X POST -d 'usuario=ana' http://127.0.0.1:8001/
```

<kbd>Ctrl-r</kbd> envia, <kbd>Tab</kbd> troca de campo, <kbd>Ctrl-s</kbd> grava a resposta,
<kbd>Alt-h</kbd> mostra os anteriores e <kbd>Ctrl-c</kbd> sai. As opções imitam as do curl: dá para trocar
`curl` por `wuzz` num comando copiado do navegador. Ele vai só até o TLS 1.2; se o site exige o 1.3, use o
curl.

## tcpdump

```sh
sudo tcpdump -i lo -n 'tcp port 8001'                          # ver na hora
sudo tcpdump -i lo -U -w captura.pcap 'tcp port 8001'          # gravar; Ctrl-C termina
tcpdump -nr captura.pcap -A | less                             # ler, sem sudo
```

O `lo` é a rede interna do PC (no macOS, `lo0`); `tcpdump -D` lista as outras. O `-n` não traduz números
em nomes, o que evita consultas de DNS no meio da captura.

| Quero capturar | Filtro |
|---|---|
| uma máquina | `host 192.0.2.10` |
| tudo menos a minha sessão SSH | `not port 22` |
| só DNS | `port 53` |
| duas condições | `host 192.0.2.10 and tcp port 443` |

Em servidor movimentado, limite o tamanho: `-Z root -C 100 -W 5` faz um rodízio de cinco arquivos de 100 MB.
Sem o `-Z root`, o tcpdump do Debian larga o poder de administrador e dá `Permission denied`.

> [!WARNING]
> Uma captura contém senhas, cookies e conversas. Apague quando terminar, e não a envie sem filtrar.

## tshark (Wireshark)

São **dois** filtros, com linguagens diferentes, e misturar é o erro mais comum:

| | Captura (`-f`) | Exibição (`-Y`) |
|---|---|---|
| Quando | antes de gravar: o resto se perde | depois: nada se perde |
| Linguagem | a do tcpdump: `tcp port 443` | a do Wireshark: `tcp.port == 443` |
| Sabe o que é HTTP? | não, só portas e endereços | sim: `http.request.method == "POST"` |

Na dúvida, capture largo e filtre na leitura.

```sh
tshark -r captura.pcap -Y 'http.request'                       # só os pedidos
tshark -r captura.pcap -q -z io,phs                            # que protocolos há
tshark -r captura.pcap -q -z conv,tcp                          # quem falou com quem, e quanto
tshark -r captura.pcap -Y 'tls.handshake.type == 1' -T fields -e ip.dst -e tls.handshake.extensions_server_name
```

O último lista os sites visitados por HTTPS. O `-T fields -e` escolhe colunas, boas para o `sort | uniq -c`.
Para HTTP em porta incomum, diga: `-d tcp.port==8001,http`.

## termshark

```sh
termshark -r captura.pcap -Y 'http'
```

Mesmos filtros do tshark, que ele usa por baixo. <kbd>/</kbd> vai para o filtro, <kbd>Tab</kbd> troca de
painel, <kbd>?</kbd> ajuda e <kbd>q</kbd> sai.

## proxychains-ng

Faz as ligações de um programa saírem por um proxy, por exemplo o túnel que o `ssh -D 1080 servidor` abre
para chegar a uma rede interna sua.

```sh
cat > proxy.conf <<'FIM'
strict_chain
proxy_dns
[ProxyList]
socks5 127.0.0.1 1080
FIM
proxychains4 -f proxy.conf curl http://192.0.2.10/
```

A linha `Strict chain ... OK` confirma o caminho; `-q` a esconde. O `proxy_dns` manda também os **nomes**
pelo proxy: sem ele, a sua rede vê quais nomes você procura e os internos não são achados.

**O que não passa por ele:** programas em Go (compilados sem a biblioteca do sistema), `ping` e UDP. Esses
saem **direto**, sem aviso. Com o Nmap, só funciona `-sT -Pn`. Não conte com ele para anonimato.

## bettercap

**O que demonstra:** numa rede local, os aparelhos acreditam em quem diz "eu sou o roteador" (ARP não
confere nada). Quem está na mesma rede pode se pôr no meio. No relatório, prova que "está na rede interna"
não é motivo para usar HTTP.

**Depende de:** estar na mesma rede e de ela não ter as proteções abaixo.

| Como perceber | Como corrigir |
|---|---|
| dois endereços IP com o mesmo endereço físico em `ip neigh`, um deles o do roteador | *Dynamic ARP Inspection* e *DHCP snooping* no switch |
| avisos de certificado que surgem só naquela rede | HTTPS com HSTS em tudo; nunca aceitar o aviso |
| um aparelho comum repassando o tráfego dos outros | isolamento de clientes no Wi-Fi; VPN em rede alheia |

Documentação: [bettercap.org](https://www.bettercap.org/).

## Responder

**O que demonstra:** quando o DNS não acha um nome, o Windows pergunta à rede inteira (LLMNR, NBT-NS).
Qualquer máquina pode responder "sou eu" e receber a tentativa de autenticação. No relatório, prova que um
único aparelho na rede local basta.

**Depende de:** estar na mesma rede local e os protocolos estarem ligados.

| Como perceber | Como corrigir |
|---|---|
| respostas LLMNR (UDP 5355) ou NBT-NS (UDP 137) vindas de uma máquina comum | desligar o LLMNR por política de grupo e o NBT-NS nas placas |
| um nome inventado, que não existe, recebe resposta | exigir assinatura SMB, para a autenticação não ser reaproveitada |

No Linux, veja se o seu PC participa (5355 é LLMNR; 5353 é mDNS, o dos nomes `.local`):

```sh
ss -uln | grep -E ':(5353|5355)\b'      # nada na tela: os dois estão desligados
```

| Desligar | O que deixa de funcionar |
|---|---|
| LLMNR | achar pelo nome um PC que não está no DNS; com DNS na rede, em geral nada |
| mDNS | nomes `.local`, e achar sozinho impressora, TV e caixa de som |

Documentação: [repositório oficial](https://github.com/lgandx/Responder).

## Receita: a mesma senha, com e sem HTTPS

**Situação:** "é só um formulário interno, não precisa de HTTPS". O que alguém na rede veria?

**Prepare** o mesmo formulário nas duas formas:

```sh
mkdir -p ~/lab/pacotes && cd ~/lab/pacotes
cat > formulario.py <<'FIM'
import ssl
import sys
from http.server import BaseHTTPRequestHandler, HTTPServer


class Formulario(BaseHTTPRequestHandler):
    def do_POST(self):
        self.rfile.read(int(self.headers["Content-Length"]))
        self.send_response(200)
        self.send_header("Content-Length", "9")
        self.end_headers()
        self.wfile.write(b"recebido\n")


servidor = HTTPServer(("127.0.0.1", int(sys.argv[1])), Formulario)
if len(sys.argv) > 2:
    tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    tls.load_cert_chain("cert.pem", "chave.pem")
    servidor.socket = tls.wrap_socket(servidor.socket, server_side=True)
servidor.serve_forever()
FIM
openssl req -x509 -newkey rsa:2048 -nodes -days 7 -subj /CN=lab.local \
  -addext subjectAltName=DNS:lab.local -keyout chave.pem -out cert.pem 2>/dev/null
python3 formulario.py 8001 2>/dev/null & HTTP=$!
python3 formulario.py 8443 tls 2>/dev/null & HTTPS=$!
```

**Rode** a captura em outro terminal, na mesma pasta (`cd ~/lab/pacotes`):

```sh
sudo tcpdump -i lo -U -w captura.pcap 'tcp port 8001 or tcp port 8443'
```

Volte ao primeiro, mande a mesma senha inventada pelos dois. Espere uns três segundos, para tudo ser
gravado, e termine a captura com <kbd>Ctrl-c</kbd>:

```sh
curl -d 'senha=inventada123' http://127.0.0.1:8001/
curl -d 'senha=inventada123' --cacert cert.pem --resolve lab.local:8443:127.0.0.1 https://lab.local:8443/
```

**Confira:**

```sh
tcpdump -nr captura.pcap -A 'tcp port 8001' | grep -a senha
tcpdump -nr captura.pcap -A 'tcp port 8443' | grep -ac senha
tshark -r captura.pcap -Y 'tls.handshake.type == 1' -T fields -e tls.handshake.extensions_server_name
```

O primeiro mostra `senha=inventada123`. O segundo conta `0`. O terceiro mostra `lab.local`.

**Explique:** o HTTPS esconde o conteúdo e o endereço da página, mas ainda se vê o **nome do site**, a
hora e o volume. É o bastante para saber *onde* você entrou, não *o que* fez.

**Limpe:** `kill $HTTP $HTTPS; cd; rm -rf ~/lab/pacotes`.

## Do lado da defesa

| Rastro | Como perceber | Como corrigir |
|---|---|---|
| senha em texto na rede | [Suricata](../blue-team/03-vigiar-a-rede.md), ou o `tshark` acima | HTTPS em tudo, também no interno |
| HTTPS mal configurado | [testssl.sh](../blue-team/01-auditar-e-endurecer.md) | TLS 1.2 ou mais novo; HSTS, para o navegador nunca usar HTTP |
| certificado estranho instalado num aparelho | a lista de autoridades do sistema | remover; em empresa, controlar quem instala |

## Erros comuns

| Mensagem ou sintoma | Causa |
|---|---|
| mitmproxy: `The client does not trust the proxy's certificate` | falta o certificado, ou o aplicativo só aceita o dele (*pinning*) |
| tcpdump: `You don't have permission` | falta o `sudo` para capturar; para ler, não precisa |
| tcpdump não mostra nada | placa errada: tráfego para `127.0.0.1` passa em `lo`, não na placa de rede |
| tshark: `looks like a valid capture filter` | você usou a linguagem de captura no `-Y` |
| proxychains: `timeout` ou `denied` | não há proxy nessa porta, ou ele não alcança o destino |

## Pratique

- [ ] Faça a receita e descubra no `conv,tcp` quantos bytes a mais o HTTPS usou
- [ ] Abra a mesma captura no termshark e siga o pedido HTTP
- [ ] Ponha o mitmproxy no meio do `curl` para a 8001 e releia o fluxo gravado
- [ ] Veja se LLMNR e mDNS estão ligados no seu PC e escreva se precisa de cada um, e por quê

---

[← OSINT, segredos e nuvem](05-osint-segredos-e-nuvem.md) · [Manual](../00-indice.md) · [Wi-Fi →](07-wifi.md)
