# Senhas e wordlists: o que torna uma senha cara de quebrar

[← Manual](../00-indice.md) · Guia: [Red Team](../../guias/19-red-team.md)

> [!NOTE]
> Programa nenhum guarda a senha em texto: guarda um *hash*, um resumo de mão única. Se o banco vazar, o
> que decide tudo é **qual** hash você usou e **quanto** a senha é longa. Aqui você mede isso nos seus.

> [!WARNING]
> **Só com hashes que você mesmo gerou.** Testar senhas de hashes de terceiros é invasão. O objetivo desta
> página é escolher o algoritmo certo no seu código, não quebrar a senha de ninguém.

## Qual usar

| Quero… | Ferramenta | Por quê |
|---|---|---|
| medir o custo de um algoritmo | hashcat | usa a placa de vídeo; mostra tentativas por segundo |
| o mesmo, com muitos formatos e só CPU | John the Ripper | reconhece o formato sozinho e tem um modo de teste |
| descobrir que tipo de hash é | hashID | antes de medir, para escolher o modo certo |
| converter, decodificar, inspecionar um valor | CyberChef | base64, hex, URL, tudo numa página offline |
| uma lista de senhas ou de nomes para testar | SecLists | a coleção padrão, por tema |

**Hydra** testa senhas **contra um serviço ligado** (login web, SSH): tem um laboratório próprio no fim da
página. As demais ferramentas trabalham o hash, offline.

## hashID

```sh
hashid '$2y$08$9WkPA08yPItrHRv197snwOxEvYITWfuB9QUPZTvPN8ohInime.T6a'                 # cole um hash seu
```

Diz os formatos possíveis e, com `-m`, o número do modo do hashcat (`bcrypt [Hashcat Mode: 3200]`). É o
primeiro passo: medir o algoritmo errado não diz nada. **Cuidado ao ler:** um hash cortado ou inválido vira
`Unknown hash` — cole o valor inteiro; e formatos de mesmo tamanho se confundem (todo MD5 tem 32 hex), então
use o contexto (de onde veio o hash) para decidir.

## hashcat

O número do modo (`-m`) diz qual algoritmo. Os três que interessam para comparar custo:

| Algoritmo | Modo | Pensado para |
|---|---|---|
| MD5 | `0` | ser **rápido** — exatamente o que você **não** quer para senha |
| bcrypt | `3200` | ser lento de propósito; o `$2y$05$` mostra o custo |
| Argon2id | `34000` | ser lento **e** gastar memória, o que freia a placa de vídeo. Só no hashcat **7+** |

```sh
hashcat -m 0 hashes.txt lista.txt            # testa a lista contra hashes MD5 seus
hashcat -m 0 hashes.txt -a 3 '?d?d?d?d'      # -a 3: todas as combinações de 4 dígitos
hashcat --show -m 0 hashes.txt               # o que já saiu (fica num "pote", o potfile)
```

> [!WARNING]
> O hashcat precisa de um backend OpenCL. Com placa de vídeo, use o driver dela; **sem placa** (ou num
> servidor), instale `pocl-opencl-icd` e `ocl-icd-libopencl1`. Sem isso ele diz `No OpenCL ... found` ou
> `No devices found` e sai sem quebrar nada — parece "senha forte", e é só a falta do backend. Confira com
> `hashcat -I`.

| Quero | Opção |
|---|---|
| ver a velocidade sem quebrar nada | `-b -m 3200` (benchmark: tentativas por segundo) |
| estimar quanto falta | durante a execução, tecle `s` (status) |
| limpar o resultado guardado | apague o `hashcat.potfile` (em `~/.local/share/hashcat/`; versões antigas, `~/.hashcat/`) |

**Cuidado ao ler:** o número de `-m` é tudo. Rodar MD5 (`0`) contra um hash bcrypt não acha nada e parece
"senha forte", quando é só o modo errado.

## John the Ripper

