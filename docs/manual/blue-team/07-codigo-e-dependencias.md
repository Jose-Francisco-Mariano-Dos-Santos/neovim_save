# Código e dependências: achar a falha antes de publicar

[← Manual](../00-indice.md) · Guia: [Blue Team](../../guias/20-blue-team.md)

> [!NOTE]
> Um projeto tem quatro lugares para a falha entrar: o código que você escreve, as bibliotecas que
> usa, a imagem em que ele roda e o robô que publica. Cada um tem a sua ferramenta. Todas aqui só
> leem arquivos: nenhuma ataca nada.

## Qual usar

| Quero… | Ferramenta | Por quê |
|---|---|---|
| achar erro perigoso em Python, sem configurar | Bandit | uma instalação e um comando |
| o mesmo em qualquer linguagem, com regra minha | Semgrep | a regra se parece com o código |
| saber se uma biblioteca tem falha conhecida | OSV-Scanner | lê os arquivos de dependência de várias linguagens |
| o mesmo, só em Python, e corrigir | pip-audit | consulta o PyPI e sabe atualizar |
| listar tudo o que há numa imagem | Syft | gera o inventário (SBOM) |
| saber o que dessa lista tem falha | Grype | cruza o inventário com os bancos de falhas |
| conferir Dockerfile, Terraform, Kubernetes | Checkov | acha configuração insegura |
| conferir o GitHub Actions a fundo | zizmor | conhece os truques contra o robô |

## Bandit

```sh
bandit -r . -ll -ii                  # só gravidade e certeza médias para cima
```

Sem o `-ll -ii` aparecem também avisos de nível baixo, como "você importou `subprocess`". Eles não
apontam erro: lembram que ali vale olhar.

`-x ./tests` deixa os testes de fora. Num projeto antigo, grave o que já existe com
`-f json -o base.json` e passe a rodar com `-b base.json`: só aparece o que é novo.

Cada aviso traz *Severity* (o estrago possível) e *Confidence* (a certeza da ferramenta). Comece por
alta e alta.

## Semgrep

Procura por **forma**, não por texto: `$DB` vale por qualquer nome e `...` por qualquer coisa. Acha no
código a falha que o Red Team confirma pela rede ([Vulnerabilidades web](../red-team/04-vulnerabilidades-web.md)).

```sh
mkdir -p ~/lab/codigo && cd ~/lab/codigo
cat > app.py <<'FIM'
import subprocess


def busca_ruim(db, nome):
    return db.execute(f"SELECT * FROM usuarios WHERE nome = '{nome}'").fetchall()


def busca_certa(db, nome):
    return db.execute("SELECT * FROM usuarios WHERE nome = ?", (nome,)).fetchall()


def ping_ruim(host):
    return subprocess.run(f"ping -c 1 {host}", shell=True)


def ping_certo(host):
    return subprocess.run(["ping", "-c", "1", "--", host])
FIM
cat > regra.yml <<'FIM'
rules:
  - id: sql-com-fstring
    languages: [python]
    severity: ERROR
    message: SQL montado com f-string. Passe o valor separado, com "?".
    pattern: $DB.execute(f"...", ...)
FIM
semgrep scan --metrics=off --config regra.yml .
bandit -q -r . -ll -ii
```

A sua regra acusa só a `busca_ruim`; o Bandit acusa a `busca_ruim` e a `ping_ruim`. As versões
certas passam nos dois. A diferença entre elas é o caminho do dado: na ruim, o que o usuário digitou
vira **parte do comando**; na certa, viaja separado e nunca é interpretado.

| Quero | Comando |
|---|---|
| regras prontas da comunidade | `semgrep scan --config p/python --config p/security-audit` |
| falhar no CI quando achar algo | `--error` (sem ele, a saída é `0` mesmo com achados) |
| só o que mudou desde um commit | `--baseline-commit main` |

O código fica no seu PC; o `--metrics=off` desliga as estatísticas de uso. Neste exemplo, os pacotes
prontos acham o `shell=True` e **não** o SQL: não substituem a sua regra. Limpe com `rm -r ~/lab/codigo`.

## OSV-Scanner

