# Bancos de dados: criar, ligar ao projeto e mexer nos dados

[← Índice](00-indice.md)

> [!NOTE]
> **Você vai precisar:** Docker para subir bancos locais; as telas e os clientes de
> cada banco vêm do `:DevCheck` (grupo Back-end). SQLite não precisa de nada.
> **No fim você sabe:** criar um banco para o projeto, ligar a app a ele pelo `.env`,
> criar e mudar tabelas do jeito certo para cada framework, rodar SQL de um arquivo
> e mexer nos dados numa tela tipo planilha, inclusive no banco do servidor.

Tudo de banco fica em `<leader>D`. A config acha sozinha os bancos do projeto
(no `.env`, no `compose.yaml` e nos arquivos `.sqlite`) e abre cada um na tela
certa para o tipo dele:

| Banco | Tela que abre | O que dá para fazer nela |
|---|---|---|
| PostgreSQL, MySQL/MariaDB, SQLite, SQL Server | **lazysql** | ver tabelas, filtrar, editar células e linhas como planilha, SQL |
| Oracle | **dblab** | esquemas e tabelas na árvore, editor de SQL estilo Vim (editar = `UPDATE`/`INSERT`) |
| MongoDB | **vi-mongo** | coleções, filtros, editar documentos (abre no Neovim) |
| Redis | **iredis** | comandos com autocompletar e ajuda de cada comando |
| Cassandra | `cqlsh` | terminal do próprio banco (não existe tela boa para ele) |

As telas são instaladas pelo `:DevCheck` (grupo Back-end), assim como os clientes
de cada banco (`psql`, `mysql`, `sqlplus`…).

## Os atalhos

| Atalho | O que faz |
|---|---|
| `<leader>Dd` | **bancos do projeto**: lista as conexões e abre o menu de cada uma |
| `<leader>Dr` | roda o arquivo atual (ou as linhas selecionadas) no banco. Se o banco não é deste PC (servidor, túnel), pergunta antes |
| `<leader>DR` | o mesmo, mas escolhendo de novo em qual conexão |
| `<leader>Dn` | nova conexão colando uma URL (`postgres://…`, `mysql://…`, `arquivo.db`) |
| `<leader>Dl` | o lazysql sozinho, com as conexões que ele mesmo guarda |

O menu de uma conexão (`<leader>Dd` → escolha) tem:

| Opção | Para quê |
|---|---|
| Abrir no lazysql / dblab / vi-mongo / iredis | a tela do banco |
| Abrir no `psql` / `sqlplus` / `mongosh`… | o terminal do próprio banco |
| Rodar `arquivo.sql` nesta conexão | igual ao `<leader>Dr`, e passa a ser a conexão padrão dele |
| Copiar a URL | para colar num `.env` ou noutra ferramenta (tem a senha: cuidado onde cola) |

> [!NOTE]
> Na lista, cada conexão diz de onde veio: `[.env]`, `[compose]`, `[sqlite]`,
> `[stack]` (servidor) ou `[sessão]` (colada). Senha nenhuma é gravada pela config:
> as coladas e as do servidor somem quando o Neovim fecha.

## 1. Criar um banco para o projeto

O jeito mais curto é criar o projeto já com banco, por um template:

1. `<leader>Tn` → escolha um template com banco:

   | Template | Banco | Como as tabelas são criadas |
   |---|---|---|
   | `servidor/python-api`, `servidor/go-api`, `servidor/spring-api`, `servidor/node-api-redis`… | você escolhe na criação (Postgres, MySQL, MongoDB, Oracle, SQL Server, Cassandra…) | a app cria sozinha ao subir |
   | `java/projeto-spring-postgres` | PostgreSQL | **Flyway**: `src/main/resources/db/migration/V1__cria_tarefa.sql` |
   | `go/api-postgres` | PostgreSQL | **migrations embutidas**: `migrations/001_cria_tarefa.sql`, aplicadas ao iniciar |
   | `node/api-express-prisma` | PostgreSQL | **Prisma**: `npm run db:migrate` |
   | `servidor/django`, `servidor/laravel` | o escolhido | migrations do framework, aplicadas ao subir |

