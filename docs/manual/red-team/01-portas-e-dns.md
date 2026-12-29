# Portas e DNS: o que está à vista

[← Manual](../00-indice.md) · Guia: [Red Team](../../guias/19-red-team.md)

> [!NOTE]
> Reconhecer é fazer a lista do que existe: que nomes, que máquinas, que portas. Serve para o teste de
> intrusão e, antes disso, para você descobrir o que esqueceu ligado na própria rede.

> [!WARNING]
> **Só contra o que é seu ou com autorização por escrito.** Varrer porta de terceiros pode ser crime e
> dispara alarme. Nesta página, o laboratório inteiro fica dentro do seu PC.

## Qual usar

| Quero… | Ferramenta | Por quê |
|---|---|---|
| saber o que há numa máquina, com versão | Nmap | o mais completo; comece e termine por ele |
| achar rápido as portas abertas em várias máquinas | Naabu | só acha; o Nmap detalha depois |
| o mesmo, já chamando o Nmap sozinho | RustScan | um comando faz as duas partes |
| varrer uma faixa grande da **própria** rede | masscan | o mais rápido, e o mais fácil de abusar sem querer |
| listar subdomínios sem tocar no alvo | Subfinder | pergunta a bancos públicos |
| o mesmo, guardando o histórico | Amass | mostra o que surgiu desde a última vez |
| conferir quais nomes de uma lista existem | dnsx | resolve milhares por minuto |
| ver os registros de um domínio e testar a zona | dnsrecon | acha servidor de DNS que entrega tudo |

**Passivo** é perguntar a terceiros sobre o alvo: ele não percebe. **Ativo** é falar com o alvo: fica
no log dele e precisa de autorização.

## Nmap

```sh
nmap 127.0.0.1                       # as 1000 portas mais comuns
nmap -p- -sV -oA antes 127.0.0.1     # todas, com versões, gravando em arquivo
```

| Estado | Significa | Faça |
|---|---|---|
| `open` | um programa respondeu | confira se devia estar aberto |
| `closed` | a máquina responde, mas nada escuta ali | nada |
| `filtered` | sem resposta: algo descarta no caminho | veja o firewall |

| Quero | Opção |
|---|---|
| só saber quem está ligado na minha rede | `nmap -sn 192.0.2.0/24`, com a sua faixa |
| ir devagar, para não pesar | `-T2 --max-rate 50` |
| deixar uma máquina de fora | `--exclude 192.0.2.1` |
| ver o que mudou desde a última vez | `ndiff antes.xml depois.xml` |
| portas UDP | `sudo nmap -sU --top-ports 20`: é lento, porque o silêncio não diz nada |

O `-oA antes` grava três arquivos: `.nmap` para ler, `.gnmap` para o `grep` e `.xml` para o `ndiff`.

**Cuidado ao ler:** sem o `-sV`, a coluna *SERVICE* é só um palpite pelo número. A versão, por sua vez,
vem do que o serviço *diz*. O Debian corrige falhas sem mudar o número, então "versão antiga" não prova
que existe falha.

## Naabu

```sh
naabu -host 127.0.0.1 -p - -rate 500 -silent -duc     # -p - são todas as portas
```

A saída é uma `máquina:porta` por linha; aqui, em uns dois minutos. O `-duc` evita a busca por atualização a cada uso. Depois,
detalhe só o que apareceu: `nmap -sV -p 8080,9000 127.0.0.1`.

| Quero | Opção |
|---|---|
| uma lista de máquinas | `-list maquinas.txt` |
| deixar algumas de fora | `-exclude-hosts 192.0.2.1` |
| ir mais devagar | `-rate 50 -c 5` (o padrão é 1000 pacotes por segundo) |

## RustScan

```sh
rustscan -a 127.0.0.1 -b 500 -- -sV     # o que vem depois do -- vai para o Nmap
rustscan -a 127.0.0.1 -b 500 -g         # só as portas, sem o Nmap
```

O `-b` é quantas portas ele tenta ao mesmo tempo. O padrão, 4500, derruba roteador doméstico e
aparelho simples: baixe antes de usar fora do seu PC. Ele também perde portas quando exagera; se o
resultado mudar de uma vez para outra, diminua o `-b`.

## masscan

