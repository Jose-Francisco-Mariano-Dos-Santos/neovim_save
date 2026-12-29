# Logs e caça a ameaças

[← Manual](../00-indice.md) · Guia: [Blue Team](../../guias/20-blue-team.md)

> [!NOTE]
> O log guarda o que aconteceu enquanto ninguém olhava. *Caçar* é partir de uma pergunta ("alguém
> tentou adivinhar senhas?") e procurar a resposta nele. Os quatro só leem: nenhum altera o log.

## Qual usar

| Quero… | Ferramenta | Por quê |
|---|---|---|
| investigar qualquer log, no terminal | lnav | junta vários por hora, filtra e aceita SQL |
| um painel dos acessos de um site | GoAccess | visitas, páginas, erros e IPs, sem configurar nada |
| escrever uma detecção que sirva em vários sistemas | sigma-cli | converte uma regra para cada um |
| procurar ataques em eventos do Windows | Chainsaw | lê `.evtx` e aplica regras Sigma |

Os logs do próprio Linux saem do `journalctl` ([systemd e logs](../servidores/02-systemd-e-logs.md)).

## lnav

Abre um ou vários logs, reconhece o formato e mistura tudo na ordem do relógio.

```sh
lnav /var/log/dpkg.log                    # um arquivo
sudo lnav /var/log/nginx/                 # a pasta inteira, com tudo intercalado
journalctl -b --no-pager | lnav           # o que o systemd guardou desde que ligou
```

| Tecla | Faz |
|---|---|
| `e` · `E` | próximo erro · anterior |
| `w` · `W` | próximo aviso · anterior |
| `/` | busca (regex); `n` e `N` andam |
| `i` | histograma: em que hora houve mais mensagens |
| `p` | mostra os campos que ele separou na linha |
| `?` · `q` | ajuda · sai |

| Digite | Para |
|---|---|
| `:filter-in POST /login` | ver só o que casa |
| `:filter-out healthcheck` | esconder o que atrapalha |
| `:set-min-log-level error` | só erros |
| `:goto 02:10` | ir para uma hora |
| `;SELECT …` | consultar com SQL |

Um log de Nginx ou Apache vira a tabela `access_log`:

| Campo | É |
|---|---|
| `c_ip` | quem pediu |
| `cs_method`, `cs_uri_stem` | o método e o caminho |
| `sc_status`, `sc_bytes` | o código e o tamanho da resposta |
| `cs_user_agent` | o programa que diz ter pedido (dá para mentir) |

Em script, `-n` dispensa a tela e `-c` passa o comando:

```sh
lnav -n -c ';SELECT cs_uri_stem, count(*) AS total FROM access_log WHERE sc_status = 404 GROUP BY 1 ORDER BY 2 DESC LIMIT 10' access.log
```

Muitos 404 em caminhos como `/wp-login.php` ou `/.env`, num site que não os tem, são robôs
procurando falha. É rotina; preocupe-se se algum respondeu **200**.

## GoAccess

Lê o log de acesso e monta um painel, no terminal ou em HTML.

```sh
goaccess access.log --log-format=COMBINED                     # no terminal; q sai
goaccess access.log --log-format=COMBINED -o relatorio.html   # página para abrir ou enviar
```

`COMBINED` é o formato padrão do Nginx e do Apache. Para o Caddy, que escreve JSON, use `CADDY`.

| Quero | Comando |
|---|---|
| incluir os logs antigos, compactados | `zcat -f access.log* \| goaccess - --log-format=COMBINED -o relatorio.html` |
| tirar robôs conhecidos | `--ignore-crawlers` |
| tirar o meu IP | `-e 192.0.2.10` |
| esconder os IPs antes de mostrar a alguém | `--anonymize-ip` |
| dados para outro programa | `-o dados.json` |

| Painel | Procure |
|---|---|
| *Visitor Hostnames and IPs* | um IP muito acima dos outros |
| *HTTP Status Codes* | muito 401 ou 403 (senhas), 404 (varredura), 5xx (o site quebrando) |
| *Time Distribution* | pico fora do horário do seu público |

### Tempo real

```sh
goaccess /var/log/nginx/access.log --log-format=COMBINED -o painel.html --real-time-html --addr=127.0.0.1
```

> [!WARNING]
> O painel mostra os IPs dos visitantes, que são dados pessoais. Sem o `--addr=127.0.0.1`, a porta
> 7890 fica aberta para a rede inteira. Não ponha o HTML numa pasta pública do site; para ver de
> longe, use um [túnel SSH](../rede/02-tuneis.md).

## sigma-cli

Sigma é um formato aberto de regra de detecção. Você escreve uma vez, em YAML, e o `sigma` traduz
para o seu SIEM (o sistema que junta os logs de todas as máquinas): Splunk, Elastic, Loki e outros.

```sh
sigma plugin list                    # para onde dá para converter
sigma plugin install splunk          # cada destino é um complemento
```

Salve como `web_login_falhas.yml`. A primeira parte descreve **um** evento; a segunda, a repetição:

```yaml
title: Falha de login no site
id: 6f9d5a0e-6b0b-4b53-9f0e-0f7a3c2d1b10
status: experimental
description: Resposta 401 na tela de login
logsource:
  category: webserver
detection:
  falha:
    cs-method: POST
    cs-uri-stem: /login
    sc-status: 401
  condition: falha
falsepositives:
  - Alguém que errou a senha
level: low
---
title: Muitas falhas de login do mesmo IP
id: 0c1f1d52-0a35-4c0b-8a53-3f2a4c0f7e11
status: experimental
correlation:
  type: event_count
  rules:
    - 6f9d5a0e-6b0b-4b53-9f0e-0f7a3c2d1b10
  group-by:
    - c-ip
  timespan: 5m
  condition:
    gte: 20
level: high
```

| Parte | É |
|---|---|
| `id` | único por regra: gere com `uuidgen` |
| `logsource` | de que tipo de log ela fala |
| `detection` | os valores que têm de aparecer **juntos** |
| `correlation` | quantas vezes, em quanto tempo, agrupado por quê |

```sh
sigma check web_login_falhas.yml                               # erros e boas práticas
sigma convert -t splunk --without-pipeline web_login_falhas.yml
```

A consulta gerada tem de trazer os mesmos três valores e o limite de 20:

```text
"cs-method"="POST" "cs-uri-stem"="/login" "sc-status"=401
| bin _time span=5m
| stats count as event_count by _time "c-ip"
| search event_count >= 20
```

Um *pipeline* troca os nomes dos campos pelos do seu sistema. O `--without-pipeline` serve para
estudar; no uso real, escolha um em `sigma list pipelines` e passe com `-p`. Regras prontas:
[SigmaHQ](https://github.com/SigmaHQ/sigma).

## Chainsaw

Procura sinais de ataque nos logs de eventos do Windows (`.evtx`), sem precisar de um SIEM. Roda
no Linux: copie os arquivos de `C:\Windows\System32\winevt\Logs` da máquina a investigar.

O instalador traz só o programa. As regras e o mapa de campos vêm dos repositórios:

```sh
mkdir -p ~/lab/evtx && cd ~/lab/evtx
git clone --depth 1 https://github.com/WithSecureOpenSource/chainsaw
git clone --depth 1 https://github.com/SigmaHQ/sigma
git clone --depth 1 https://github.com/sbousseaden/EVTX-ATTACK-SAMPLES amostras
chainsaw hunt amostras/ -s sigma/rules --mapping chainsaw/mappings/sigma-event-logs-all.yml --level critical
```

As amostras são logs de ataques feitos em laboratório, para treino. O antivírus pode reclamar
delas e das regras, porque citam nomes de ferramentas de ataque.

| Quero | Comando |
|---|---|
| procurar uma palavra | `chainsaw search -i powershell amostras/` |
| só um tipo de evento | `chainsaw search -t 'Event.System.EventID: =4625' amostras/` |
| limitar o período, no `hunt` | `--from "2026-03-10T00:00:00" --to "2026-03-11T00:00:00"` |
| o mesmo, no `search` | acrescente `--timestamp Event.System.TimeCreated_attributes.SystemTime` |
| levar para uma planilha | `--csv --output resultado` |

| Evento | Significa |
|---|---|
| 4624 · 4625 | login certo · login errado |
| 4720 | conta criada |
| 7045 | serviço instalado |
| 1102 | o log de segurança foi **apagado**: quase nunca é inocente |

**Cuidado ao ler:** comece por `critical` e `high`. Em `medium` e `low`, a rotina do administrador
aparece bastante: o alerta é uma pergunta a responder, não uma prova. Limpe com `rm -rf ~/lab/evtx`.

## Receita: achar quem tentou adivinhar a senha

**Situação:** o site ficou lento de madrugada. Alguém insistiu na tela de login? (Do outro lado, é o
[Hydra](../red-team/08-senhas-e-wordlists.md#hydra).)

**Prepare** um log com 200 acessos normais e 60 tentativas vindas de um só endereço:

```sh
mkdir -p ~/lab/logs && cd ~/lab/logs
{
  for i in $(seq 200); do
    printf '198.51.100.%d - - [10/Mar/2026:02:%02d:%02d +0000] "GET /produto/%d HTTP/1.1" 200 1500 "-" "Mozilla/5.0"\n' \
      $((i % 40 + 1)) $((i / 60)) $((i % 60)) "$i"
  done
  for i in $(seq 60); do
    printf '203.0.113.50 - - [10/Mar/2026:02:10:%02d +0000] "POST /login HTTP/1.1" 401 90 "-" "python-requests/2.32"\n' $((i - 1))
  done
} > access.log
```

**Rode** primeiro o conjunto, depois a pergunta:

```sh
goaccess access.log --log-format=COMBINED
lnav -n -c ';SELECT c_ip, count(*) AS total FROM access_log WHERE sc_status = 401 GROUP BY c_ip ORDER BY total DESC' access.log
```

Com a regra da seção [sigma-cli](#sigma-cli) nesta pasta, teste-a sem ter um SIEM:

```sh
lnav -n -c ';SELECT log_time, c_ip AS "c-ip", cs_method AS "cs-method", cs_uri_stem AS "cs-uri-stem", sc_status AS "sc-status" FROM access_log' -c ':write-csv-to eventos.csv' access.log > /dev/null
sigma match -e eventos.csv --category webserver --timestamp-field log_time web_login_falhas.yml > /dev/null
```

O `> /dev/null` esconde a lista de eventos e deixa só o resumo na tela.

**Confira:** no GoAccess, 260 pedidos e `203.0.113.50` no topo. No lnav, uma linha só: esse IP, com
60. No sigma, 60 falhas avulsas e, na regra de repetição, 41: ela dispara na 20ª e em cada uma
das seguintes. Os 40 endereços normais não aparecem.

**Explique:** 60 erros em um minuto, do mesmo endereço e com nome de programa no lugar de
navegador, não é gente errando a senha. Mas uma empresa inteira pode sair por um IP só: olhe também
o ritmo e o caminho antes de bloquear. Próximo passo: limitar tentativas na aplicação e criar uma
regra no Fail2ban ([Detectar invasão](02-detectar-invasao.md#fail2ban)). E procure um `200` ou `302`
desse IP no `/login`: se houver, a senha pode ter sido descoberta.

**Limpe:** `rm -r ~/lab/logs`. E se a senha **foi** descoberta? A continuação está em
[O site amanheceu diferente](09-laboratorio.md#caso-1-o-site-amanheceu-diferente).

## Erros comuns

| Mensagem ou sintoma | Causa |
|---|---|
| GoAccess: `Format Errors - Verify your log/date/time format` | o `--log-format` não é o desse log |
| lnav: a consulta no `access_log` vem vazia | nenhum log de acesso foi reconhecido no que você abriu |
| sigma: `processing pipelines` e nada convertido | escolha um com `-p` ou use `--without-pipeline` |
| sigma: `FilenameLengthIssue` | nome de arquivo curto demais: use um como `web_login_falhas.yml` |
| Chainsaw não acha nada | faltou o `--mapping`, ou a pasta não tem `.evtx` |

## Pratique

- [ ] Faça a receita e ache, com SQL, o minuto com mais pedidos
- [ ] Espalhe as 60 falhas por 60 IPs: que consulta ainda mostra o ataque?
- [ ] Mude o limite da regra para 100 e confirme que a repetição não dispara
- [ ] Rode o Chainsaw nas amostras e explique um alerta `critical` em uma frase

---

[← Vigiar a rede](03-vigiar-a-rede.md) · [Manual](../00-indice.md) · [Forense →](05-forense.md)
