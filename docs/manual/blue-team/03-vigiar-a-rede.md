# Vigiar a rede

[← Manual](../00-indice.md) · Guia: [Blue Team](../../guias/20-blue-team.md)

> [!NOTE]
> Três destas ferramentas respondem "quem está usando a rede **agora**?". A quarta, o Suricata,
> fica de guarda e avisa quando passa algo suspeito. Todas precisam de administrador, porque leem
> os pacotes da placa. Vigie só a sua rede: capturar a dos outros é crime.

## Qual usar

| Quero… | Ferramenta | Por quê |
|---|---|---|
| saber que **programa** gasta a banda | NetHogs | uma linha por programa |
| saber com que **endereço** cada programa fala | bandwhich | junta programa, conexão e destino |
| gráficos, países e aviso, em janela | Sniffnet | o mais fácil de ler; não mostra comandos |
| ser avisado de tráfego suspeito, ou investigar uma captura | Suricata | compara cada pacote com regras |

Para ver o **conteúdo** de um pacote, use o `tcpdump` ([Diagnóstico](../rede/01-diagnostico.md#capturar-tcpdump)).

## NetHogs

Mostra enviado e recebido por programa, em tempo real.

```sh
sudo nethogs                         # todas as placas, menos o loopback
```

| Tecla | Faz |
|---|---|
| `s` · `r` | ordena por enviado · recebido |
| `m` | troca entre velocidade e total acumulado |
| `l` | mostra a linha de comando inteira |
| `q` | sai |

| Quero | Opção |
|---|---|
| só uma placa | `sudo nethogs wlp2s0` (os nomes estão no `ip -br a`) |
| incluir o que fica dentro deste PC | `-a` |
| contar também UDP (vídeo, jogos, QUIC) | `-C` |
| guardar em arquivo | `sudo nethogs -t -c 60 > uso.txt` (60 leituras, em texto) |

**Cuidado ao ler:** `unknown TCP` junta conexões que ele não ligou a um programa, em geral porque
já tinham acabado. Não é sinal de invasão.

## bandwhich

Três quadros: por programa, por conexão e por endereço de destino. É a resposta para "este
programa está falando **com quem**?".

```sh
sudo bandwhich -n                    # -n mostra o IP em vez de procurar o nome
```

| Quero | Opção |
|---|---|
| só um dos quadros | `-p` programas · `-c` conexões · `-a` endereços |
| total desde que abriu | `-t` |
| só uma placa | `-i wlp2s0` |
| texto para um script | `--raw` |

Sem o `-n`, ele pergunta ao DNS o nome de cada IP: gera tráfego e revela o que você investiga.
Instalado pelo `cargo`, o `sudo` não o encontra: use `sudo $(command -v bandwhich) -n`.

| Destino estranho? | Faça |
|---|---|
| nome de CDN (Cloudflare, Akamai, AWS) | normal: quase todo site usa uma |
| IP sem nome | `whois <ip>` diz de quem é |
| programa que não devia usar a rede | veja o arquivo: `sudo ls -l /proc/<pid>/exe` |

## Sniffnet

Janela gráfica: escolha a placa, comece e veja gráficos, países, serviços e as conexões.

```sh
sniffnet
```

| Quero | Onde |
|---|---|
| ver só um tipo de tráfego | filtros, na tela inicial, antes de começar |
| guardar para analisar depois | exportar como PCAP: abre no Wireshark e no Suricata |
| ser avisado | notificações, nas configurações |

O país é o do **servidor** mais próximo, não o da empresa: um site brasileiro pode aparecer nos
Estados Unidos. Se a lista de placas vier vazia ou der erro de permissão, faltam os direitos de
captura: veja as [dependências](https://sniffnet.app/wiki/required-dependencies/).

## Suricata

Um IDS (sistema de detecção de intrusão): compara o tráfego com regras e escreve um alerta quando
uma casa. Lê a placa ao vivo ou um arquivo **pcap** (pacotes gravados). É o que pega o *beacon* de um
canal de controle (veja [Exploração](../red-team/10-exploracao.md#sliver)).

```sh
sudo suricata-update                          # baixa as regras gratuitas
sudo suricata -T -c /etc/suricata/suricata.yaml   # confere a configuração, sem ligar
```

> [!WARNING]
> No Debian, o serviço procura a placa `eth0`, que provavelmente não é a sua. No bloco
> `af-packet:` do `/etc/suricata/suricata.yaml`, troque o `interface:` pelo nome que o `ip -br a`
> mostra e rode `sudo systemctl restart suricata`. Para desligar o serviço,
> `sudo systemctl disable --now suricata`.

| Arquivo em `/var/log/suricata/` | Para |
|---|---|
| `fast.log` | bater o olho: um alerta por linha |
| `eve.json` | investigar: alertas, DNS, HTTP, TLS e conexões, um JSON por linha |
| `suricata.log` | saber por que ele não subiu |

| Quero do `eve.json` | Comando |
|---|---|
| os alertas mais repetidos | `jq -r 'select(.event_type=="alert") \| .alert.signature' eve.json \| sort \| uniq -c \| sort -rn` |
| de onde vieram | troque `.alert.signature` por `.src_ip` |
| os nomes consultados no DNS | `jq -r 'select(.event_type=="dns") \| .dns.rrname' eve.json` |

O `jq` lê JSON no terminal (`sudo apt install jq`).

| Alerta | Faça |
|---|---|
| `Priority: 1` | olhe agora |
| o mesmo, centenas de vezes | descubra uma vez o que é; se for normal, desligue a regra |
| `ET INFO`, `ET SCAN` | na internet, varredura é rotina: importa se veio resposta |

Para desligar uma regra, ponha o número dela (o do meio em `[1:2010935:3]`) numa linha do
`/etc/suricata/disable.conf` e rode `sudo suricata-update` de novo.

### As partes de uma regra

```text
alert http any any -> any any (msg:"LAB cabecalho de teste"; flow:established,to_server; http.header; content:"X-Teste-Lab"; nocase; sid:1000001; rev:1;)
```

| Parte | É |
|---|---|
| `alert http` | a ação e o protocolo |
| `any any -> any any` | IP e porta de origem → de destino |
| `flow:established,to_server` | só pedidos, em conexão completa: evita alerta à toa |
| `http.header; content:"…"` | **onde** procurar e o quê |
| `sid` | o número da regra; os seus começam em `1000000` |

Outra, que avisa quando um mesmo IP tenta abrir 50 conexões em 10 segundos, sinal de varredura de portas:

```text
alert tcp any any -> $HOME_NET any (msg:"LAB varredura de portas"; flags:S,12; flow:stateless; threshold:type both, track by_src, count 50, seconds 10; sid:1000002; rev:1;)
```

O `threshold` faz sair um alerta só, e não um por porta. **Falso positivo:** um navegador com muitas abas ou
o seu próprio monitoramento; aumente o `count`.

## Receita: pegar um pedido específico

**Situação:** você quer ser avisado quando chegar um pedido com um cabeçalho que só um programa
seu usa. A regra funciona, e fica quieta no resto?

**Prepare** a regra da seção anterior e uma captura com dois pedidos, só um com o cabeçalho:

```sh
mkdir -p ~/lab/suricata/site && cd ~/lab/suricata && echo ola > site/index.html
cat > lab.rules <<'FIM'
alert http any any -> any any (msg:"LAB cabecalho de teste"; flow:established,to_server; http.header; content:"X-Teste-Lab"; nocase; sid:1000001; rev:1;)
FIM
python3 -m http.server 8000 --bind 127.0.0.1 --directory site & servidor=$!
sudo timeout 6 tcpdump -i lo -w - port 8000 > lab.pcap &
sleep 3
curl -s -H 'X-Teste-Lab: sim' http://127.0.0.1:8000/
curl -s http://127.0.0.1:8000/
sleep 4; kill $servidor
```

Se o `sudo` pedir a senha no meio, rode `sudo true` antes e repita.

**Rode** contra o arquivo, com `-S` para usar **só** a sua regra:

```sh
suricata -r lab.pcap -S lab.rules -k none -l .
cat fast.log
```

**Confira:** um alerta, não dois. No `eve.json` há dois eventos `http`, porque ele viu os dois
pedidos e só um casou.

**Explique:** o `-k none` é necessário aqui. No loopback, o Linux não calcula a soma de verificação
do pacote; sem a opção, o Suricata os considera corrompidos e não alerta. Repare também que o site
é HTTP: em HTTPS o cabeçalho viaja cifrado e a regra não veria nada. Por isso as regras para HTTPS
olham o que fica visível, como o nome do site no início da conexão (`tls.sni`).

**Limpe:** `rm -r ~/lab/suricata`.

## Receita: quem está usando a minha banda?

**Situação:** a internet ficou lenta e você quer o culpado.

**Prepare** um envio de 200 MB a 5 MB/s, tudo dentro deste PC:

```sh
mkdir -p ~/lab/rede && cd ~/lab/rede && head -c 200M /dev/zero > grande.bin
python3 -m http.server 8010 --bind 127.0.0.1 & servidor=$!
curl -s --limit-rate 5M -o /dev/null http://127.0.0.1:8010/grande.bin &
```

**Rode** `sudo nethogs -a` (o `-a` inclui o loopback) e depois `sudo bandwhich -n -i lo`.

**Confira:** no NetHogs, o `python3` no topo, com milhares de KB/s. O `curl` aparece com quase
nada enviado. No bandwhich, a conexão com a porta 8010.

**Explique:** quem gasta é quem **envia** o arquivo, e o NetHogs diz isso de cara. O bandwhich
completa com o outro lado da conversa. Num caso real, os suspeitos comuns são cópia de segurança na
nuvem, atualização do sistema e torrent.

**Limpe:** `kill $servidor` e `rm -r ~/lab/rede`.

## Erros comuns

| Mensagem ou sintoma | Causa |
|---|---|
| Suricata não sobe e o log cita `eth0` | a placa do `af-packet` não é a sua |
| Suricata: nenhum alerta num pcap local | faltou o `-k none` |
| `suricata-update` baixou e nada mudou | falta reiniciar o serviço |
| `sudo: bandwhich: command not found` | está no `~/.cargo/bin`: use o caminho inteiro |
| NetHogs vazio com tráfego passando | placa errada, ou o tráfego é UDP: use `-C` |

## Pratique

- [ ] Faça a primeira receita sem o `-k none` e veja a diferença
- [ ] Mude a regra para `X-Outro-Lab` e confirme que o alerta some
- [ ] Ache com o bandwhich três endereços com que o seu navegador fala e descubra de quem são
- [ ] Deixe o NetHogs aberto por cinco minutos sem usar o PC: o que continua enviando?

---

[← Detectar invasão](02-detectar-invasao.md) · [Manual](../00-indice.md) · [Logs e caça a ameaças →](04-logs-e-caca.md)
