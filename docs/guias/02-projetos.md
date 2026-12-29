# Projetos: criar, rodar e testar

[← Índice](00-indice.md)

> [!NOTE]
> **Você vai precisar:** o compilador/runtime da linguagem (`:DevCheck` mostra e instala).
> **No fim você sabe:** criar um projeto pronto para rodar, rodar com argumentos e
> arquivo de entrada, ler os erros de compilação, testar, depurar e refatorar.

## O ciclo em quatro atalhos

| Atalho | Faz |
|---|---|
| `<leader>Tn` | cria o projeto a partir de um template |
| `<leader>rr` | roda (compila antes, se precisar) |
| `<leader>rt` | roda os testes do projeto (`<leader>rT`: só do arquivo atual) |
| `<leader>re` | abre os erros da última compilação; `]q`/`[q` andam entre eles |

`<leader>r` sozinho abre o **painel do projeto** (também `:Projeto`): mostra que
projeto é, a pasta, a classe ou o alvo, os argumentos, a entrada e o resultado da
última execução, e uma letra por ação.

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
| `ia/classificador-sklearn` | do CSV ao modelo treinado, com métricas |

Os templates de `servidor/` sobem inteiros com `docker compose up --build` e já
trazem `.env` com senha aleatória. A lista completa (mais de 60), como escrever o
seu e os snippets estão em [Templates e snippets](14-templates-e-snippets.md).

**Seu próprio template:** organize um projeto do jeito que gosta e use
`<leader>Te` para exportar a pasta como template. Da próxima vez, é `<leader>Tn`.

## O painel do projeto, letra por letra

`<leader>r` + a letra (ou abra o painel e aperte só a letra):

| Letra | Faz |
|---|---|
| `r` | executar (projeto ou arquivo) |
| `b` | só compilar (erros vão para a lista de erros) |
| `t` / `T` | testar o projeto / só o arquivo ou a classe atual |
| `f` | executar **só este arquivo**, mesmo dentro de um projeto |
| `i` | executar com arquivo de entrada (C/C++ avulso) |
| `x` / `X` | executar com **sanitizers** / com ThreadSanitizer (C/C++) |
| `d` | depurar este arquivo (C/C++) |
| `P` | perfil de compilação do C/C++ avulso (Padrão, Release, Pequeno, Análise) |
| `A` | ver o assembly gerado |
| `s` | tarefas do projeto: scripts npm, goals do Maven/Gradle, alvos do make, artisan, go |
| `c` | digitar um comando qualquer (roda na raiz do projeto) |
| `l` | repetir o último (C/C++, CMake, Maven, Gradle e Go recompilam antes) |
| `a` | **argumentos** do programa (ficam salvos por projeto) |
| `I` | **arquivo de entrada** (`< arquivo`, salvo por projeto) |
| `e` | abrir os erros da última compilação |
| `m` | Maven: escolher a classe principal |
| `o` `B` `k` `p` `g` `D` | CMake: alvo, tipo de build, kit, preset, configurar, depurar o alvo |

**Projetos reconhecidos:** CMake, Maven, Gradle, Laravel, Go, Rust (Cargo), Zig,
Julia (`Project.toml`), Node (npm/pnpm/yarn), PlatformIO, Terraform, Docker Compose
e Make. Os templates de Python e Assembly trazem um `Makefile`: `<leader>rr` =
`make run` e `<leader>rt` = `make test`.

**Arquivo sozinho (sem projeto):** C, C++ (`g++ -std=c++20`), Java (`java Arquivo.java`),
Python, JavaScript, TypeScript, Go, PHP, Shell, Lua, Julia, R (`Rscript`), Rust
(`rustc`), Zig (`zig run`) e Assembly (NASM, Linux x86-64). Basta abrir o arquivo
e `<leader>rr`.

## Compilar e rodar são dois passos

C/C++, CMake, Maven, Gradle e Go compilam **fora do terminal**:

- **Deu erro:** a lista de erros abre com arquivo e linha, e nada roda. `]q`/`[q`
  pulam de erro em erro; `<leader>re` reabre a lista depois.
- **Compilou:** abre **um** terminal embaixo (o anterior é fechado) só com o programa.
  - **Programa de console** (lê do teclado): o terminal fica com o teclado enquanto
    ele roda; ao terminar, o foco volta para o código. Para sair antes: `Esc` `Esc`.
  - **Programa com janela** (raylib, SDL, OpenGL, Qt…): o teclado fica no código desde
    o início, então dá para mudar o código com o jogo aberto.

