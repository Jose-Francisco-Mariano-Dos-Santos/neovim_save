# OSINT, segredos e nuvem: o que você deixou à vista

[← Manual](../00-indice.md) · Guia: [Red Team](../../guias/19-red-team.md)

> [!NOTE]
> OSINT é juntar informação que já é pública. Muita invasão começa assim, sem ataque nenhum: uma chave
> num commit antigo ou um arquivo de nuvem aberto. Procure os seus antes.

> [!WARNING]
> **Só nos seus repositórios, na sua conta de nuvem e no seu nome de usuário.** Usar uma chave achada de
> outra pessoa é invasão, mesmo que ela esteja pública. Achou uma? Avise o dono e não teste.

## Qual usar

| Quero… | Ferramenta | Por quê |
|---|---|---|
| impedir que um segredo entre no commit | gitleaks | rápido, sem rede; feito para o *pre-commit* |
| saber quais segredos vazados **ainda funcionam** | TruffleHog | pergunta ao serviço se a chave vale |
| achar armazenamento da minha empresa que alguém deixou aberto | cloud_enum | testa nomes parecidos em três nuvens |
| ver quem pode ler ou escrever num bucket meu | S3Scanner | mostra a permissão de cada um |
| lembrar em que sites tenho conta | Sherlock | procura um nome de usuário em centenas deles |

## Achei um segredo: e agora?

A ordem importa:

1. **Troque a chave** no serviço (revogue a antiga). Faça isto primeiro: o resto não protege nada.
2. Veja no painel do serviço se ela foi **usada** por alguém.
3. Tire do código e ponha num [cofre ou arquivo cifrado](../blue-team/08-proteger-segredos.md).
4. Só então, se quiser, limpe o histórico do git.