```sh
masscan 192.0.2.0/24 -p80,443 --rate 100 --echo          # mostra o que faria, sem enviar nada
sudo masscan 192.0.2.0/24 -p80,443 --rate 100 -oL achados.txt
```

> [!WARNING]
> Ele só freia no `--rate`. Um número alto satura a sua internet e a dos outros, e um erro de digitação
> na faixa acerta desconhecidos. Use **só na rede que você administra**, com `--rate` baixo, e leia o
> `--echo` antes.

Para uma casa ou um laboratório, o Nmap basta. O masscan monta os pacotes por conta própria e **não
funciona em `127.0.0.1`**. Confirme com o Nmap o que ele achar: ele prefere velocidade a certeza.

## Subfinder

```sh
subfinder -d exemplo.com -silent -o nomes.txt            # troque pelo seu domínio
```

Ele consulta registros públicos, principalmente os de certificados: todo HTTPS emitido vira público, com
o nome. Por isso o `teste-antigo.exemplo.com` que você nunca divulgou aparece aqui.

| Quero | Opção |
|---|---|
| ver de onde veio cada nome | `-oJ -cs` |
| usar todas as fontes, mais lento | `-all` |
| só os que ainda respondem | `-active` (**deixa de ser passivo**: consulta o DNS) |

Várias fontes pedem chave, gratuita: ponha no `~/.config/subfinder/provider-config.yaml`. Sem elas a
lista sai menor, não errada.

## Amass

```sh
amass enum -d exemplo.com                                # coleta
amass subs -d exemplo.com -names                         # mostra o que foi coletado
```

A versão 5 guarda tudo num banco: colete todo mês e o `amass track -d exemplo.com` mostra o que é novo.
O padrão é passivo; `-active` e `-brute` falam com o alvo. Tutoriais com `amass intel` ou `amass db` são
de versões antigas.

> [!WARNING]
> A versão 5 liga um motor em segundo plano, que fica na **porta 4000 em todos os endereços** do PC, e
> continua depois do comando. Ao terminar: `pkill amass`. Confira com `ss -ltnp`.

## dnsx

```sh
dnsx -l nomes.txt -a -re -silent -duc                    # quais existem, e para onde apontam
dnsx -d lab.local -w palavras.txt -r 127.0.0.10 -silent -duc    # testa palavra por palavra
```

| Quero | Opção |
|---|---|
| ir devagar | `-rl 20` (consultas por segundo) |
| ver apelidos (`CNAME`) | `-cname -re` |
| ignorar domínio que responde a qualquer nome | `-auto-wildcard` |

**Cuidado ao ler:** se até `naoexiste123` resolve, o domínio tem um *curinga* (`*`), e a lista toda
parece existir. E um `CNAME` que aponta para um serviço que você já cancelou é um problema seu: outra
pessoa pode criar aquele nome lá. Apague o registro.

## dnsrecon

```sh
dnsrecon -d lab.local -n 127.0.0.10 -t std               # registros principais
dnsrecon -d lab.local -n 127.0.0.10 -t axfr              # a zona inteira está aberta?
```

*Transferência de zona* (AXFR) é a cópia completa dos nomes, feita para o servidor reserva. Aberta a
todos, entrega a lista sem ninguém precisar adivinhar. O resultado certo é `Zone Transfer Failed`.

## Receita: o servidor que ninguém lembrava

**Situação:** a rede devia ter só o site. O que mais está ligado?

**Prepare** três "máquinas" no seu PC. No Linux, todo `127.x.x.x` é ele mesmo; no macOS, crie antes
cada endereço com `sudo ifconfig lo0 alias 127.0.0.11`.

```sh
mkdir -p ~/lab/portas/vazia && cd ~/lab/portas
python3 -m http.server 8080 --bind 127.0.0.11 -d vazia >/dev/null 2>&1 & SITE=$!
python3 -m http.server 9000 --bind 127.0.0.12 -d vazia >/dev/null 2>&1 & ESQUECIDO=$!
```

**Rode**, desligue o esquecido, rode de novo e compare:

```sh
naabu -host 127.0.0.11,127.0.0.12,127.0.0.13 -p 8000-9000 -rate 500 -silent -duc
nmap -p 8000-9000 -sV -oA antes 127.0.0.11-13
kill $ESQUECIDO; sleep 1
nmap -p 8000-9000 -sV -oA depois 127.0.0.11-13 >/dev/null
ndiff antes.xml depois.xml
```

**Confira:** o `.11` tem a 8080, o `.12` tem a 9000 e o `.13` não tem nada. Pode aparecer mais coisa:
é o que o seu PC já deixa aberto em todos os endereços, e vale investigar. No `ndiff`, a linha com `-`
é a 9000, que sumiu.

**Explique:** as outras portas dão `closed`, porque a máquina respondeu "não há nada aqui". Se um
firewall descartasse os pacotes, dariam `filtered`. O `-sV` revela que a 9000 é um servidor web em
Python, embora o número sugira outra coisa.

**Limpe:** `kill $SITE; cd; rm -r ~/lab/portas`.

## Receita: a zona que conta tudo

**Situação:** o servidor de DNS devia responder uma pergunta por vez. Ele entrega a lista?

**Prepare** um servidor só seu, em container:

```sh
mkdir -p ~/lab/dns && cd ~/lab/dns
cat > lab.zone <<'FIM'
$ORIGIN lab.local.
@        3600 IN SOA ns1 admin 1 7200 3600 1209600 3600
@        3600 IN NS  ns1
ns1      3600 IN A   127.0.0.10
www      3600 IN A   192.0.2.10
loja     3600 IN A   192.0.2.11
intranet 3600 IN A   192.0.2.12
FIM
cat > Corefile <<'FIM'
lab.local {
    file /z/lab.zone
    transfer {
        to *
    }
}
FIM
printf 'www\nloja\nadmin\nvpn\n' > palavras.txt
docker run -d --name dns-lab -v "$PWD":/z:ro \
  -p 127.0.0.10:53:53/udp -p 127.0.0.10:53:53/tcp coredns/coredns -conf /z/Corefile
```

**Rode:** `dnsx -d lab.local -w palavras.txt -a -re -r 127.0.0.10 -silent -duc` e
`dnsrecon -d lab.local -n 127.0.0.10 -t axfr`

**Confira:** o dnsx acha `www` e `loja`, e não `admin` nem `vpn`, que não existem. O dnsrecon traz os
quatro nomes, inclusive `intranet`, que não estava na lista de palavras.

**Explique:** adivinhar só encontra o que está na lista; a transferência entrega tudo. Corrija: apague o
bloco `transfer { … }` do `Corefile`, rode `docker restart dns-lab` e repita. Agora dá `REFUSED`, e o
`www` continua resolvendo.

**Limpe:** `docker rm -f dns-lab; cd; rm -r ~/lab/dns`.

## Do lado da defesa

| Rastro | Como perceber | Como corrigir |
|---|---|---|
| muitas portas tentadas em segundos | regra do [Suricata](../blue-team/03-vigiar-a-rede.md) | firewall que nega por padrão; abra só o necessário |
| pedido de AXFR no log do DNS | qualquer um que não venha do servidor reserva | liberar só para o endereço dele |
| nome interno em lista pública | rode o Subfinder no seu domínio todo mês | certificado curinga para nomes internos; apagar o que não usa |

O mais eficaz é fazer antes o que o outro lado faria: guarde um `antes.xml` da sua rede e compare.

## Erros comuns

| Mensagem ou sintoma | Causa |
|---|---|
| Nmap: `Host seems down` | a máquina não responde ao teste inicial: use `-Pn` |
| masscan: `could not determine default interface` | não há rede, ou é preciso dizer qual: `--interface eth0` |
| o Naabu acha menos que o Nmap | sem `-p -`, ele testa só 100 portas |
| dnsx: a lista inteira existe | domínio com curinga: `-auto-wildcard` |

## Pratique

- [ ] Rode o Nmap em `127.0.0.1` e explique cada porta aberta
- [ ] Faça a primeira receita e ache a 9000 também com o RustScan
- [ ] Feche a transferência de zona e confirme com o dnsrecon
- [ ] Rode o Subfinder num domínio **seu** e procure um nome esquecido

---

[← Proteger segredos](../blue-team/08-proteger-segredos.md) · [Manual](../00-indice.md) · [Mapear um site →](02-mapear-web.md)
