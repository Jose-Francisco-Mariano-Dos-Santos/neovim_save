# GitHub Actions

[← Manual](../00-indice.md) · Guia: [Personalizar](../../guias/16-personalizar-e-por-dentro.md#testes-e-ci)

> [!NOTE]
> A cada push, o GitHub abre uma máquina limpa e roda o que você mandar. É a prova de
> que o projeto funciona fora do seu PC. No editor, o **actionlint** aponta os erros.

## Um CI completo

`.github/workflows/ci.yml`:

```yaml
name: ci
on:
  push: { branches: [main] }
  pull_request:

permissions:
  contents: read

concurrency:
  group: ci-${{ github.ref }}
  cancel-in-progress: true

jobs:
  testes:
    runs-on: ubuntu-latest
    timeout-minutes: 10
    services:
      db:
        image: postgres:16
        env: { POSTGRES_PASSWORD: teste }
        ports: ["5432:5432"]
        options: --health-cmd pg_isready --health-interval 5s --health-retries 10
    steps:
      - uses: actions/checkout@v7
      - uses: actions/setup-node@v6
        with: { node-version: 22, cache: npm }
      - run: npm ci
      - run: npm test
        env:
          DATABASE_URL: postgres://postgres:teste@localhost:5432/postgres
```

| Linha | Evita |
|---|---|
| `permissions` mínimas | um passo invadido escrever no repositório |
| `concurrency` | três pushes seguidos rodarem três vezes |
| `timeout-minutes` | um teste travado gastar até 6 horas |
| `cache: npm` | baixar tudo de novo |

## Peças úteis

**Várias versões e sistemas:**

```yaml
strategy:
  fail-fast: false
  matrix:
    os: [ubuntu-latest, windows-latest, macos-latest]
    node: [20, 22]
runs-on: ${{ matrix.os }}
```

| Quero | Escreva |
|---|---|
| rodar à mão | `on: workflow_dispatch` |
| todo dia às 6h (UTC) | `on: { schedule: [{ cron: "0 6 * * *" }] }` |
| só quando muda uma pasta | `on: { push: { paths: ["api/**"] } }` |
| um job depois do outro | `needs: testes` |
| só na main | `if: github.ref == 'refs/heads/main'` |
| rodar mesmo com falha antes | `if: always()` |
| guardar um arquivo | `actions/upload-artifact` |
| passar valor adiante | `echo "versao=1.2" >> "$GITHUB_OUTPUT"` |

## Segredos

Em *Settings → Secrets and variables → Actions*. No arquivo: `${{ secrets.NOME }}`.

> [!WARNING]
> Nunca ponha texto de fora direto no `run`: `run: echo ${{ github.event.issue.title }}`
> deixa quem abriu a issue **executar comandos**. Passe por `env:` e use `"$TITULO"`.
> E não use `pull_request_target` para rodar código de um PR de desconhecido.

Uma action de terceiros roda com as suas permissões: prefira as oficiais, ou fixe pelo
hash do commit no lugar da tag.

## Falhou lá e passa aqui

- [ ] Leia o **primeiro** erro do log, não o último
- [ ] Algo que só existe no seu PC? (arquivo fora do git, programa instalado, `.env`)
- [ ] Maiúsculas no nome de um arquivo: Linux diferencia, macOS e Windows em geral não
- [ ] Fuso horário e idioma: lá é UTC e inglês
- [ ] Teste que depende da ordem ou do tempo: rode aqui 20 vezes
- [ ] *Re-run jobs → Enable debug logging* mostra mais

## Pratique

- [ ] Crie o CI de um projeto seu
- [ ] Quebre um teste num ramo e veja o PR ficar vermelho
- [ ] Rode em dois sistemas com `matrix`

---

[← Caddy e HTTPS](06-caddy-e-https.md) · [Manual](../00-indice.md) · [Diagnóstico →](../rede/01-diagnostico.md)