Limpar o histórico **não** substitui o passo 1. Quem já clonou tem a cópia, e o GitHub pode guardar
commits antigos por um tempo. Além disso, reescrever o histórico obriga todos a clonar de novo. O passo a
passo oficial está na [documentação do GitHub](https://docs.github.com/pt/authentication/keeping-your-account-and-data-secure/removing-sensitive-data-from-a-repository).

## gitleaks

```sh
gitleaks git . -v --redact       # todo o histórico do repositório
gitleaks dir . -v --redact       # só os arquivos de agora, com ou sem git
```

O `--redact` esconde o segredo na saída: sem ele, a chave vai parar no terminal e no log do CI. Sai com
código `1` quando acha algo, e é isso que faz o CI parar.

| Quero | Opção |
|---|---|
| olhar só o que vai entrar no commit | `gitleaks git --pre-commit --staged` |
| ignorar o que já foi tratado | gere com `-r base.json` e depois use `-b base.json` |
| aceitar uma linha que é exemplo | o comentário `gitleaks:allow` na própria linha |
| olhar só parte do histórico | `--log-opts "origin/main..HEAD"` |
| relatório | `-r saida.sarif -f sarif` |

O `base.json` guarda o segredo se você não usar `--redact` ao gerar: não o ponha no git. Tutoriais com
`gitleaks detect` e `protect` são de versões antigas.

**Cuidado ao ler:** a regra `generic-api-key` acusa qualquer texto aleatório perto de "key" ou "secret".
Identificadores e chaves públicas aparecem aqui sem ser problema.

## TruffleHog

```sh
trufflehog git file://"$PWD" --no-verification --no-update     # não fala com ninguém
trufflehog git file://"$PWD" --results=verified                # testa cada chave no serviço
```

| Resultado | Significa | Faça |
|---|---|---|
| `verified` | o serviço aceitou a chave | troque **agora** |
| `unverified` | tem o formato, mas não foi confirmada | pode ser antiga, falsa ou não testada: confira |
| `unknown` | deu erro ao testar | trate como válida |

> [!WARNING]
> Sem o `--no-verification`, ele **usa a chave** para perguntar ao serviço. Isso aparece no registro da
> conta dona da chave. Em repositório que não é seu, use sempre a opção.

Ele também lê pastas (`trufflehog filesystem .`). No CI, o `--fail` faz sair com código `183`.

## cloud_enum

*Bucket* é uma pasta na nuvem com nome único no mundo. O nome costuma ser fácil de adivinhar
(`empresa-backup`), e o resto depende só da permissão.

```sh
cloud_enum -k minha-empresa -qs                          # troque pelo nome da sua
cloud_enum -k minha-empresa --disable-azure --disable-gcp -t 2 -l achados.txt
```

O `-qs` testa só o nome exato; sem ele, junta centenas de finais (`-dev`, `-backup`, `-logs`). O `-t` é
quantos testes ao mesmo tempo.

**Cuidado ao ler:** o nome existir não quer dizer que é seu. Os nomes são disputados no mundo todo, e
`minha-empresa-dev` pode ser de um desconhecido: confira na lista da **sua** conta e não abra o resto.
*Protected* quer dizer que existe e está fechado, e é o certo.

## S3Scanner

```sh
s3scanner -bucket meu-bucket                             # versão 3 (Go)
s3scanner -bucket-file meus.txt -threads 2
```

Diz se o bucket existe e o que cada grupo pode fazer. Interessam dois: **AllUsers** (o mundo) e
**AuthUsers** (qualquer pessoa com conta na AWS, **não** só a sua equipe).

| Permissão para o mundo | Consequência |
|---|---|
| `READ` | listam o que há lá dentro |
| `WRITE` | põem e apagam arquivos, na sua conta e no seu nome |
| `READ_ACP`, `WRITE_ACP` | leem ou **mudam** as permissões |

Para outros serviços, `-provider gcp` ou `digitalocean`. A versão instalada pelo `pipx` é a antiga, em
Python, com comandos diferentes: `s3scanner scan --bucket meu-bucket`.

## Sherlock

```sh
sherlock meu_usuario --print-found --timeout 10          # o seu
```

Serve para lembrar de contas antigas: feche as que não usa e troque as senhas repetidas. O `--site GitHub`
testa um site só.

**Cuidado ao ler:** erra bastante. O nome pode ser de outra pessoa, e alguns sites respondem "existe" para
tudo. Teste com um nome inventado e comprido: o que aparecer também nele é falso. E procurar terceiros sem
motivo legítimo invade a privacidade deles.

## Receita: a chave que foi apagada e continua lá

**Situação:** alguém pôs o `.env` no git, percebeu e apagou no commit seguinte. Resolveu?

**Prepare** um repositório com uma chave **falsa**, sorteada na hora:

```sh
mkdir -p ~/lab/segredos && cd ~/lab/segredos && git init -q
git config user.name lab; git config user.email lab@lab.local
sortear() { LC_ALL=C tr -dc "$1" </dev/urandom | head -c "$2"; }
{
  echo "AWS_ACCESS_KEY_ID=AKIA$(sortear 'A-Z2-7' 16)"
  echo "AWS_SECRET_ACCESS_KEY=$(sortear 'A-Za-z0-9' 40)"
} > .env
git add .env && git commit -qm "configuracao"
git rm -q .env && echo ola > leia.txt && git add leia.txt && git commit -qm "tira a chave"
```

**Rode:**

```sh
gitleaks dir . --no-banner
gitleaks git . -v --redact --no-banner
trufflehog git file://"$PWD" --no-verification --no-update
```

**Confira:** o primeiro diz `no leaks found`. O segundo acha a chave, com o commit, o autor e a linha. O
TruffleHog também, como *unverified*, e diz que é da AWS.

**Explique:** apagar o arquivo cria um commit **novo**; o antigo continua no histórico, e qualquer clone o
traz junto. Por isso a única saída é trocar a chave.

**Impeça a próxima** com um *pre-commit*, um programa que o git roda antes de gravar:

```sh
printf '#!/bin/sh\nexec gitleaks git --pre-commit --staged --redact --no-banner -v\n' > .git/hooks/pre-commit
chmod +x .git/hooks/pre-commit
git show HEAD~1:.env > .env && git add .env
git commit -m "de novo"; git log --oneline
```

O commit é recusado, e o histórico continua com dois. Um arquivo sem segredo passa:
`git restore --staged .env; git commit --allow-empty -m bom`.

O gancho vale só neste clone, e `--no-verify` o pula. Por isso rode o gitleaks também no CI.

**Limpe:** `cd; rm -rf ~/lab/segredos` (o `-f` é porque o git grava arquivos protegidos).

## Do lado da defesa

| Rastro | Como perceber | Como corrigir |
|---|---|---|
| chave usada de um lugar estranho | registro da nuvem (CloudTrail, na AWS): endereço e horário | revogar; chaves que expiram sozinhas |
| segredo no código | gitleaks no commit e no CI; *push protection* do GitHub | [SOPS ou cofre](../blue-team/08-proteger-segredos.md) |
| bucket aberto | S3Scanner nos seus, todo mês | *Block Public Access* na conta inteira |
| permissão pública no código da infraestrutura | [Checkov](../blue-team/07-codigo-e-dependencias.md) | corrigir antes de criar |

O melhor segredo é o que não existe: no GitHub Actions, prefira o login por OIDC a uma chave guardada.

## Erros comuns

| Mensagem ou sintoma | Causa |
|---|---|
| gitleaks: `0 commits scanned` | não há commits, ou o CI baixou só o último (`fetch-depth: 0` traz todos) |
| o *pre-commit* não roda | faltou o `chmod +x`, ou o `gitleaks` não está no `PATH` do editor |
| TruffleHog não acha uma senha simples | ele procura formatos conhecidos: `senha=abc123` não tem formato |
| cloud_enum lento ou com erros | muitas consultas de DNS: diminua o `-t` ou use `-qs` |

## Pratique

- [ ] Rode o gitleaks no histórico de um projeto **seu** e explique cada linha
- [ ] Ponha o *pre-commit* nesse projeto e tente gravar uma chave sorteada
- [ ] Escreva, para um serviço que você usa, onde se revoga uma chave
- [ ] Rode o Sherlock com o seu nome e com um inventado, e compare

---

[← Vulnerabilidades web](04-vulnerabilidades-web.md) · [Manual](../00-indice.md) · [Proxy e pacotes →](06-proxy-e-pacotes.md)
