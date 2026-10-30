# Projetos: criar, rodar e testar

[← Índice](00-indice.md)

## O ciclo em quatro atalhos

| Atalho | Faz |
|---|---|
| `<leader>Tn` | cria o projeto a partir de um template |
| `<leader>rr` | roda (compila antes, se precisar) |
| `<leader>rt` | roda os testes do projeto (`<leader>rT`: só do arquivo atual) |
| `<leader>re` | abre os erros da última compilação; `]q`/`[q` andam entre eles |

`<leader>r` sozinho abre o **painel do projeto**: mostra que projeto é, os
argumentos, a entrada e o resultado da última execução, e uma letra por ação.

## Criar a partir de um template

1. `<leader>Tn` (ou `t` na tela inicial).
2. Escolha o template e a pasta onde criar.
3. O projeto já vem rodável: `<leader>rr`.

Alguns que rendem bem:

| Template | Para |
|---|---|
| `go/api-postgres` | API em Go com Postgres, migrations e Compose |
| `java/projeto-spring-postgres` | Spring completo: Postgres, Flyway, DTOs, testes |
| `node/api-express-prisma` | Express + Prisma + validação com zod |
| `fullstack/monorepo` | React + API + Postgres; `npm run dev` sobe os dois |
| `react/projeto-vite-react-ts` | front-end React com Vite |
| `html/site-basico` | site estático para o Live Server |
| `cpp/jogo-raylib` | jogo 2D em C++ |
| `rust/projeto-cli` | programa de linha de comando com testes |

Os templates de `servidor/` sobem inteiros com `docker compose up --build` e já
trazem `.env` com senha aleatória (lista completa no [README](../README.md#14-templates--leadert)).

**Seu próprio template:** organize um projeto do jeito que gosta e use
`<leader>Te` para exportar a pasta como template. Da próxima vez, é `<leader>Tn`.

## Rodar com argumentos e entrada

| Painel `<leader>r` + | Faz |
|---|---|
| `a` | argumentos do programa (ficam salvos por projeto) |
| `I` | arquivo que vira a entrada (`< arquivo`) a cada execução |
| `s` | tarefas do projeto: scripts npm, goals do Maven, alvos do make, artisan |
| `c` | um comando qualquer na raiz do projeto |
| `l` | repete o último (recompilando antes) |
| `f` | roda **só o arquivo atual**, mesmo dentro de um projeto |

## Testar

- `<leader>rt` roda os testes pelo próprio projeto (Maven, Gradle, npm, Go, Cargo, CMake…).
- Para ver teste a teste: `<leader>tt` (arquivo), `<leader>tr` (o mais próximo do
  cursor), `<leader>ts` (resumo com ✓/✗).
- Java: `<leader>jt` testa a classe, `<leader>jn` o método, `<leader>jp` alterna
  classe ↔ teste.

## Depurar

1. `<leader>db` marca um breakpoint na linha.
2. `<leader>dc` (ou `F5`) começa. Em C/C++ avulso, `<leader>rd` compila com `-g` e já abre o debugger.
3. Na pausa: o painel mostra variáveis e pilha; `<leader>dc` continua.

## Receita: API com banco do zero

1. `<leader>Tn` → `go/api-postgres` (ou `java/projeto-spring-postgres`) → crie em `~/projetos/loja`.
2. `<leader>rs` → escolha a tarefa que sobe o banco (`docker compose up`).
3. `<leader>rr` para subir a API.
4. `<leader>Ra` **gera um arquivo `.http` com todas as rotas** que achou no código.
5. No `.http`, ponha o cursor numa requisição e aperte `<CR>`: a resposta abre ao lado.
6. Mude o código, `<leader>rl` (repete), `<CR>` de novo no `.http`.

Daqui, o próximo passo natural é [publicar](06-publicar.md#receita-vps-do-zero-até-https).

## Ideias para mostrar

- Commite o `.http` junto com o projeto: quem clonar testa a API sem Postman.
- Um `README` com uma tabela "rota → o que faz → exemplo" (o `<leader>Ra` já
  te dá as rotas) deixa o repositório apresentável.
- `<leader>rt` verde + um print do `<leader>ts` vale como prova de que funciona.