Reconhece o formato sozinho e serve bem para a CPU. **Atenção à versão:** o pacote `john` do Debian é o
*core*, que conhece poucos formatos — bcrypt sim, `raw-md5` não. A versão *jumbo* (a do Kali, ou compilada
do [repositório](https://github.com/openwall/john)) é que tem `--list=formats`, `raw-md5` e `argon2`.

```sh
john --test --format=bcrypt                            # velocidade, sem quebrar nada (core e jumbo)
john --wordlist=lista.txt --format=bcrypt hashes.txt   # testa a lista nos hashes bcrypt
john --show hashes.txt                                 # o que saiu (sem --format, ele relembra)
```

Para MD5 cru o core não serve: use o hashcat (`-m 0`) ou o john *jumbo* (`--format=raw-md5`). O `--test` é o
jeito mais limpo de comparar custo: mede tentativas por segundo sem precisar de hash.

## CyberChef

Uma página web que roda **no seu navegador, sem enviar nada**. Você empilha operações ("receita"): decodificar
base64, converter hex, tirar URL-encoding, calcular um hash. Útil quando um valor não é um hash, e sim algo
codificado. Baixe a versão offline do [repositório](https://github.com/gchq/CyberChef) e abra o arquivo local.

## SecLists

A coleção padrão de listas, por tema: senhas em `Passwords/`, nomes em `Usernames/`, caminhos web em
`Discovery/Web-Content/` (veja [Descobrir conteúdo](03-descobrir-conteudo.md)).

```sh
# Kali: sudo apt install seclists   →   /usr/share/seclists
# Debian/macOS: não há pacote. Clone (é grande, ~1 GB) ou baixe só um arquivo do GitHub:
git clone --depth 1 https://github.com/danielmiessler/SecLists ~/SecLists
```

A famosa `rockyou.txt` (≈14 milhões de senhas vazadas) é a lista mais usada. No Kali já vem em
`/usr/share/wordlists/rockyou.txt.gz` (`gunzip` para abrir); do `git clone` acima, extraia e use assim:

```sh
cd ~/SecLists/Passwords/Leaked-Databases && tar xf rockyou.txt.tar.gz    # vira rockyou.txt
L=~/SecLists/Passwords/Leaked-Databases/rockyou.txt                      # a lista é só um arquivo de texto
hashcat -m 0 hashes.txt "$L"                         # quebra de hash
aircrack-ng -w "$L" -b SEU:BSSID captura-01.cap      # Wi-Fi (veja Wi-Fi, 07)
hydra -l admin -P "$L" ssh://127.0.0.1               # login de um serviço seu
```

Lista maior não é melhor: no laboratório comece com uma listinha que contenha a senha plantada; guarde a
`rockyou` para um teste de verdade.

## Hydra

**O que demonstra:** o Hydra testa senhas **contra um serviço ligado** (um formulário de login, SSH). Prova,
no seu laboratório, que um login sem limite de tentativas cede a uma lista de senhas comuns. É barulhento:
cada tentativa é uma linha no log — e é esse rastro que a defesa usa para pegá-lo.

> [!WARNING]
> Só contra um serviço **seu**, em `127.0.0.1`. Rodar o Hydra num login de terceiros é crime, mesmo "para testar".

**Prepare** um login web de mentira, com uma conta de senha fraca (`maria` / `outono2023`):

```sh
mkdir -p ~/lab/hydra && cd ~/lab/hydra
cat > login.py <<'PY'
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import urllib.parse
class H(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def do_POST(self):
        n = int(self.headers.get("Content-Length", 0))
        d = urllib.parse.parse_qs(self.rfile.read(n).decode())
        ok = d.get("user", [""])[0] == "maria" and d.get("pass", [""])[0] == "outono2023"
        b = b"Bem-vindo" if ok else b"Usuario ou senha invalidos"
        self.send_response(200); self.send_header("Content-Length", str(len(b)))
        self.end_headers(); self.wfile.write(b)
    def log_message(self, *a): pass
ThreadingHTTPServer(("127.0.0.1", 8070), H).serve_forever()
PY
python3 login.py &          # deixe rodando; Ctrl-C no fim
printf 'admin\nmaria\njoao\n' > usuarios.txt
printf '123456\noutono2023\nsenha\n' > senhas.txt
```

**Rode** o Hydra devagar (`-t 1`, uma tentativa por vez, para não derrubar o alvo) e pare no primeiro acerto (`-f`):

```sh
hydra -L usuarios.txt -P senhas.txt -t 1 -f 127.0.0.1 -s 8070 \
  http-post-form "/:user=^USER^&pass=^PASS^:Usuario ou senha invalidos"
```

O `^USER^` e o `^PASS^` são trocados por cada par das listas. O texto depois do último `:` é a **marca da
falha**: se a resposta o contém, o Hydra entende que não entrou. Para SSH, o seu: `hydra -l maria -P senhas.txt
-t 1 -f ssh://127.0.0.1`.

**Confira:** sai `login: maria   password: outono2023`. Troque a senha de `maria` por uma longa e aleatória,
repita, e o Hydra varre as listas sem **achar** nada: a mesma lição da receita do bcrypt, agora pela rede.

**Para o Blue Team:** essas tentativas deixam rastro óbvio — dezenas de falhas do mesmo IP em segundos, com
nome de programa no lugar do navegador. Ache-as com a receita de
[logs](../blue-team/04-logs-e-caca.md#receita-achar-quem-tentou-adivinhar-a-senha) e bloqueie o IP insistente
com o [Fail2ban](../blue-team/02-detectar-invasao.md#fail2ban). Na aplicação, a correção é limite de
tentativas, bloqueio por conta e **2FA**: aí nenhuma lista resolve.

**Limpe:** `Ctrl-C` no `login.py` e `rm -r ~/lab/hydra`.

| Como perceber | Como corrigir |
|---|---|
| muitas falhas de login do mesmo endereço em segundos | [Fail2ban ou CrowdSec](../blue-team/02-detectar-invasao.md) para bloquear quem insiste |
| senhas comuns aceitas | exigir senha longa; conferir contra listas de senhas vazadas |
| login sem segundo fator | ligar o segundo fator (2FA); limitar tentativas por conta |

Documentação: [repositório oficial](https://github.com/vanhauser-thc/thc-hydra).

## Receita: por que bcrypt vence o MD5

> [!NOTE]
> Os valores abaixo são **exemplo ilustrativo**: a velocidade depende da sua placa de vídeo. O que não muda
> é a ordem de grandeza entre os algoritmos.

**Situação:** o seu sistema guarda senhas. Faz diferença trocar MD5 por bcrypt?

**Prepare** três senhas **inventadas** suas — uma curta (`sol`), uma comum (`senha123`) e uma longa e
aleatória — e gere o hash de cada uma em MD5 e em bcrypt:

```sh
mkdir -p ~/lab/senhas && cd ~/lab/senhas
for s in sol senha123 'veleiro-ROXO-42-campo'; do printf '%s' "$s" | md5sum | cut -d' ' -f1; done > md5.txt
# bcrypt precisa do apache2-utils (htpasswd); cada hash já inclui um "sal" aleatório:
for s in sol senha123 'veleiro-ROXO-42-campo'; do htpasswd -nbBC 8 x "$s" | cut -d: -f2; done > bcrypt.txt
# Argon2id (pacote argon2): o sal vai no comando (8+ caracteres); -id escolhe a variante
for s in sol senha123 'veleiro-ROXO-42-campo'; do printf '%s' "$s" | argon2 umSalBemGrande -id -t 2 -m 16 -p 1 -e; done > argon2.txt
printf '123456\nsenha123\nsol\nbrasil\n' > comuns.txt
```

**Rode** a mesma lista contra os dois e compare a velocidade (veja o aviso do hashcat sobre o OpenCL):

```sh
hashcat -b -m 0      # MD5:    bilhões de tentativas por segundo
hashcat -b -m 3200   # bcrypt: alguns milhares por segundo
hashcat -m 0    md5.txt    comuns.txt     # num teste de verdade, troque por uma lista do SecLists
hashcat -m 3200 bcrypt.txt comuns.txt
```

**Confira:** no MD5, `sol` e `senha123` saem na hora; no bcrypt, demoram muito mais, e a longa não sai em
nenhum dos dois. O benchmark explica: o MD5 faz bilhões de tentativas por segundo, o bcrypt alguns milhares.
O Argon2id nem dá para testar com as ferramentas do Debian (o hashcat só o conhece a partir da **versão 7**, e
o `john` *core* não o conhece): essa dificuldade de atacar é o ponto.

**Explique:** três lições, todas para o **seu** código:

| Lição | No código |
|---|---|
| nunca MD5 nem SHA simples para senha | use bcrypt, scrypt ou **Argon2id** (hashcat 7 `-m 34000`) |
| o custo do bcrypt é ajustável | o `-C 8` é o "fator" (o custo); cada ponto dobra o tempo |
| o algoritmo não salva senha fraca | a longa resistiu a tudo: exija comprimento, não "um número e um símbolo" |

**Limpe:** `cd; rm -r ~/lab/senhas`.

## Do lado da defesa

| Rastro | Como perceber | Como corrigir |
|---|---|---|
| tentativas de login em sequência | [Fail2ban](../blue-team/02-detectar-invasao.md), ou a receita de [logs](../blue-team/04-logs-e-caca.md) | limite de tentativas; 2FA |
| senha guardada em MD5 ou texto | [Semgrep](../blue-team/07-codigo-e-dependencias.md) procurando `md5(` perto de "senha" | reescrever para Argon2id |
| a mesma senha em vários sistemas | — | cofre de senhas; senhas únicas |

## Erros comuns

| Mensagem ou sintoma | Causa |
|---|---|
| hashcat: `No hashes loaded` | o modo `-m` não bate com o formato do arquivo: confira no hashID |
| hashcat: `Separator unmatched` | o arquivo tem o nome do usuário junto: deixe só o hash |
| John não acha nada e some rápido | ele já resolveu antes: veja com `--show`, ou apague `~/.john/john.pot` |
| hashcat: `No OpenCL ... found` ou `No devices found` | falta o backend: instale `pocl-opencl-icd` e `ocl-icd-libopencl1`, ou use a placa de vídeo |
| John: `Unknown option: --list=formats` ou `Unknown ciphertext format` | o `john` do Debian é o *core*; para `raw-md5` use o hashcat ou o john *jumbo* |
| tudo "sai na hora" | você gerou os hashes com um algoritmo rápido: era esse o ponto |

## Pratique

- [ ] Gere hashes MD5 e bcrypt de três senhas suas e compare com `hashcat -b`
- [ ] Rode `john --test --format=bcrypt` e anote as tentativas por segundo
- [ ] Use o hashID num hash seu e descubra o modo do hashcat
- [ ] Ache no seu código onde a senha é guardada e confira o algoritmo
- [ ] Faça o laboratório do Hydra e depois ache o ataque no log com a receita do Blue Team

---

[← Wi-Fi](07-wifi.md) · [Manual](../00-indice.md) · [Active Directory →](09-active-directory.md)
