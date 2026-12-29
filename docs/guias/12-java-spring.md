# Java e Spring

[← Índice](00-indice.md)

> [!NOTE]
> **Você vai precisar:** `:DevCheck` grupo **Java / Spring Boot** (JDK, Maven, Gradle).
> O suporte a Java só liga com `java` instalado; os atalhos `<leader>j` só aparecem em arquivos `.java`.
> **No fim você sabe:** criar e rodar um projeto Maven/Gradle/Spring, gerar e
> reorganizar código com o jdtls, ver as rotas e os beans do Spring, testar classe e
> método, e resolver os erros mais comuns do Maven.

## Os atalhos

| Atalho | Faz |
|---|---|
| `<leader>jo` | organizar imports (tira os não usados, põe os que faltam) |
| `<leader>jv` | extrair variável (normal ou seleção) |
| `<leader>jc` | extrair constante |
| `<leader>jm` | extrair método (seleção) |
| `<leader>jg` | gerar código: getters/setters, construtor, `toString`, `equals`/`hashCode` |
| `<leader>jt` / `<leader>jn` | testar a classe / o método sob o cursor |
| `<leader>jp` | alternar classe ↔ teste |
| `<leader>jb` | compilar o workspace |
| `<leader>ju` | atualizar o projeto (depois de mudar `pom.xml`/`build.gradle`) |
| `<leader>jr` / `<leader>jW` | reiniciar o jdtls / limpar o cache do jdtls |
| `<leader>jB` / `<leader>je` | Spring: listar **beans** / **endpoints** (rotas) |

Também valem os atalhos gerais: `gd`, `gr`, `K`, `<leader>ca` (ações: importar,
criar o método que falta, implementar a interface), `<leader>cr` (renomear).

O **Spring Boot tools** completa e valida o `application.yml`/`.properties`:
digite `server.` e veja as opções, com a documentação de cada uma.

## Rodar e testar

| Atalho | Maven | Gradle |
|---|---|---|
| `<leader>rr` | `exec:java` (ou `spring-boot:run`) | `run` (ou `bootRun`) |
| `<leader>rt` | `mvn test` | `gradle test` |
| `<leader>rs` | lista os goals (`package`, `verify`, `dependency:tree`…) | lista as tarefas |
| `<leader>rm` | escolher a classe principal | — |

**Como o painel lida com Java:**
- **Compila antes, fora do terminal:** erros do `javac`/Kotlin vão para a lista de
  erros com arquivo e linha; só roda se compilar.
- **Classe principal:** sem `exec.mainClass` no `pom.xml`, o painel acha a classe
  com `main()` sozinho; se houver várias, pergunta uma vez e salva (`<leader>rm` troca).
- **Argumentos** (`<leader>ra`) viram `-Dexec.args` (Maven) ou `--args` (Gradle).
- **Entrada pelo teclado no Gradle** exige `standardInput = System.in` na tarefa `run` (o template já tem).
- **`.class` com erro:** o jdtls grava em `target/classes` classes "com erro dentro";
  o painel apaga essas antes de compilar, para o Maven não achar que está tudo em dia.
- **Windows:** usa `mvnw.cmd`/`gradlew.bat` do projeto (ou `mvn.cmd`), chamados pelo `cmd.exe`.

**Arquivo sozinho:** um `Ola.java` fora de projeto roda com `<leader>rr` (`java Ola.java`, sem compilar antes).

## Os templates de Java

| Template | O que vem |
|---|---|
| `java/projeto-maven` / `java/projeto-gradle` | Java 21 + JUnit 5 |
| `java/projeto-spring-boot` | Spring Boot 3 + JPA + H2 (banco em memória) + testes |
| `java/projeto-spring-postgres` | Postgres + Flyway + DTOs + erros RFC 9457 + Actuator + Compose + Testcontainers |
| `servidor/spring-api` | Spring Boot 4.1 (Java 25) pronto para `docker compose up`; você escolhe o banco |

Templates de arquivo (`<leader>Ta` num arquivo novo): **Classe, Controller, Entity,
Repository, Service**. Snippets: `restcontroller`, `dto` (record com validação),
`test`, `testclass`, `webmvctest`.

## Receita: uma API Spring do zero ao teste