## Rodar com argumentos e entrada

| Painel `<leader>r` + | Faz | Exemplo |
|---|---|---|
| `a` | argumentos do programa (ficam salvos por projeto) | `--verbose dados.csv` |
| `I` | arquivo que vira a entrada (`< arquivo`) a cada execução | `casos/teste1.in` |
| `s` | tarefas do projeto | `npm run lint`, `mvn package` |
| `c` | um comando qualquer na raiz do projeto | `ls build/` |
| `l` | repete a última execução (recompilando antes), a mesma de `<leader>rl` | |
| `f` | roda **só o arquivo atual**, mesmo dentro de um projeto | um `teste.py` solto |

**Entrada de programas, as duas formas:**
- `I` vale para **qualquer projeto**: escolhe um `*.in`/`*.txt` que entra toda vez. "Nenhuma" volta para o teclado.
- `i` é para **C/C++ avulso**: procura `<nome>.in`, `<nome>.txt`, `input.txt`,
  `in.txt` ou `entrada.txt` na pasta; se não achar, cria `input.txt` e abre ao lado.

Exemplo com argumentos: um programa que soma os números passados.

```python
# soma.py
import sys
print(sum(int(x) for x in sys.argv[1:]))
```

`<leader>ra` → `1 2 3` → `<leader>rr`: sai `6`. Os argumentos ficam lembrados.

## Testar

- `<leader>rt` roda os testes pelo próprio projeto (Maven, Gradle, npm, Go, Cargo,
  CTest, PlatformIO, `make test`…).
- Para ver teste a teste: `<leader>tt` (arquivo), `<leader>tr` (o mais próximo do
  cursor), `<leader>ts` (resumo com ✓/✗). Reconhece GoogleTest, JUnit, Jest/Vitest,
  pytest, Go e Rust.
- Java: `<leader>jt` testa a classe, `<leader>jn` o método, `<leader>jp` alterna
  classe ↔ teste ([Java e Spring](12-java-spring.md)).

## Depurar

1. `<leader>db` marca um breakpoint na linha (aparece um ponto vermelho).
2. `<leader>dc` começa. Em C/C++ avulso, `<leader>rd` compila com `-g` e já abre o debugger.
3. Na pausa, o painel mostra variáveis, pilha e breakpoints:

| Atalho | Faz |
|---|---|
| `<leader>dc` | continuar até o próximo breakpoint |
| `<leader>dO` / `<leader>di` / `<leader>do` | próxima linha (passa por cima das chamadas) / entrar na função / sair da função |
| `<leader>dw` | valor da expressão sob o cursor |
| `<leader>dt` | encerrar |