Compara as versões que o projeto usa com o [OSV](https://osv.dev), um banco público de falhas. Envia
nomes e versões dos pacotes, não o seu código.

```sh
mkdir -p ~/lab/deps && cd ~/lab/deps
printf 'jinja2==3.1.2\niniconfig==2.1.0\n' > requirements.txt
osv-scanner scan source -r .
```

Só o `jinja2`, que é antigo, tem de aparecer. A coluna *FIXED VERSION* diz para onde ir: com várias
linhas, vale a **maior** delas, que corrige todas. Troque por essa versão, rode de novo e o resultado
é `No issues found`.

| Quero | Opção |
|---|---|
| relatório para abrir no navegador | `--format html --output-file relatorio.html` |
| trabalhar sem internet | `--offline-vulnerabilities --download-offline-databases` na primeira vez |

**Falha na biblioteca não é falha no seu programa.** Ela só atinge quem usa a parte com defeito.
Atualizar costuma custar menos que provar que você não usa; quando não der, veja
[Tratar um falso positivo](#tratar-um-falso-positivo).

## pip-audit

```sh
pip-audit -r requirements.txt        # um arquivo
pip-audit                            # o ambiente Python ativo
```

Vantagem sobre o OSV-Scanner: sem o `--no-deps`, ele resolve também as dependências das dependências,
e vê o que está instalado de verdade. A mesma falha pode sair repetida.

O `--fix` atualiza sozinho e **muda** o arquivo ou o ambiente: faça um commit antes e veja o que ele
faria com `--fix --dry-run`. O `--ignore-vuln PYSEC-2026-1471` pula uma falha já analisada.

> [!WARNING]
> Para descobrir as dependências, ele baixa os pacotes e pode executar a instalação deles. Não use em
> `requirements.txt` de projeto em que você não confia.

## Syft

Faz o inventário do que há numa imagem ou pasta. Essa lista é a *SBOM*: a relação de ingredientes.

```sh
syft scan python:3.13-slim                            # na tela
syft scan python:3.13-slim -o syft-json=slim.json     # guardado
syft scan dir:. -o cyclonedx-json=sbom.json           # o seu projeto, em formato padrão
```

Guarde uma por versão publicada: quando sair uma falha, um `grep` responde "usamos isso?".

## Grype

```sh
grype sbom:slim.json                 # usa o inventário: rápido
grype python:3.13-slim --only-fixed  # direto da imagem, só o que já tem correção
```

A primeira vez baixa o banco de falhas, que é grande. A ordem padrão é por **risco**, que junta
gravidade e chance real de uso (*EPSS*): leia de cima para baixo.

No CI, `--only-fixed --fail-on high` falha só pelo que é grave **e** tem conserto.

| Na coluna *FIXED IN* | Faça |
|---|---|
| uma versão | atualize a imagem base e gere de novo |
| `(won't fix)` | a distribuição decidiu não corrigir: em geral, risco baixo no uso comum |
| vazia | ainda sem correção: tire o pacote, se não usa |

### Menor vale mais que corrigido

Compare a imagem comum com a `slim` (baixa as duas, mais de 1 GB):

```sh
for i in 3.13 3.13-slim; do
  syft scan -q python:$i -o syft-json=/tmp/$i.json
  echo "$i: $(grype -q sbom:/tmp/$i.json | wc -l) linhas"
done
rm /tmp/3.13.json /tmp/3.13-slim.json
```

Em dezembro de 2026 deu 482 pacotes e uns 2600 alertas na comum, contra 95 e uns 230 na `slim`. Os
números mudam todo dia; a proporção, não. A comum traz compiladores que o programa pronto não usa:
compile numa etapa e copie só o resultado, como em [Docker](../servidores/03-docker.md).

## Checkov

```sh
checkov -d . --compact --quiet       # tudo o que ele reconhece na pasta; só o que falhou
checkov -f Dockerfile --compact      # um arquivo
```

O `--framework dockerfile` olha só um tipo de arquivo, e o `--skip-check CKV_DOCKER_2` desliga uma
regra em tudo.

Ele é rígido: cobra `HEALTHCHECK` até de script. Corrija `root`, porta aberta e segredo no arquivo.

## zizmor

```sh
zizmor --offline .                   # os workflows e as actions desta pasta
```

Sem o `--offline` e com um `GH_TOKEN`, ele faz também as checagens que consultam o GitHub. O
`--persona pedantic` mostra o que ele julgou menor; o `--fix` conserta e **muda** os arquivos.

O achado mais comum é `unpinned-uses`: `actions/checkout@v7` é uma etiqueta, que o dono pode apontar
para outro código. O hash do commit (`@3d3c42e…`) não muda.

## Receita: o robô que obedece a qualquer um

**Situação:** o seu repositório responde a cada issue nova. Qualquer pessoa pode abrir uma issue. O
que ela consegue mandar o robô fazer?

**Prepare** um fluxo com o problema, o mesmo corrigido e um Dockerfile descuidado:

```sh
mkdir -p ~/lab/ci/.github/workflows && cd ~/lab/ci
cat > .github/workflows/ruim.yml <<'FIM'
name: ruim
on:
  issues:
    types: [opened]
permissions: write-all
jobs:
  avisa:
    runs-on: ubuntu-latest
    steps:
      - run: |
          echo "Nova issue: ${{ github.event.issue.title }}"
FIM
sed -e 's/ruim/certo/; s/write-all/{}/' \
  -e 's/- run: |/- env:\n          TITULO: ${{ github.event.issue.title }}\n        run: |/' \
  -e 's/issue: \${{.*}}/issue: $TITULO/' .github/workflows/ruim.yml > .github/workflows/certo.yml
printf 'FROM python:latest\nCOPY . /app\nCMD ["python", "/app/app.py"]\n' > Dockerfile
```

**Rode:** `zizmor --offline .` e `checkov -d . --compact --quiet`

**Confira:** o zizmor acusa `template-injection` na linha 11 do `ruim.yml`. O Checkov acusa o mesmo
ponto, o `write-all` e, no Dockerfile, a falta de usuário e a etiqueta `latest`. O `certo.yml` não
aparece em nenhum dos dois.

**Explique:** o `${{ }}` é trocado pelo título **antes** de o shell ler a linha, então um título com
aspas e um comando vira comando. No `certo.yml` o título chega por variável de ambiente, e o shell o
trata como texto. As permissões completam: com `write-all` o estranho poderia alterar o
repositório; com `{}`, não. É a mesma falha da `busca_ruim`: dado que vira instrução.

**Limpe:** `rm -r ~/lab/ci`.

## Um CI que junta tudo

Salve como `.github/workflows/seguranca.yml` (mais em [GitHub Actions](../servidores/07-github-actions.md)). As
outras cinco ferramentas entram em [Um CI com tudo](09-laboratorio.md#caso-6-um-ci-com-tudo).

```yaml
name: seguranca
on:
  pull_request:
  schedule:
    - cron: "0 9 * * 1"
permissions:
  contents: read
jobs:
  conferir:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          persist-credentials: false
      - run: pipx run zizmor==1.33.1 --offline .
      - run: pipx run bandit==1.9.4 -r . -ll -ii
      - run: pipx run pip-audit==2.10.1 -r requirements.txt
```

O horário semanal pega falha nova em biblioteca velha. Ligue uma por vez: CI sempre vermelho é ignorado.

## Tratar um falso positivo

Ignore **uma** ocorrência, com o motivo escrito e, se der, com prazo:

| Ferramenta | Como |
|---|---|
| Bandit | `# nosec B602` no fim da linha |
| Semgrep | `# nosemgrep: sql-com-fstring` no fim da linha |
| zizmor | `run: \| # zizmor: ignore[template-injection]`: na linha do `run`, não dentro do bloco |
| Checkov | `# checkov:skip=CKV_DOCKER_2:motivo` numa linha do Dockerfile |
| OSV-Scanner | bloco `[[IgnoredVulns]]` no `osv-scanner.toml`: `id`, `reason`, `effectiveUntil = 2027-03-01` |

Pergunte: quem controla esse dado? Se a resposta inclui alguém de fora, não é falso positivo.

## Erros comuns

| Mensagem ou sintoma | Causa |
|---|---|
| zizmor: `no inputs collected` | não há workflow na pasta, ou o YAML está quebrado: veja o `WARN` acima |
| `mapping values are not allowed` num `run` | há `: ` no comando: use `run: \|` e a linha embaixo |
| Semgrep achou e o CI passou | faltou o `--error` |
| Grype acusa algo que o Debian já corrigiu | a versão não muda na correção: atualize o banco com `grype db update` |

## Pratique

- [ ] Rode o OSV-Scanner num projeto seu e atualize uma biblioteca
- [ ] Escreva uma regra do Semgrep que ache `subprocess.run(..., shell=True)`
- [ ] Corrija o Dockerfile da receita até o Checkov não acusar nada
- [ ] Passe o zizmor nos workflows deste repositório e explique cada achado

---

[← Análise de malware](06-analise-de-malware.md) · [Manual](../00-indice.md) · [Proteger segredos →](08-proteger-segredos.md)
