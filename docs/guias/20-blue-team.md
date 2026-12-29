# Blue Team: ferramentas de defesa

[← Índice](00-indice.md)

> [!NOTE]
> **Você vai precisar:** nada para abrir o painel. Para instalar, o gerenciador de pacotes do
> sistema ou `go`, `cargo`, `pipx`: o painel escolhe o que já funciona neste PC. As que
> olham o sistema inteiro (Lynis, NetHogs…) pedem a senha de administrador.
> **No fim você sabe:** dar uma nota de segurança ao seu PC e melhorar essa nota, ver qual
> programa está falando com a internet agora, achar dependências com falha conhecida, guardar
> senhas no git sem vazar e o que fazer primeiro quando algo parece errado.

O outro lado do [Red Team](19-red-team.md): auditar e endurecer o seu PC,
detectar invasão, vigiar a rede, ler logs, investigar um incidente e achar falhas
no seu próprio código. Abre com `<leader>A` ou `:BlueTeam`.

> [!WARNING]
> **Defender também tem limite**: audite e vigie só máquinas e redes suas, ou com autorização.
> Capturar o tráfego dos outros é crime, mesmo com uma ferramenta de defesa.

## Atalhos

Dentro do painel (`<leader>A`), as teclas são as mesmas do Red Team:

| Tecla | O que faz |
|---|---|
| `<CR>` | abre a ferramenta (ou instala, se faltar). As que não têm tela própria mostram a ajuda e deixam o terminal aberto |
| `i` | instala de fonte oficial (mostra o comando antes, e os outros caminhos) |
| `g` | abre o repositório no GitHub para **ver o código** |
| `y` | copia o comando de instalação |
| `R` | relatório do que está instalado (também `:BlueTeam report`) |
| `f` | filtra: todas, só prontas, só as que faltam |
| `]` / `[` | categoria seguinte / anterior |
| `<Tab>` | troca para o [Red Team](19-red-team.md) (ataque) |
| `t` | abre um terminal com as ferramentas no PATH |
| `r` | atualiza a lista (depois de instalar) |
| `?` | lista todas as teclas · `q` fecha |

O sinal na frente diz o estado: `✓` pronta · `○` dá para instalar aqui · `◌` sem
instalação neste sistema. À direita de cada categoria, quantas já estão prontas (`2/6`).
Na linha do cursor aparece por onde a ferramenta será instalada (`apt`, `go`, `pipx`…).

## Por onde começar

São 43 ferramentas, e ninguém precisa de todas. Comece pela pergunta:

| Quero… | Ferramenta | Primeiro comando |
|---|---|---|
| saber se este PC está bem configurado | Lynis | `sudo lynis audit system --quick` |
| ver que programa usa a internet agora | NetHogs | `sudo nethogs` |
| saber se um arquivo baixado é malicioso conhecido | ClamAV | `clamscan -r -i ~/Downloads` |
| saber se o meu projeto usa biblioteca com falha | OSV-Scanner | `osv-scanner scan source -r .` |
| achar erro perigoso no meu código Python | Bandit | `bandit -r . -ll -ii` |
| conferir o SSH de um servidor meu | ssh-audit | `ssh-audit meu-servidor.com` |
| conferir o HTTPS de um site meu | testssl.sh | `testssl meu-site.com` |
| barrar quem fica tentando a senha do SSH | Fail2ban | `sudo fail2ban-client status sshd` |
| guardar um `.env` no git sem vazar | age + SOPS | [a receita](#guardar-um-env-no-git-sem-vazar) |

## As ferramentas

As categorias seguem a ordem da defesa: prevenir, perceber, investigar. O nome de cada uma
leva à página do manual, com o uso completo.

| Categoria | Ferramentas |
|---|---|
| [Auditar e endurecer este PC](../manual/blue-team/01-auditar-e-endurecer.md) | Lynis, OpenSCAP, ssh-audit, testssl.sh, sslscan, checksec |
| [Detectar invasão neste PC](../manual/blue-team/02-detectar-invasao.md) | ClamAV, Unhide, AIDE, Fail2ban, CrowdSec, auditd |
| [Vigiar a rede](../manual/blue-team/03-vigiar-a-rede.md) | Suricata, Sniffnet, bandwhich, NetHogs |
| [Logs e caça a ameaças](../manual/blue-team/04-logs-e-caca.md) | lnav, GoAccess, sigma-cli, Chainsaw |
| [Forense](../manual/blue-team/05-forense.md) | Volatility 3, The Sleuth Kit, Plaso, TestDisk, ExifTool, hashdeep |
| [Análise de malware](../manual/blue-team/06-analise-de-malware.md) | YARA, capa, FLOSS, oletools, binwalk |
| [Código, dependências e containers](../manual/blue-team/07-codigo-e-dependencias.md) | Semgrep, Bandit, OSV-Scanner, pip-audit, Grype, Syft, Checkov, zizmor |
| [Proteger segredos](../manual/blue-team/08-proteger-segredos.md) | age, SOPS, cosign, KeePassXC (CLI) |

Para capturar pacotes (tshark, termshark) e procurar segredos vazados (gitleaks,
TruffleHog), veja o painel do Red Team: servem aos dois lados.

**Em outros sistemas:** no macOS só faltam OpenSCAP, Unhide, CrowdSec e auditd. No Windows,
cerca de metade instala direto (as de código, malware e forense, na maioria); as que vigiam o
sistema aparecem com `◌` e rodam pela WSL, onde enxergam **o Linux da WSL**, não o Windows.

## O que fica ligado depois de instalar

A instalação usa só fontes oficiais, e a prévia mostra o comando antes (dá para editar), como
no [Red Team](19-red-team.md#como-a-instalação-é-segura). A diferença é que algumas defesas
**são serviços**: no Debian e no Ubuntu, passam a rodar sozinhas.

| Ferramenta | Serviço | O que faz sozinho |
|---|---|---|
| Fail2ban | `fail2ban` | bloqueia por um tempo o IP que erra a senha do SSH |
| CrowdSec | `crowdsec` | lê os logs e troca sinais de ataque com a central do projeto |
| Suricata | `suricata` | compara o tráfego com regras (baixe-as com `sudo suricata-update`) |
| auditd | `auditd` | registra o que as suas regras mandarem |
| ClamAV | `clamav-freshclam` | baixa as assinaturas novas |

Para ver e desligar: `systemctl status <serviço>` e `sudo systemctl disable --now <serviço>`.
Fail2ban e CrowdSec fazem o mesmo trabalho: escolha **um**.

## Receitas

### Dar uma nota para este PC e melhorá-la

1. `<leader>A` → Lynis → `i` para instalar e `<CR>` para rodar. Leva um ou dois minutos.
2. No fim aparecem `Warnings` (resolva primeiro), `Suggestions` e o *Hardening index*, de 0 a 100.
3. Guarde o resultado, porque a próxima auditoria o substitui:

   ```sh
   mkdir -p ~/lab/lynis && cd ~/lab/lynis
   sudo grep -E '^(suggestion|warning|hardening_index)' /var/log/lynis-report.dat | sort > antes.txt
   ```

4. Escolha **uma** sugestão. O código dela explica o motivo: `sudo lynis show details PKGS-7370`.
5. Corrija, rode de novo e compare:

   ```sh
   sudo lynis audit system --quick
   sudo grep -E '^(suggestion|warning|hardening_index)' /var/log/lynis-report.dat | sort > depois.txt
   diff antes.txt depois.txt            # "<" sumiu, ">" é novo
   ```

Compare a nota só com a **desta** máquina. Um Debian mínimo, sem nada configurado, tirou
60 no teste, e 100 não é a meta: várias sugestões só fazem sentido num servidor.

### Descobrir quem está usando a internet

1. `sudo nethogs`: uma linha por programa. `r` ordena pelo que recebe, `s` pelo que envia, `m`
   troca velocidade por total.
2. Achou um programa estranho? `sudo bandwhich -n` mostra **com que endereço** ele fala.
3. `whois <ip>` diz de quem é o endereço. Cloudflare, Akamai e AWS são normais: quase todo site
   passa por uma delas.
4. Ainda estranho? `sudo ls -l /proc/<pid>/exe` mostra onde está o programa de verdade.

Para testar com um tráfego que você mesmo cria, faça a
[receita do manual](../manual/blue-team/03-vigiar-a-rede.md#receita-quem-está-usando-a-minha-banda).

### Achar dependências com falha

Este projeto de mentira tem uma biblioteca velha de propósito:

```sh
mkdir -p ~/lab/deps && cd ~/lab/deps
printf 'jinja2==3.1.2\niniconfig==2.1.0\n' > requirements.txt
osv-scanner scan source -r .
```

Só o `jinja2` aparece. A coluna *FIXED VERSION* diz para onde ir: vale a **maior** das versões
listadas. Troque no arquivo, rode de novo e o resultado é `No issues found`. Depois faça o mesmo na
pasta de um projeto seu: ele lê os arquivos de dependência de várias linguagens. Só o Python?
`pip-audit -r requirements.txt`.

### Conferir um servidor seu

```sh
ssh-audit -l warn meu-servidor.com       # SSH: só o que merece atenção
testssl -p -S meu-site.com               # HTTPS: protocolos e certificado, rápido
```

- **ssh-audit:** `[fail]` é para tirar, `[warn]` é para tirar se nenhum cliente antigo depender.
  Um OpenSSH novo já sai com `[fail]` nas curvas `nistp`: é desconfiança, não invasão conhecida.
- **testssl:** vermelho é grave; TLS 1.0 e 1.1 têm de estar desligados.

Antes de mudar o SSH, leia
[Corrigir sem se trancar do lado de fora](../manual/blue-team/01-auditar-e-endurecer.md#corrigir-sem-se-trancar-do-lado-de-fora).
Numa VPS, o `<leader>kb` tem um passo pronto para cada coisa (SSH, firewall e Fail2ban):
[Preparar um servidor](06-publicar.md#preparar-um-servidor).

### Guardar um `.env` no git sem vazar

O age cria a chave; o SOPS cifra os valores e deixa os nomes à vista, então o `git diff`
continua útil.

```sh
# uma vez por PC: cria a chave onde o SOPS procura (Linux) e mostra a pública (age1…)
mkdir -p ~/.config/sops/age && age-keygen -o ~/.config/sops/age/keys.txt

# em cada projeto: o .env aberto fica fora do git ANTES de qualquer commit
echo .env >> .gitignore
sops encrypt --age age1… --filename-override segredos.env --output segredos.env .env
git add .gitignore segredos.env
```

| Quero | Comando |
|---|---|
| ver a chave pública de novo | `age-keygen -y ~/.config/sops/age/keys.txt` |
| editar os segredos | `sops segredos.env` (cifra de novo ao salvar) |
| ler | `sops decrypt segredos.env` |
| rodar a app sem gravar o segredo no disco | `sops exec-env segredos.env './app'` |

> [!WARNING]
> Perdeu o `keys.txt`, perdeu os segredos: guarde uma cópia fora deste PC, e nunca no git. E se
> um segredo **já vazou**, cifrar não resolve: troque-o primeiro no serviço que o criou.

### Recebi um arquivo estranho

**Não abra.** Nesta ordem:

```sh
file suspeito                        # o que ele é de verdade, seja qual for a extensão
sha256sum suspeito                   # pesquise este número: não envia o arquivo a ninguém
clamscan suspeito                    # malicioso já conhecido?
olevba suspeito                      # só documento do Office: mostra as macros
```

"Nada encontrado" quer dizer que ninguém o conhece ainda, não que é seguro. Para ir mais
longe sem executar: [Análise de malware](../manual/blue-team/06-analise-de-malware.md).

### Desconfio que invadiram este PC

1. **Tire da rede** (cabo, Wi-Fi) e **não desligue nem reinicie**: a memória se perde.
2. **Anote** a hora e o que você viu, a cada passo.
3. Procure o que se esconde: `sudo unhide sys proc` (leva minutos). Só preocupa o que aparece
   **de novo** na segunda vez.
4. Veja o que mudou no disco, se você já tinha a base do AIDE:
   `sudo aide --config /etc/aide/aide.conf --check`.
5. **Copie antes de limpar**: [Antes de tocar em qualquer coisa](../manual/blue-team/05-forense.md#antes-de-tocar-em-qualquer-coisa).
6. Confirmou? Troque as senhas **por outro aparelho** e reinstale o sistema: num PC invadido, nem
   as ferramentas são confiáveis.

## Uma rotina que cabe no mês

| Quando | O que fazer |
|---|---|
| toda semana | atualizar o sistema e ver o que está exposto em `<leader>kz` ([Gerenciar](07-gerenciar.md#o-que-este-pc-está-expondo)) |
| antes de publicar um projeto | `osv-scanner` na pasta e gitleaks (no Red Team) atrás de senha esquecida |
| todo mês | Lynis: compare com a nota anterior e corrija uma sugestão |
| depois de atualizar um servidor com AIDE | conferir a lista e aceitar o novo estado: `sudo aideinit -y -f` |

## Problemas comuns

| Sintoma | O que fazer |
|---|---|
| "Precisa de 'cargo' instalado" (ou go, pipx) | instale essa dependência primeiro; Sniffnet e bandwhich pedem o Rust no Linux |
| Instalei e ficou um serviço ligado | veja [O que fica ligado](#o-que-fica-ligado-depois-de-instalar) |
| `sudo: bandwhich: command not found` | o `sudo` não olha o `~/.cargo/bin`: `sudo $(command -v bandwhich) -n` (pelo painel já funciona) |
| `testssl: command not found` | fora do Debian e do Ubuntu, o comando pode ser `testssl.sh` |
| O AIDE acusa muita coisa | a base é de antes da última atualização: confira a lista e refaça com `sudo aideinit -y -f` |
| O ClamAV diz `Known viruses: 0` | faltam as assinaturas: `systemctl status clamav-freshclam` |
| O Fail2ban bloqueou você | por outra rede: `sudo fail2ban-client set sshd unbanip <seu ip>`, e ponha o IP no `ignoreip` |
| SOPS: `Failed to get the data key` | este PC não tem a chave que cifrou o arquivo: confira o `keys.txt` |
| `◌` no Windows | sem instalação direta: use pela WSL |

## Ideias para mostrar

- Rode o Lynis, aplique três sugestões e mostre a nota antes e depois.
- Numa VM sua, ataque com o [Red Team](19-red-team.md) e veja o que o Suricata e o
  Fail2ban registram.
- Refaça [O site amanheceu diferente](../manual/blue-team/09-laboratorio.md#caso-1-o-site-amanheceu-diferente)
  e apresente a linha do tempo.
- Um repositório público com o `segredos.env` cifrado e a app rodando com `sops exec-env`.

## Pratique

- [ ] Rode o Lynis, corrija uma sugestão e mostre no `diff` que ela sumiu
- [ ] Deixe o NetHogs aberto cinco minutos sem usar o PC: o que continua enviando?
- [ ] Rode o `osv-scanner` num projeto antigo seu e atualize uma dependência
- [ ] Cifre um `.env` de teste, faça o commit e confira no `git show` que a senha não aparece
- [ ] Rode o `:BlueTeam report` e escolha as três ferramentas que faltam para o seu caso

> [!TIP]
> **A fundo, no manual:** [Auditar e endurecer](../manual/blue-team/01-auditar-e-endurecer.md)
> · [Detectar invasão](../manual/blue-team/02-detectar-invasao.md)
> · [Vigiar a rede](../manual/blue-team/03-vigiar-a-rede.md)
> · [Logs e caça](../manual/blue-team/04-logs-e-caca.md)
> · [Forense](../manual/blue-team/05-forense.md)
> · [Análise de malware](../manual/blue-team/06-analise-de-malware.md)
> · [Código e dependências](../manual/blue-team/07-codigo-e-dependencias.md)
> · [Proteger segredos](../manual/blue-team/08-proteger-segredos.md)
> · [Laboratório: casos completos](../manual/blue-team/09-laboratorio.md)

---

[← Anterior: Red Team](19-red-team.md) · [Índice](00-indice.md)