2. O template gera um `compose.yaml` com o serviço `db` e um `.env` com uma senha aleatória.
3. Suba o banco: `<leader>rs` (tarefas) → `docker compose up -d`.
4. `<leader>Dd`: o banco já aparece como `compose · db`.

**Sem template?** Basta um `compose.yaml` com a imagem do banco (`postgres`, `mysql`,
`mariadb`, `mongo`, `redis`, `gvenzl/oracle-free`, `mssql`, `cassandra`). A config
lê usuário, senha e nome do banco do `environment:` do serviço (e do `.env`). Para
SQLite nem precisa disso: um arquivo `.db`/`.sqlite`/`.sqlite3` na pasta já aparece.

## 2. Ligar o projeto ao banco

A app acha o banco por uma variável no `.env`, quase sempre `DATABASE_URL`:

```sh
# .env (fora do git)
DB_PASSWORD=troque-isto
# a app roda NO Docker: o host é o nome do serviço (db)
DATABASE_URL=postgresql://app:${DB_PASSWORD}@db:5432/app
# a app roda FORA do Docker (<leader>rr): o host é 127.0.0.1 e a porta precisa estar publicada
# DATABASE_URL=postgresql://app:${DB_PASSWORD}@127.0.0.1:5432/app
```

| Situação | O que fazer |
|---|---|
| App e banco no mesmo `compose.yaml` | host = nome do serviço (`db`); nada de `ports:` no banco (fica fechado) |
| App rodando no PC, banco no Docker | publique só para este PC: `ports: ["127.0.0.1:5432:5432"]` |
| Dois projetos usando o mesmo banco | publique a porta como acima e aponte o `DATABASE_URL` dos dois para `127.0.0.1:5432` (cada um com seu banco: `/loja`, `/blog`) |
| Banco de um servidor | `<leader>kx` → **Abrir um banco no editor** (veja o [item 5](#5-banco-que-está-num-servidor)) |

O `<leader>Dd` entende `DATABASE_URL`, qualquer `*_URL` de banco (`REDIS_URL`,
`MONGO_URL`…), o `DB_*` do Laravel e o `SPRING_DATASOURCE_*` do Spring.

**Banco sem porta publicada também abre.** Quando o banco só existe dentro do
Docker, a tela entra por uma ponte (um container `alpine/socat` ligado só em
`127.0.0.1`, fechado quando o Neovim sai), e o cliente e o `<leader>Dr` rodam
dentro do próprio container (`docker exec`). Nada a instalar no PC para isso. O
container é achado pelos rótulos do Compose, então funciona até sem o plugin `docker compose`.

**Formato das URLs, por banco** (para o `.env` ou o `<leader>Dn`):

| Banco | URL |
|---|---|
| PostgreSQL | `postgresql://usuario:senha@127.0.0.1:5432/banco` |
| MySQL / MariaDB | `mysql://usuario:senha@127.0.0.1:3306/banco` |
| SQL Server | `sqlserver://usuario:senha@127.0.0.1:1433?database=banco` |
| Oracle | `oracle://usuario:senha@127.0.0.1:1521/FREEPDB1` |
| MongoDB | `mongodb://usuario:senha@127.0.0.1:27017/banco?authSource=admin` |
| Redis | `redis://:senha@127.0.0.1:6379/0` |
| SQLite | o caminho do arquivo: `dados/app.db` |

Senha com `@`, `:` ou `/` precisa ser codificada na URL (`@` → `%40`).

## 3. Criar a estrutura (tabelas) do banco

Depende de quem manda no esquema:

| O projeto usa | Para criar ou mudar uma tabela |
|---|---|
| Flyway (Spring) | novo arquivo `V2__descricao.sql` em `db/migration/`; roda ao subir a app |
| migrations embutidas (Go) | novo `migrations/002_descricao.sql`; roda ao subir |
| Prisma | mude `prisma/schema.prisma` e rode `npm run db:migrate` (`<leader>rs`) |
| Django | `python manage.py makemigrations` (o template explica como trazer o arquivo do container) |
| Laravel | `php artisan make:migration` e suba de novo |
| nada (SQL puro) | escreva um `schema.sql` e rode com `<leader>Dr` |

Nos três primeiros, **escreva o SQL num arquivo e deixe a app aplicar**: assim o
mesmo esquema sobe igual no PC, no colega e no servidor.

## 4. Rodar SQL: o `<leader>Dr`

1. Abra (ou crie) um arquivo `.sql`, ex.: `consultas.sql`.
2. Escreva os comandos:
   ```sql
   CREATE TABLE IF NOT EXISTS cliente (id SERIAL PRIMARY KEY, nome TEXT NOT NULL);
   INSERT INTO cliente (nome) VALUES ('Ana'), ('Bruno');
   SELECT * FROM cliente;
   ```
3. `<leader>Dr` roda o arquivo inteiro. Na primeira vez pergunta em qual conexão;
   depois usa a mesma (neste projeto) até você trocar com `<leader>DR`.
4. Só um trecho: selecione as linhas (`V` + movimento) e `<leader>Dr`.
5. O resultado abre numa janela embaixo, com ✔/✖, a conexão e o tempo. `q` fecha.

O script **para no primeiro erro**. Vale para qualquer banco: num MongoDB o arquivo é JavaScript do `mongosh`; num
Redis, um comando por linha.

**Autocompletar e formatação:** em `.sql` o sqlfluff aponta erros e formata
(`<leader>cf`). Para ver tabelas e colunas enquanto escreve, deixe a tela do
banco aberta ao lado.

## 5. Banco que está num servidor

1. `<leader>kx` (stack do servidor) → **Abrir um banco no editor** → escolha.
2. O Neovim abre um túnel SSH (porta local = porta do banco + 10000, ex.: 15432),
   lê a senha no servidor e abre a tela do banco já conectada.
3. A conexão fica na lista do `<leader>Dd` até fechar o Neovim, então o `<leader>Dr`
   também roda arquivos nela.

## 6. Usando cada tela

**lazysql** (SQL): `<Enter>` abre a árvore e a tabela · `/` filtra com um `WHERE` ·
`c` edita a célula · `o` nova linha · `d` apaga a linha · **`Ctrl-S` grava** as
mudanças pendentes (nada vai para o banco antes disso) · `Ctrl-E` editor de SQL,
`Ctrl-R` executa · `H`/`L` árvore/tabela · `q` sai.

**dblab** (Oracle): `Ctrl-H`/`Ctrl-L`/`Ctrl-J`/`Ctrl-K` trocam de painel · na
árvore, `<Enter>` abre o esquema e a tabela · no editor (modo Vim: `i` escreve,
`Esc` volta), **`Ctrl-R` executa a linha do cursor** · `Ctrl-S` troca de esquema ·
`?` ajuda · `Ctrl-C` sai. Para mudar dados, escreva o `UPDATE`/`INSERT` e `Ctrl-R`.

**vi-mongo** (MongoDB): `<Enter>` abre a coleção · `/` filtro (`{ preco: { $gt: 10 } }`) ·
`s` ordenar · `A` novo documento · `e` edita o campo · `E` edita o documento
inteiro no Neovim · `Ctrl-D` apaga · `?` ajuda.

**iredis** (Redis): escreva o comando (`GET`, `HGETALL`, `KEYS user:*`…); o
`Tab` completa e a ajuda do comando aparece embaixo. `Ctrl-D` sai.

## Receita: uma loja, da tabela à cópia de segurança

Com SQLite, sem servidor nem Docker: só o `sqlite3` do `:DevCheck`.

1. Numa pasta vazia, crie o banco: `:call writefile([], "loja.db")`.
2. Crie `loja.sql`:

   ```sql
   CREATE TABLE IF NOT EXISTS produto (
     id INTEGER PRIMARY KEY,
     nome TEXT NOT NULL UNIQUE,
     estoque INTEGER NOT NULL CHECK (estoque >= 0)
   );
   CREATE TABLE IF NOT EXISTS venda (
     id INTEGER PRIMARY KEY,
     produto_id INTEGER NOT NULL REFERENCES produto(id),
     qtd INTEGER NOT NULL,
     total REAL NOT NULL
   );
   INSERT INTO produto (nome, estoque) VALUES ('Caneca', 10), ('Camiseta', 4);
   INSERT INTO venda (produto_id, qtd, total) VALUES (1, 2, 50), (2, 1, 60), (1, 3, 75);
   ```

3. `<leader>Dr` → escolha `loja.db`.
4. Crie `relatorio.sql` e `<leader>Dr` nele:

   ```sql
   SELECT p.nome, sum(v.qtd) AS vendidos, sum(v.total) AS faturou
   FROM venda v JOIN produto p ON p.id = v.produto_id
   GROUP BY p.nome ORDER BY faturou DESC;
   ```

   Deve sair Caneca com 5 vendidos e 125, e Camiseta com 1 e 60.
5. **Veja o banco se defender.** Rode só esta linha, selecionada com `V`:
   `UPDATE produto SET estoque = estoque - 99 WHERE nome = 'Caneca';`. A resposta é
   `CHECK constraint failed`, e o estoque não muda.
6. **Cópia:** `:!sqlite3 loja.db ".backup copia.db"`.
7. **Estrago e conserto:** `:!sqlite3 loja.db "DELETE FROM venda"` e rode o relatório (vazio).
   Depois `:!sqlite3 loja.db ".restore copia.db"` e rode de novo: as vendas voltaram.

Rodar o `loja.sql` uma segunda vez dá `UNIQUE constraint failed`: é o `UNIQUE` do nome
impedindo produto repetido.

## Problemas comuns

| Sintoma | O que fazer |
|---|---|
| O banco não aparece no `<leader>Dd` | o `.env` usa um nome de variável que ele entende (`DATABASE_URL`, `*_URL`, `DB_*`, `SPRING_DATASOURCE_*`)? o serviço do `compose.yaml` usa uma imagem de banco conhecida? |
| "connection refused" | o container está de pé? `<leader>rs` → `docker compose up -d`, ou veja em `<leader>kdl` |
| A app no PC não acha o banco do Docker | publique a porta só para este PC: `ports: ["127.0.0.1:5432:5432"]` e use `127.0.0.1` no `DATABASE_URL` |
| O banco exige TLS (Atlas, Neon, Upstash…) | cole a URL inteira do provedor: `mongodb+srv://`, `rediss://` e `?sslmode=require` são respeitados |
| Mudanças no lazysql não aparecem no banco | faltou o `Ctrl-S` (grava as mudanças pendentes) |
| MongoDB cai com "Illegal instruction" | a CPU não tem AVX: use a imagem `mongo:4.4` neste PC |
| Oracle/SQL Server/Cassandra demoram | normal na primeira vez (1 a 2 minutos, ~2 GB de RAM cada) |

## Ideias para mostrar

- **Loja com estoque:** `go/api-postgres` + migration `002_produto.sql` + `http/api.http`
  para criar pedidos; mostre no lazysql o estoque caindo a cada pedido.
- **Mesmo app, dois bancos:** um template `servidor/*` criado duas vezes (Postgres e
  MongoDB), as mesmas rotas, e as duas telas lado a lado.
- **Cache que dá para ver:** `servidor/node-api-redis`; no iredis, `MONITOR` mostra
  cada leitura e gravação do cache enquanto você chama a API.
- **Relatório em SQL:** um `relatorios.sql` com `GROUP BY` e `JOIN` rodado com
  `<leader>Dr`, publicado junto com o projeto como "consultas de exemplo".

## Pratique

- [ ] Faça a [receita da loja](#receita-uma-loja-da-tabela-à-cópia-de-segurança) até a restauração
- [ ] Acrescente um terceiro produto e uma venda, e confira o relatório
- [ ] Edite uma célula no lazysql e feche **sem** `Ctrl-S`: mudou no banco?
- [ ] Suba um Postgres pelo Compose e abra-o em `<leader>Dd` sem publicar a porta

> [!TIP]
> **A fundo, no manual:** [PostgreSQL](../manual/bancos/01-postgresql.md) · [MySQL e SQLite](../manual/bancos/02-mysql-e-sqlite.md) · [MongoDB e Redis](../manual/bancos/03-mongodb-e-redis.md)

---

[← Anterior: Ideias de projetos](09-ideias-de-projetos.md) · [Índice](00-indice.md) · [Próximo: Placas →](11-placas.md)