Em CMake: `<leader>md` depura o alvo; em web: `<leader>dc` abre o navegador parando nos
breakpoints ([Web e APIs](05-web-e-apis.md#debug-no-navegador)).

## Refatorar e print-debug

`<leader>cx` reúne refatorações que funcionam em C/C++, Go, JS/TS, Java, PHP, Lua,
Python… Os atalhos são **operadores**:
- no modo **visual** (selecione com `V`), agem sobre a seleção;
- no modo **normal**, esperam um movimento: `<leader>cxf` + `ip` = extrair o parágrafo.

| Atalho | Faz |
|---|---|
| `<leader>cxf` / `<leader>cxF` | extrair função / extrair para outro arquivo |
| `<leader>cxv` | extrair variável |
| `<leader>cxi` / `<leader>cxI` | trocar a variável pelo valor (inline) / trocar a chamada pelo corpo da função |
| `<leader>cxs` | escolher a refatoração numa lista |
| `<leader>cxp` | **print debug** da variável sob o cursor (ou das selecionadas) |
| `<leader>cxe` | print da expressão (linha ou seleção) |
| `<leader>cxl` | print de localização ("passou aqui") |
| `<leader>cxc` | **remover todos os prints de debug** do arquivo |

**Exemplo: extrair função.** Antes:

```js
const total = itens.reduce((s, i) => s + i.preco * i.qtd, 0);
const comDesconto = total > 100 ? total * 0.9 : total;
```

Selecione as duas linhas (`V` + `j`), `<leader>cxf`, digite `calcularTotal`: as
linhas viram uma função nova e, no lugar, fica a chamada.

**Exemplo: caçar um valor errado sem debugger.** Cursor em `total`, `<leader>cxp`:
entra um `console.log("total:", total)` com marcação. Rode, ache o problema e
`<leader>cxc` apaga todos os prints de uma vez.

Em Java, prefira os do jdtls (`<leader>jv`, `<leader>jc`, `<leader>jm`); o print-debug não existe para Java.

## Receita: API com banco do zero

1. `<leader>Tn` → `go/api-postgres` (ou `java/projeto-spring-postgres`) → crie em `~/projetos/loja`.
2. `<leader>rs` → escolha a tarefa que sobe o banco (`docker compose up`).
3. `<leader>rr` para subir a API.
4. `<leader>Ra` **gera um arquivo `.http` com todas as rotas** que achou no código.
5. No `.http`, ponha o cursor numa requisição e aperte `<CR>`: a resposta abre ao lado.
6. Mude o código, `<leader>rl` (repete), `<CR>` de novo no `.http`.
7. `<leader>Dd` → `compose · db` abre o banco: veja as linhas que o `.http` criou.
   Tabelas novas, `.env` e SQL: [Bancos de dados](10-bancos-de-dados.md).

Daqui, o próximo passo natural é [publicar](06-publicar.md#receita-vps-do-zero-até-https).

## Receita: programa de console com casos de teste

1. Crie `contador.py` que lê da entrada e conta linhas e palavras:

   ```python
   # contador.py — lê tudo da entrada padrão e conta
   import sys
   texto = sys.stdin.read()
   linhas = texto.count("\n") + (1 if texto and not texto.endswith("\n") else 0)
   palavras = len(texto.split())
   print(f"{linhas} linhas, {palavras} palavras")
   ```

2. Crie a pasta `casos/` com entradas e as saídas esperadas:

   ```text
   casos/vazio.in        (arquivo vazio)        casos/vazio.out      → "0 linhas, 0 palavras"
   casos/uma-linha.in    "ola mundo"            casos/uma-linha.out  → "1 linhas, 2 palavras"
   ```

3. `<leader>rI` → `casos/uma-linha.in` → `<leader>rr`: sai `1 linhas, 2 palavras`.
   Troque o arquivo com `<leader>rI` e repita, sem redigitar nada.
4. Para conferir de uma vez contra a saída esperada: `<leader>rc` →
   `python3 contador.py < casos/uma-linha.in | diff - casos/uma-linha.out` (sem
   diferença = passou; o `diff` não imprime nada).

## Problemas comuns

| Sintoma | O que fazer |
|---|---|
| `<leader>rr` roda o arquivo, não o projeto | o painel não achou a raiz: confira se existe `CMakeLists.txt`, `pom.xml`, `package.json`… acima do arquivo |
| Atalhos param depois de rodar | o programa ainda espera entrada: `Esc` `Esc` |
| Erro "comando não encontrado" | `:DevCheck` instala o compilador/runtime |
| Mais problemas | [Quando algo dá errado](17-quando-algo-da-errado.md) |

## Ideias para mostrar

- Commite o `.http` junto com o projeto: quem clonar testa a API sem Postman.
- Um `README` com uma tabela "rota → o que faz → exemplo" (o `<leader>Ra` já
  te dá as rotas) deixa o repositório apresentável.
- `<leader>rt` verde + um print do `<leader>ts` vale como prova de que funciona.
- A pasta `casos/` com entradas e saídas esperadas mostra que você testa casos de borda.

## Pratique

- [ ] Crie um projeto com `<leader>Tn`, rode com `<leader>rr` e teste com `<leader>rt`
- [ ] Apague um `;` ou um `)`, rode e chegue ao erro com `<leader>re` e `]q`
- [ ] Pare num laço com `<leader>db` e `<leader>dc`, e leia o valor de uma variável com `<leader>dw`
- [ ] Extraia uma função com `<leader>cxf` e rode os testes: continuam passando?
- [ ] Ponha um print com `<leader>cxp` e tire todos com `<leader>cxc`

> [!TIP]
> **A fundo, no manual:** [Depurador](../manual/codigo/01-depurador.md) · [Git](../manual/editor/04-git.md) · [Python](../manual/codigo/04-python.md) · [Go e Rust](../manual/codigo/05-go-e-rust.md)

---

[← Anterior: Primeiros passos](01-primeiros-passos.md) · [Índice](00-indice.md) · [Próximo: C e C++ →](03-cpp.md)
