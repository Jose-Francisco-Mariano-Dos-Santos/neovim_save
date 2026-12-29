# Laboratório: casos completos

[← Manual](../00-indice.md) · Guia: [Blue Team](../../guias/20-blue-team.md)

> [!NOTE]
> As outras páginas ensinam uma ferramenta por vez. Aqui, cada caso começa num problema e termina
> numa decisão, usando o que for preciso. Tudo acontece neste PC, dentro de `~/lab`, com arquivos
> inofensivos que você cria e depois apaga.

## Qual fazer

| Caso | Treina | Precisa de |
|---|---|---|
| [O site amanheceu diferente](#caso-1-o-site-amanheceu-diferente) | juntar log, arquivos e horário numa história | hashdeep, lnav |
| [O CrowdSec teria visto?](#caso-2-o-crowdsec-teria-visto) | repassar um log antigo e escrever um cenário | CrowdSec e o log do caso 1 |
| [Corrigir uma regra e provar](#caso-3-corrigir-uma-regra-e-provar) | o ciclo de auditoria com uma norma | OpenSCAP |
| [A partição que sumiu](#caso-4-a-partição-que-sumiu) | recuperar um disco que aparece vazio | TestDisk, Sleuth Kit, `mtools` |
| [A planilha com macro](#caso-5-a-planilha-com-macro) | ler uma macro de verdade sem abrir o arquivo | oletools |
| [Um CI com tudo](#caso-6-um-ci-com-tudo) | escolher o que roda sozinho em cada mudança | um repositório no GitHub |

Comece pelo primeiro: é o que mais se parece com o trabalho real.

## Caso 1: o site amanheceu diferente

**Situação:** a página inicial da loja mudou de madrugada e ninguém do time publicou nada. O que
mudou, como entraram e o que fazer agora?

**Prepare** o site, a lista de hashes do dia da publicação e uma madrugada de log:

```sh
mkdir -p ~/lab/caso/site/envios && cd ~/lab/caso
echo '<h1>Loja</h1>' > site/index.html; echo 'tema=claro' > site/config.ini
hashdeep -c sha256 -r -l site > publicado.txt
{
  for i in $(seq 200); do
    printf '198.51.100.%d - - [10/Mar/2026:02:%02d:%02d +0000] "GET /produto/%d HTTP/1.1" 200 1500 "-" "Mozilla/5.0"\n' \
      $((i % 40 + 1)) $((i / 60)) $((i % 60)) "$i"
  done
  linha() { printf '203.0.113.50 - - [10/Mar/2026:02:%s +0000] "%s HTTP/1.1" %s 90 "-" "python-requests/2.32"\n' "$@"; }
  for i in $(seq 10 59); do linha "10:$i" 'POST /login' 401; done
  linha 11:02 'POST /login' 302
  linha 11:20 'GET /admin' 200
  linha 12:05 'POST /admin/envio' 200
  linha 12:31 'GET /envios/nota.php' 200
} > access.log
echo '<?php echo "laboratorio"; ?>' > site/envios/nota.php
echo '<h1>Loja!</h1>' > site/index.html
touch -d '2026-03-10 02:12:05 UTC' site/envios/nota.php
touch -d '2026-03-10 02:12:20 UTC' site/index.html
```

**Rode**, uma pergunta por vez. Primeiro, guarde uma cópia do que encontrou, antes de consertar:

```sh
cp -a site copia-site; cp -a access.log copia-access.log; sha256sum access.log copia-access.log
```

**O que mudou?** Compare com a lista do dia da publicação:

```sh
hashdeep -r -l -a -vv -k publicado.txt site
```

**Quando?** Os arquivos mexidos naquela hora, em ordem:

```sh
TZ=UTC find site -type f -newermt '2026-03-10 02:00 UTC' ! -newermt '2026-03-10 03:00 UTC' \
  -printf '%TH:%TM %p\n' | sort
```

**Quem?** Quem conseguiu enviar algo (`POST` sem erro) e tudo o que esse endereço fez com sucesso:

```sh
lnav -n -c ";SELECT c_ip, count(*) AS total FROM access_log WHERE cs_method = 'POST' AND sc_status < 400 GROUP BY c_ip" access.log
lnav -n -c ";SELECT log_time, cs_method, cs_uri_stem, sc_status FROM access_log WHERE c_ip = '203.0.113.50' AND sc_status < 400 ORDER BY log_time" access.log
```

**Confira.** O hashdeep acusa o `index.html` (mudou) e o `nota.php` (novo), e o `config.ini` não. Juntando
com o log, a história fecha:

| Hora | Aconteceu | De onde veio a informação |
|---|---|---|
| 02:10 | 50 senhas erradas do mesmo IP | log, `401` |
| 02:11 | uma senha certa, e a entrada no `/admin` | log, `302` e `200` |
| 02:12:05 | envio de um arquivo; surge o `nota.php` | log **e** data do arquivo |
| 02:12:20 | a página inicial muda | data do arquivo |
| 02:12:31 | alguém abre o `nota.php`, e o servidor o executa | log |

**Explique:** a senha foi adivinhada, o painel aceitou um `.php` e o servidor o executou. São três
falhas, e consertar só a página deixa as três abertas. A data de arquivo pode ser falsificada (veja
[Uma data que mente](05-forense.md#uma-data-que-mente)); aqui ela vale porque **bate com o log**.

**Decida**, nesta ordem:

1. Tire o painel do ar e encerre as sessões abertas: a senha nova não derruba quem já entrou.
2. Troque a senha daquela conta e tudo o que o site guarda: banco, chaves de API.
3. Republique a partir do git, em vez de apagar o `nota.php` à mão: pode haver outro que você não viu.
4. Procure quem mais abriu o `nota.php`, e o mesmo IP nos outros sites do servidor.
5. Feche as portas: limite de tentativas ([Fail2ban](02-detectar-invasao.md#fail2ban)), segundo fator no
   painel e pasta de envios que não executa PHP.

**Limpe** só depois do caso 2, que usa o mesmo log: `rm -r ~/lab/caso`.

## Caso 2: o CrowdSec teria visto?

**Situação:** depois do caso 1, você quer saber se o CrowdSec teria barrado o ataque. Dá para repassar
o log antigo por ele, sem esperar o próximo.

**Rode**, com o serviço ligado:

```sh
cd ~/lab/caso
sudo crowdsec -c /etc/crowdsec/config.yaml -no-api -type nginx -dsn "file://$PWD/access.log"
sudo cscli alerts list
sudo cscli decisions list
```

**Confira:** um alerta para `203.0.113.50`, do cenário `http-generic-401-bf`, com seis eventos em
cinco segundos. Já o `decisions list` responde `No active decisions`: o bloqueio é contado a partir da
data do log e nasceu vencido. Com um log de **hoje**, ele bloquearia de verdade: cuidado com o seu IP.

**Agora o seu cenário.** O pronto conta qualquer `POST` com 401. Este olha só o `/login`, e aceita
qualquer método. Salve como `/etc/crowdsec/scenarios/lab-login.yaml`:

```yaml
type: leaky
name: lab/login-errado
description: "senha errada repetida no /login"
filter: "evt.Meta.log_type == 'http_access-log' && evt.Meta.http_path == '/login' && evt.Meta.http_status == '401'"
groupby: evt.Meta.source_ip
capacity: 5
leakspeed: 10s
blackhole: 5m
labels:
  service: http
  type: bruteforce
  remediation: true
```

| Campo | É |
|---|---|
| `type: leaky` | um balde furado: cada falha põe uma gota, e o tempo tira |
| `capacity` · `leakspeed` | cabem 5 gotas · vaza uma a cada 10 s. Transbordou, é alerta |
| `groupby` | um balde por IP |
| `blackhole` | depois do alerta, fica quieto por 5 minutos sobre o mesmo IP |

Confira a sintaxe com `sudo crowdsec -c /etc/crowdsec/config.yaml -t` e repasse o log: agora são dois
alertas do mesmo IP, um de cada cenário.

**Explique:** quem erra a senha uma vez por minuto nunca enche o balde. É por isso que se ajusta o
`leakspeed` ao **seu** público, e que o segundo fator continua necessário.

**Limpe:** `sudo rm /etc/crowdsec/scenarios/lab-login.yaml`, `sudo systemctl reload crowdsec` e
`sudo cscli alerts delete --ip 203.0.113.50`.

## Caso 3: corrigir uma regra e provar

**Situação:** pediram um PC "dentro da norma CIS". Você vai corrigir **uma** regra e mostrar o antes e o
depois. Precisa do `ssg-debian13-ds.xml` na pasta (veja [OpenSCAP](01-auditar-e-endurecer.md#openscap)).

```sh
regra=xccdf_org.ssgproject.content_rule_package_pam_pwquality_installed
sudo oscap xccdf eval --profile cis_level1_workstation --rule $regra ssg-debian13-ds.xml   # fail
sudo apt install libpam-pwquality
sudo oscap xccdf eval --profile cis_level1_workstation --rule $regra ssg-debian13-ds.xml   # pass
```

**Confira:** o `Result` passa de `fail` para `pass`. Já deu `pass` de primeira? O pacote já estava aí: rode
sem o `--rule` e escolha outra que falhou.

**Explique:** o `libpam-pwquality` recusa senha fraca **na troca**; as que já existem continuam valendo.
Cumprir a regra não é o mesmo que estar seguro: leia sempre o motivo (*Rationale*) no relatório.

**Limpe:** `sudo apt remove libpam-pwquality`, se não quiser ficar com ele.

## Caso 4: a partição que sumiu

**Situação:** o disco externo aparece vazio e o sistema oferece formatar. **Não aceite.**

**Prepare** um disco de mentira e apague a tabela de partições dele:

```sh
mkdir -p ~/lab/disco && cd ~/lab/disco && echo 'fotos da viagem' > fotos.txt
truncate -s 32M disco.img && echo 'start=2048, type=c' | /usr/sbin/sfdisk -q disco.img
/usr/sbin/mkfs.vfat --offset 2048 -n LAB disco.img 31744
mcopy -i disco.img@@1M fotos.txt ::
dd if=/dev/zero of=disco.img bs=512 count=1 conv=notrunc      # o "acidente"
mmls disco.img                                                # nada: a tabela sumiu
cp disco.img copia.img && testdisk copia.img
```

**Rode**, no TestDisk: `Proceed` → `Intel` → `Analyse` → `Quick Search`. Aparece uma linha com `[LAB]`.
Aperte `P`: o `FOTOS.TXT` está lá, então é ela. `q` volta, `Enter` continua, `Write` e `y` gravam. Saia com
`Quit`.

**Confira:** `mmls copia.img` mostra de novo a partição no setor 2048, e
`fls -o 2048 copia.img` lista o `fotos.txt`.

**Explique:** só o índice do disco tinha sumido; os arquivos nunca saíram do lugar. Formatar criaria um
sistema de arquivos vazio **por cima** deles. E o conserto foi na cópia: se desse errado, o original
continuaria igual.

**Limpe:** `rm -r ~/lab/disco`.

## Caso 5: a planilha com macro

**Situação:** chegou uma planilha por e-mail. Tem macro? O que ela faz?

**Prepare** uma, com a macro de exemplo do projeto XlsxWriter, que só mostra uma mensagem:

```sh
mkdir -p ~/lab/planilha && cd ~/lab/planilha
python3 -m venv v && v/bin/pip -q install xlsxwriter
curl -fsSLO https://raw.githubusercontent.com/jmcnamara/XlsxWriter/main/examples/vbaProject.bin
v/bin/python - <<'FIM'
import xlsxwriter
w = xlsxwriter.Workbook("boleto.xlsm")
w.add_worksheet().write("A1", "laboratorio")
w.add_vba_project("vbaProject.bin")
w.close()
FIM
cp boleto.xlsm boleto.xlsx            # o disfarce: extensão de planilha sem macro
```

**Rode:** `oleid boleto.xlsx` e depois `olevba boleto.xlsx`.

**Confira:** o `oleid` diz que o formato é `Macro-Enabled Workbook (.xlsm)`, apesar do nome. O `olevba`
mostra a macro inteira: `MsgBox ("Hello from Python!")`. No quadro, só um aviso de `Hex Strings`.

**Explique:** a extensão é só um nome; as ferramentas olham o conteúdo. E o `Hex Strings` é alarme
falso: não há `AutoExec` nem programa executado. Num boleto de verdade, a pergunta é outra: por que ele
teria macro?

**Limpe:** `rm -r ~/lab/planilha`.

## Caso 6: um CI com tudo

O [CI da página 07](07-codigo-e-dependencias.md#um-ci-que-junta-tudo) é o começo. Estes trabalhos
completam as oito ferramentas. Ponha-os em `jobs:`, no mesmo arquivo; no lugar de `# …` vão o
`runs-on: ubuntu-latest`, o `steps:` e o mesmo `checkout`:

```yaml
  codigo:
    # …
      - run: pipx run semgrep==1.190.0 scan --metrics=off --error --config p/python --config p/security-audit .
      - run: pipx run checkov==3.4.20 -d . --compact --quiet
  dependencias:
    # …
      - run: docker run --rm -v "$PWD:/src:ro" ghcr.io/google/osv-scanner:v2.8.1 scan source -r /src
  imagem:
    # …
      - run: docker build -t app:ci . && docker save app:ci -o app.tar
      - run: docker run --rm -v "$PWD:/w:ro" anchore/syft:v1.58.0 scan docker-archive:/w/app.tar
      - run: docker run --rm -v "$PWD:/w:ro" anchore/grype:v0.124.0 docker-archive:/w/app.tar --only-fixed --fail-on high
```

| Escolha | Por quê |
|---|---|
| três trabalhos separados | rodam ao mesmo tempo, e você vê qual parte falhou |
| `docker save`, e não o `docker.sock` | dar o `docker.sock` a um container é dar o servidor inteiro a ele |
| versão fixa em tudo | o CI não muda de resultado sozinho; atualize de propósito |

Rode cada linha no seu PC antes: é mais rápido que esperar o GitHub. O Grype baixa o banco de falhas a
cada vez, então conte dois minutos para o trabalho `imagem`; se o seu projeto não gera uma, deixe-o de fora.

## Pratique

- [ ] No caso 1, conte a história só com os arquivos, sem o log: o que se perde?
- [ ] No caso 2, mude o `leakspeed` para `1s` e veja se o seu alerta ainda sai
- [ ] No caso 4, apague o `fotos.txt` da cópia com o `mdel` e ache-o de novo com o `fls`
- [ ] Escreva o caso 1 em cinco linhas, para alguém que não é técnico

---

[← Proteger segredos](08-proteger-segredos.md) · [Manual](../00-indice.md) · [Portas e DNS →](../red-team/01-portas-e-dns.md)
