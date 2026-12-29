# Auditar e endurecer

[← Manual](../00-indice.md) · Guia: [Blue Team](../../guias/20-blue-team.md)

> [!NOTE]
> Auditar é procurar o que está fraco **antes** de alguém usar; endurecer é corrigir. Estas
> seis ferramentas só leem e relatam: quem muda o sistema é você. Instale e abra cada uma
> pelo `<leader>A`. Audite só máquinas suas.

## Qual usar

| Quero… | Ferramenta | Por quê |
|---|---|---|
| saber por onde começar neste PC | Lynis | olha o sistema todo e sugere, sem configurar nada |
| provar que sigo uma norma (CIS, ANSSI) | OpenSCAP | confere regra por regra e gera relatório |
| conferir o SSH de um servidor | ssh-audit | diz qual algoritmo tirar |
| conferir o HTTPS a fundo | testssl.sh | certificado, protocolos e falhas conhecidas, com nota |
| conferir o HTTPS em segundos | sslscan | só lista o que o servidor aceita |
| saber se um programa foi compilado com proteções | checksec | lê o executável, sem rodá-lo |

O ciclo: **medir → corrigir uma coisa → medir de novo**. Assim você sabe o que quebrou, se quebrar.

## Lynis

Passa por centenas de itens (login, serviços, kernel, pacotes, firewall) e termina com avisos,
sugestões e uma nota, o *Hardening index*.

```sh
sudo lynis audit system --quick      # sem pausas; sem sudo, pula testes
```

| No fim aparece | Significa | Faça |
|---|---|---|
| `Warnings` | problema concreto | resolva primeiro |
| `Suggestions` | dá para melhorar | escolha as que servem ao seu caso |
| `Hardening index` | de 0 a 100 | compare só com **esta** máquina, antes e depois |

Cada item traz um código, como `PKGS-7370`. É por ele que você investiga:

| Quero | Comando |
|---|---|
| entender um item | `sudo lynis show details PKGS-7370` |
| repetir só um teste | `sudo lynis audit system --tests PKGS-7370` |
| rodar agendado, sem cor nem perguntas | `sudo lynis audit system --cronjob` |
| ignorar um item de vez | uma linha `skip-test=PKGS-7370` em `/etc/lynis/custom.prf` |

### Comparar duas auditorias

O resultado fica em `/var/log/lynis-report.dat`, e a próxima auditoria o **substitui**. Guarde
a lista antes de mexer. O exemplo corrige o `PKGS-7370`, que no Debian pede o `debsums` (ele
confere se os arquivos dos pacotes foram alterados):

```sh
mkdir -p ~/lab/lynis && cd ~/lab/lynis
sudo grep -E '^(suggestion|warning|hardening_index)' /var/log/lynis-report.dat | sort > antes.txt
sudo apt install debsums             # a correção
sudo lynis audit system --quick
sudo grep -E '^(suggestion|warning|hardening_index)' /var/log/lynis-report.dat | sort > depois.txt
diff antes.txt depois.txt            # "<" sumiu, ">" é novo
```

O "Install debsums" tem de sair da lista. Pode entrar outro `PKGS-7370`, pedindo para agendar a
conferência: é o passo seguinte. Para desfazer: `sudo apt remove debsums` e `rm -r ~/lab/lynis`.

**Cuidado ao ler:** a nota não é o objetivo, e o Lynis não sabe se isto é notebook ou servidor. Anote por que ignorou.

## OpenSCAP

