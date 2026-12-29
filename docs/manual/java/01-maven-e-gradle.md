# Maven, Gradle e a JVM

[← Manual](../00-indice.md) · Guia: [Java e Spring](../../guias/12-java-spring.md)

> [!NOTE]
> `<leader>rr` e `<leader>rt` rodam e testam; `<leader>rs` lista as tarefas. Aqui:
> dependências em conflito, testes escolhidos e o que fazer quando a JVM trava.

## Maven

As fases rodam **em ordem**: `validate → compile → test → package → verify → install → deploy`.
Pedir uma roda todas as anteriores.

| Comando | Faz |
|---|---|
| `./mvnw -q package -DskipTests` | gera o `.jar`, sem testes |
| `./mvnw test -Dtest=PedidoTest#soma` | um método (`-Dtest='Pedido*'` vários) |
| `./mvnw verify` | inclui os testes de integração (`*IT`), se o projeto usa o plugin Failsafe |
| `./mvnw dependency:tree -Dincludes=com.fasterxml.jackson.core` | **de onde vem** uma biblioteca |
| `./mvnw dependency:analyze` | usadas sem declarar, declaradas sem usar |
| `./mvnw versions:display-dependency-updates` | versões novas |
| `./mvnw -pl api -am package` | só o módulo `api` e o que ele precisa |
| `./mvnw help:effective-pom` | o `pom.xml` final, com tudo herdado |
| `./mvnw -T 1C package` | em paralelo, uma thread por núcleo |
| `./mvnw -o package` | sem internet · `-U` força atualizar |

**Conflito de versões:** no Maven vence a **mais próxima** da raiz, não a mais nova.

```xml
<dependencyManagement>
  <dependencies>
    <dependency>
      <groupId>com.fasterxml.jackson</groupId>
      <artifactId>jackson-bom</artifactId>
      <version>2.18.2</version>
      <type>pom</type>
      <scope>import</scope>
    </dependency>
  </dependencies>
</dependencyManagement>
```

| Escopo | Existe em |
|---|---|
| `compile` (padrão) | tudo |
| `provided` | compilação (o servidor fornece) |
| `runtime` | execução (driver de banco) |
| `test` | testes |

## Gradle

| Comando | Faz |
|---|---|
| `./gradlew tasks` | o que dá para rodar |
| `./gradlew test --tests '*PedidoTest.soma'` | um teste · `--rerun` ignora o cache |
| `./gradlew build -x test` | pula uma tarefa |
| `./gradlew dependencies --configuration runtimeClasspath` | árvore |
| `./gradlew dependencyInsight --dependency jackson-core` | **por que** esta versão |
| `./gradlew build --dry-run` | só a ordem |
| `./gradlew -t test` | roda de novo quando algo muda |
| `./gradlew build --scan` | relatório na web (envia dados do build para a Gradle) |
| `./gradlew --stop` | encerra os processos de fundo |

No Gradle vence a versão **mais nova**.

| Declaração | Significa |
|---|---|
| `implementation` | uso interno, não vaza para quem depende de mim |
| `api` | vaza (só em `java-library`) |
| `compileOnly` / `runtimeOnly` | só compilar / só rodar |
| `annotationProcessor` | Lombok, MapStruct |

> [!TIP]
> Use sempre `./mvnw` e `./gradlew`: eles baixam a versão certa. Um projeto sem eles
> depende do que cada pessoa tem instalado.

## Erros de dependência

| Erro | Causa |
|---|---|
| `NoSuchMethodError` · `NoClassDefFoundError` | compilou com uma versão, rodou com outra: veja a árvore |
| `ClassNotFoundException` do driver | falta a dependência `runtime` |
| `UnsupportedClassVersionError … 65.0` | compilado para um Java mais novo (61 = 17, 65 = 21, 69 = 25) |
| `package does not exist` só no editor | `<leader>ju` |

## JVM com problema

`jps -l` lista os processos Java. Depois, com o número:

| Comando | Mostra |
|---|---|
| `jcmd PID Thread.print` | o que cada thread faz: use em **travamento** |
| `jcmd PID GC.class_histogram` | que classes ocupam a memória |
| `jcmd PID GC.heap_dump /tmp/h.hprof` | cópia da memória (abra no Eclipse MAT ou VisualVM) |
| `jcmd PID VM.flags` | opções em uso |
| `jcmd PID JFR.start duration=60s filename=/tmp/r.jfr` | grava 1 minuto (abra no JDK Mission Control) |

| Opção | Faz |
|---|---|
| `-Xmx512m` | memória máxima |
| `-XX:MaxRAMPercentage=75` | melhor em container: segue o limite dele |
| `-XX:+HeapDumpOnOutOfMemoryError` | grava a memória quando faltar |
| `-agentlib:jdwp=transport=dt_socket,server=y,suspend=n,address=127.0.0.1:5005` | aceita depurador |

Travou? Tire **três** `Thread.print` com 5 segundos entre eles: a thread parada no
mesmo lugar nas três é a suspeita.

## Spring Boot

| Quero | Faça |
|---|---|
| por que este bean foi criado, ou não? | rode com `--debug`: relatório de autoconfiguração |
| ver o SQL | `logging.level.org.hibernate.SQL=debug` |
| outro perfil | `--spring.profiles.active=dev` |
| mudar por variável de ambiente | `server.port` vira `SERVER_PORT` |
| teste rápido só do controller | `@WebMvcTest` no lugar de `@SpringBootTest` |
| endpoints de saúde e métricas | Actuator: exponha só `health` para fora |

> [!WARNING]
> Dezenas de `select` iguais ao listar? É o problema **N+1**: um por item. Resolva com
> `join fetch` na consulta ou `@EntityGraph`.

## Pratique

- [ ] Descubra de onde vem uma dependência que você não declarou
- [ ] Rode um único método de teste
- [ ] Tire um `Thread.print` de um programa seu parado

---

[← PlatformIO](../placas/01-platformio.md) · [Manual](../00-indice.md) · [Claude Code →](../ia/01-claude-code.md)