1. `<leader>Tn` → `java/projeto-spring-postgres` → `~/projetos/tarefas`.
2. `<leader>rs` → `docker compose up -d` (sobe o Postgres).
3. `<leader>rr`: compila e sobe (`spring-boot:run`). O Flyway cria as tabelas.
4. `<leader>je`: a lista de rotas; `<CR>` numa leva ao método.
5. `<leader>Ra` gera o `http/api.http`; `<CR>` numa requisição `POST` cria uma tarefa.
6. Abra o controller e `<leader>jp`: vai para a classe de teste dele.
7. Com o cursor num método de teste, `<leader>jn` roda só aquele; `<leader>jt` roda todos da classe.

## Receita: gerar e reorganizar código

1. Crie uma classe `Produto` com os campos e um método de desconto:

   ```java
   public class Produto {
     private String nome;
     private double preco;

     public double precoPromocional() {
       double comDesconto = preco * 0.9; // 0.9 é o número mágico do passo 4
       return comDesconto < 1 ? 1 : comDesconto;
     }
   }
   ```

2. Cursor na classe, `<leader>jg` → construtor com todos os campos; de novo →
   getters e setters; de novo → `toString`.
3. Selecione o corpo do `precoPromocional` e `<leader>jm` → `calcularDesconto`
   (vira um método à parte, chamado no lugar).
4. O número mágico `0.9`: cursor nele, `<leader>jc` → `FATOR_DESCONTO` (vira uma
   constante `static final`).
5. `<leader>jo` limpa os imports não usados.

## Receita: nova tabela com Flyway

1. Crie `src/main/resources/db/migration/V2__cria_produto.sql`:

```sql
CREATE TABLE produto (
  id BIGSERIAL PRIMARY KEY,
  nome TEXT NOT NULL,
  preco NUMERIC(10, 2) NOT NULL CHECK (preco >= 0)
);
```

2. A `@Entity` `Produto` com os mesmos campos (`<leader>Ta` → Entity ajuda).
3. `<leader>rr`: o Flyway aplica o `V2` ao subir. Nunca edite um `V1` já aplicado: crie um `V3`.
4. `<leader>Dd` → o banco: a tabela nova está lá ([Bancos de dados](10-bancos-de-dados.md)).

## Problemas comuns

| Sintoma | O que fazer |
|---|---|
| `<leader>j` não aparece | só em arquivos `.java`, e com `java` instalado (reabra o Neovim depois de instalar o JDK) |
| "Source option 5 is no longer supported" | o `pom.xml` não fixa o `maven-compiler-plugin` e o Maven 3.8 usa um antigo. Acrescente o plugin na versão 3.13.0 (os templates já trazem) |
| "Unresolved compilation problem" ao rodar | `.class` com erro do jdtls em `target/classes`. Pelo painel isso é limpo sozinho; se rodou por fora, `mvn clean compile` |
| "The parameters 'mainClass' … are missing" | rodou por fora do painel: use `<leader>rr` (acha a classe sozinho) ou defina `exec.mainClass` no `pom.xml` |
| Mudou o `pom.xml` e as classes novas "não existem" | `<leader>ju` (atualiza o projeto) |
| O jdtls ficou lento ou com erros fantasmas | `<leader>jr` (reinicia); se não resolver, `<leader>jW` (limpa o cache) |
| Testcontainers falha | o Docker precisa estar rodando |

## Ideias para mostrar

- API Spring publicada com HTTPS ([Ideias de projetos](09-ideias-de-projetos.md#api-com-banco-publicada-com-https)).
- Testes de integração com Testcontainers passando: mostra que você testa com banco de verdade.
- Um `README` com a lista do `<leader>je` (rotas) e o `.http` de exemplo.

## Pratique

- [ ] Crie o `java/projeto-spring-boot`, rode e liste as rotas com `<leader>je`
- [ ] Escreva um teste que falha, rode só ele com `<leader>jn` e corrija
- [ ] Extraia um método com `<leader>jm` e uma variável com `<leader>jv`
- [ ] No `projeto-spring-postgres`, crie a migration `V2` e veja a tabela em `<leader>Dd`

> [!TIP]
> **A fundo, no manual:** [Maven, Gradle e JVM](../manual/java/01-maven-e-gradle.md) · [Depurador](../manual/codigo/01-depurador.md)

---

[← Anterior: Placas](11-placas.md) · [Índice](00-indice.md) · [Próximo: Docker e Kubernetes →](13-docker-e-kubernetes.md)