O `oscap` compara a máquina com um **perfil**: a lista de regras de uma norma. As regras não vêm
com ele, e sim do projeto [ComplianceAsCode](https://github.com/ComplianceAsCode/content), num
arquivo por sistema (`ssg-<sistema>-ds.xml`).

> [!WARNING]
> No Debian 13, o pacote `ssg-debian` só traz arquivos para o Debian 11 e o 12. Pegue o
> `ssg-debian13-ds.xml` no zip da [página de versões](https://github.com/ComplianceAsCode/content/releases)
> (a 0.1.83 tem 213 MB). Arquivo de outro sistema dá `notapplicable`, e isso não é aprovação.

Com o arquivo na pasta atual:

```sh
oscap info ssg-debian13-ds.xml       # que perfis existem
sudo oscap xccdf eval --profile standard \
  --results resultado.xml --report relatorio.html ssg-debian13-ds.xml
xdg-open relatorio.html
```

O perfil `standard` é o começo. Os `cis_level1_workstation` e `cis_level1_server` são mais
exigentes; os `level2` podem atrapalhar o uso diário.

| Resultado | Significa | Faça |
|---|---|---|
| `pass` | cumpre a regra | nada |
| `fail` | não cumpre | leia no relatório o motivo (*Rationale*) e a correção |
| `notapplicable` | a regra não vale para este sistema | se forem **todas**, o arquivo é o errado |
| `error`, `unknown` | o teste não terminou | rode com `sudo` |

| Quero | Comando |
|---|---|
| conferir uma regra só | acrescente `--rule <id da regra>` ao `eval` |
| **ler** a correção em script | `oscap xccdf generate fix --profile standard ssg-debian13-ds.xml > correcao.sh` |
| usar num script | saída `0`: tudo passou · `2`: alguma regra falhou · `1`: erro ao avaliar |

> [!WARNING]
> Não use `--remediate` nem rode o `correcao.sh` inteiro na sua máquina: eles mudam login,
> SSH e serviços de uma vez, e não há comando que desfaça. Teste numa VM com *snapshot*, ou
> copie do script só a regra que você entendeu. Pratique em [Corrigir uma regra e provar](09-laboratorio.md#caso-3-corrigir-uma-regra-e-provar).

## ssh-audit

Conecta a um servidor SSH, sem fazer login, e avalia os algoritmos que ele oferece. Precisa de
um servidor SSH rodando; para o deste PC:

```sh
ssh-audit 127.0.0.1                  # outra porta: 127.0.0.1:2222
ssh-audit -l warn 127.0.0.1          # só o que merece atenção; espere 30 s entre as duas
```

| Na saída | É |
|---|---|
| `(kex)` | troca de chaves: como os dois lados combinam o segredo |
| `(key)` | chave do servidor: prova quem ele é |
| `(enc)` · `(mac)` | cifra do conteúdo · proteção contra alteração |
| `[fail]` · `[warn]` · `[info]` | tire · tire se nenhum cliente antigo depender · só informação |
| `(rec)` | o resumo: `-nome` para tirar, `+nome` para acrescentar |

**Cuidado ao ler:** um OpenSSH atual, sem nenhuma mudança, já recebe `[fail]` nas curvas
`nistp256`, `nistp384` e `nistp521`. O motivo é **desconfiança** da origem delas, não uma
invasão conhecida. Já `ssh-rsa` (SHA-1) e `diffie-hellman-group1-sha1` são fracos de fato.

### Corrigir sem se trancar do lado de fora

O `-` no começo do valor tira da lista padrão, sem você precisar escrever a lista toda:

```sh
echo 'KexAlgorithms -ecdh-sha2-nistp*' | sudo tee /etc/ssh/sshd_config.d/10-algoritmos.conf
sudo sshd -t && sudo systemctl reload ssh      # só recarrega se a configuração for válida
ssh-audit -l warn 127.0.0.1                    # as linhas ecdh-sha2-nistp* sumiram
```

> [!WARNING]
> Num servidor remoto, **não feche a sessão atual**: abra outra, em outro terminal, e só
> depois de ela entrar feche a primeira. Um cliente antigo pode não ter mais nenhum algoritmo
> em comum. Para desfazer, apague o `10-algoritmos.conf` e recarregue de novo.

| Quero | Comando |
|---|---|
| conferir vários servidores meus | `ssh-audit -T servidores.txt` (um `host:porta` por linha) |
| avaliar o **cliente** deste PC | `ssh-audit -c` e, em outro terminal, `ssh -p 2222 a@127.0.0.1` |
| cobrar dos outros o padrão de um servidor bom | `ssh-audit -M padrao.txt bom` e `ssh-audit -P padrao.txt outro` |
| usar num script | saída `0`: bom · `2`: avisos · `3`: falhas · `1`: não conectou |

## testssl.sh

Testa o TLS (a criptografia do HTTPS) de um servidor. No Debian o comando é `testssl`; em
outras instalações, `testssl.sh`. Não tem servidor? A [receita](#receita-certificado-ruim-ou-protocolo-ruim)
cria dois neste PC.

```sh
testssl exemplo.com                  # tudo; leva alguns minutos. Troque pelo seu domínio
testssl -p -S exemplo.com            # só protocolos e certificado: bem mais rápido
```

Vermelho é grave: corrija agora. Marrom e amarelo, planeje. **Magenta** quer dizer que o teste
não pôde ser feito: não conte como aprovado.

| Achado | Correção |
|---|---|
| `TLS 1` ou `TLS 1.1` oferecido | aceite só TLS 1.2 e 1.3 |
| `expired` | renove; o [Caddy](../servidores/06-caddy-e-https.md) renova sozinho |
| `certificate does not match supplied URI` | o certificado é de outro nome: emita um com o domínio certo |
| `Chain of trust` com `NOT ok` | falta enviar o intermediário, ou o certificado é autoassinado |
| `LUCKY13`, `BREACH` como *potentially* | a condição existe, o que não prova que dá para explorar |

| Quero | Opção |
|---|---|
| só as falhas conhecidas | `-U` |
| confiar na minha própria CA | `--add-ca minha-ca.pem` |
| testar e-mail ou banco | `-t smtp`, `-t postgres` |
| no CI, só o que importa | `--severity HIGH --jsonfile achados.json` |

O endereço é sempre o último. E nota `A` fala só da criptografia, não da segurança da aplicação.

## sslscan

Lista em segundos os protocolos, as cifras e o certificado. Bom para conferir depois de mudar algo.

```sh
sslscan exemplo.com                  # troque pelo seu domínio
sslscan --show-certificate exemplo.com:8443
```

| Na saída | Significa |
|---|---|
| `TLSv1.0 enabled` | protocolo antigo ligado: desligue |
| `Preferred` · `Accepted` | a cifra que o servidor escolhe · as outras que aceita |
| verde · amarelo · vermelho | recomendada · fraca · quebrada |

Vários sites no mesmo IP? Diga qual com `--sni-name=exemplo.com`. Para ir devagar, `--sleep=200`.

## checksec

Mostra com que proteções um executável de Linux foi compilado. Elas não consertam o erro do
programa: tornam mais difícil transformar o erro em invasão.

```sh
checksec --file=/bin/ls              # versão 2.x, a do Debian
checksec file /bin/ls                # versão 3.x, a do Homebrew: a sintaxe mudou
```

| Coluna | O que impede | Como ligar no gcc |
|---|---|---|
| `STACK CANARY` | estouro na pilha que troca o endereço de retorno: o programa aborta | `-fstack-protector-strong` |
| `NX` | rodar código colocado na área de dados | já vem ligado |
| `PIE` | saber de antemão onde o código está na memória | `-fPIE -pie` |
| `RELRO` | trocar os endereços das funções de biblioteca (`Full` protege todos) | `-Wl,-z,relro,-z,now` |
| `FORTIFY` | `memcpy`, `strcpy` e parecidas passando do tamanho conhecido | `-O2 -D_FORTIFY_SOURCE=3` |

Compare um programa com e sem proteção:

```sh
mkdir -p ~/lab/checksec && cd ~/lab/checksec
echo 'int main(void) { char nome[32]; nome[0] = 0; return nome[0]; }' > ola.c
gcc ola.c -o protegido -fstack-protector-all -pie -fPIE -Wl,-z,relro,-z,now
gcc ola.c -o exposto -fno-stack-protector -no-pie -Wl,-z,norelro
checksec --dir=.                     # na versão 3.x: checksec dir .
```

O `protegido` tem de mostrar `Full RELRO`, `Canary found` e `PIE enabled`; o `exposto`,
`No RELRO`, `No canary found` e `No PIE`. Os dois ficam com `NX enabled`, porque nada o desligou.

**Falso positivo:** com `-fstack-protector-strong`, um programa sem vetor local aparece sem canário: não há
o que proteger. Limpe com `rm -r ~/lab/checksec`. À mão: [Binário parado](../reverso/01-binario-parado.md).

## Receita: certificado ruim ou protocolo ruim?

**Situação:** o navegador recusa o seu site. O problema é o certificado ou a versão do TLS? São
consertos diferentes.

**Prepare** dois servidores que só este PC alcança. O da porta 8443 usa um certificado vencido e
de outro nome; o da 8444, um certo. Precisa do OpenSSL 3.4 ou mais novo (`openssl version`).

```sh
mkdir -p ~/lab/tls && cd ~/lab/tls
openssl req -x509 -newkey rsa:2048 -nodes -keyout ruim.key -out ruim.pem \
  -subj "/CN=outro.lab.local" -addext "subjectAltName=DNS:outro.lab.local" \
  -not_before 20250101000000Z -not_after 20250201000000Z
openssl req -x509 -newkey rsa:2048 -nodes -keyout bom.key -out bom.pem \
  -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost" -days 90
openssl s_server -accept 127.0.0.1:8443 -cert ruim.pem -key ruim.key -www -quiet & ruim=$!
openssl s_server -accept 127.0.0.1:8444 -cert bom.pem -key bom.key -www -quiet & bom=$!
```

**Rode**, no mesmo terminal, primeiro a visão rápida e depois o diagnóstico:

```sh
sslscan localhost:8443
testssl -p -S --add-ca bom.pem localhost:8443
testssl -p -S --add-ca bom.pem localhost:8444
```

O `--add-ca` diz ao testssl.sh para confiar no `bom.pem`, já que nenhuma autoridade o assinou.

**Confira:**

| | 8443 (ruim) | 8444 (bom) |
|---|---|---|
| TLS 1.0 e 1.1 | não oferecidos | não oferecidos |
| TLS 1.2 e 1.3 | oferecidos | oferecidos |
| validade | `expired`; no sslscan, `Not valid after` em fevereiro de 2025 | dentro do prazo |
| nome | não corresponde a `localhost` | corresponde |

**Explique:** os protocolos são iguais nos dois, então o problema do 8443 é só o certificado.
Mexer nas versões do TLS não ajudaria. Certificado ruim impede de saber **com quem** você fala;
protocolo ruim enfraquece o **sigilo** da conversa. Autoassinado em laboratório é esperado; em
site público, é um achado. Próximo passo num site real: renovar com o domínio certo e testar.

**Limpe:** `kill $ruim $bom` e `rm -r ~/lab/tls`.

## Erros comuns

| Mensagem ou sintoma | Causa |
|---|---|
| Lynis: a nota mudou sem você mexer em nada | a versão do Lynis mudou, ou um dos testes foi sem `sudo` |
| `ssh-audit`: `did not receive banner` ou `Not allowed at this time` | o OpenSSH novo bloqueia por alguns segundos quem conecta e não entra: espere e repita |
| `ssh-audit`: conexão recusada | não há servidor SSH nessa porta: `ss -tln` mostra as abertas |
| `oscap`: `No profile matching suffix … was found` | o nome do perfil não existe nesse arquivo: veja com `oscap info` |
| testssl.sh: `TCP connect problem` | nada responde nessa porta: confira o endereço e o firewall |
| checksec: `Not an ELF file` | é um script, não um executável: não há o que conferir |
| `Unable to negotiate … no matching key exchange method found` | o cliente é antigo e você tirou o que ele usava: atualize-o ou devolva o algoritmo |

## Pratique

- [ ] Faça a receita e diga, sem olhar a tabela, qual servidor tem problema e de que tipo
- [ ] Corrija **uma** sugestão do Lynis e prove com o `diff` que ela saiu da lista
- [ ] Passe o checksec num programa seu, ligue a proteção que faltar e confira de novo
- [ ] Escolha uma sugestão que você **não** vai seguir e escreva o motivo em uma frase

---

[← Claude Code](../ia/01-claude-code.md) · [Manual](../00-indice.md) · [Detectar invasão →](02-detectar-invasao.md)
