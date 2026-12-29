# MySQL e SQLite

[← Manual](../00-indice.md) · Guia: [Bancos de dados](../../guias/10-bancos-de-dados.md)

> [!NOTE]
> Os dois abrem pelo `<leader>Dd` e rodam arquivos com `<leader>Dr`. O raciocínio de
> índice e transação é o mesmo do [PostgreSQL](01-postgresql.md); aqui está o que muda.

## MySQL / MariaDB

| No terminal do `mysql` | Faz |
|---|---|
| `SHOW DATABASES;` · `USE loja;` · `SHOW TABLES;` | bancos · entra · tabelas |
| `SHOW CREATE TABLE pedido\G` | a definição completa |
| `… \G` no lugar de `;` | uma coluna por linha |
| `SOURCE arquivo.sql` | roda um arquivo |
| `SHOW FULL PROCESSLIST;` | o que está rodando · `KILL 123;` encerra |
| `EXPLAIN ANALYZE SELECT …` | plano com tempo real (MySQL 8; no MariaDB, `ANALYZE SELECT …`) |
| `SHOW ENGINE INNODB STATUS\G` | travas e o último *deadlock* |

| No `EXPLAIN` | Significa |
|---|---|
| `type: ALL` | leu a tabela inteira |
| `type: const` / `ref` / `range` | usou índice (do melhor ao pior) |
| `Using filesort` | ordenou sem índice |
| `Using index` | respondeu só pelo índice: ótimo |

**Inserir ou atualizar:**

```sql
INSERT INTO estoque (produto_id, qtd) VALUES (7, 10) AS novo
ON DUPLICATE KEY UPDATE qtd = estoque.qtd + novo.qtd;
```

(No MariaDB: `… VALUES (7, 10) ON DUPLICATE KEY UPDATE qtd = qtd + VALUES(qtd);`)

> [!WARNING]
> No MySQL, `ALTER TABLE` e `CREATE TABLE` **confirmam a transação** sozinhos: não há
> `ROLLBACK`. Use sempre `utf8mb4`; o `utf8` antigo não guarda emoji.

```sh
mysqldump --single-transaction --routines -u app -p loja > loja.sql   # sem travar (InnoDB)
mysql -u app -p loja < loja.sql
```

## SQLite

Um banco num arquivo, sem servidor. Bom para programas de um computador, testes e
sites com pouca gravação ao mesmo tempo.

| No terminal do `sqlite3` | Faz |
|---|---|
| `.tables` · `.schema pedido` | tabelas · definição |
| `.mode box` | saída em tabela desenhada (`csv`, `json`, `markdown` também) |
| `.headers on` | nomes das colunas |
| `.import --csv dados.csv cliente` | importa um CSV |
| `.backup copia.db` | cópia segura, mesmo em uso |
| `.dump` | tudo em SQL |
| `.expert` | na consulta seguinte, sugere o índice que falta |
| `.timer on` | tempo |

```sh
sqlite3 -box app.db 'select * from cliente limit 5'
sqlite3 :memory: -cmd '.import --csv vendas.csv v' 'select loja, sum(total) from v group by 1'
```

A segunda linha faz SQL direto num CSV, sem criar banco nenhum.

**Quatro ajustes que quase todo projeto quer:**

```sql
PRAGMA journal_mode = WAL;     -- ler enquanto outro grava (fica gravado no arquivo)
PRAGMA foreign_keys = ON;      -- desligado por padrão!
PRAGMA busy_timeout = 5000;    -- espera 5 s em vez de "database is locked"
PRAGMA synchronous = NORMAL;   -- mais rápido, e sem risco de corromper com o WAL
```

Só o `journal_mode` fica no arquivo. Os outros três valem **por conexão**: rode-os toda
vez que o programa abrir o banco.

| Cuidado | Por quê |
|---|---|
| copiar só o `.db` com o programa aberto | com WAL há dados no `-wal`: use `.backup` |
| tipos | uma coluna `INTEGER` aceita texto; use `CREATE TABLE … STRICT` |
| pasta de rede | as travas podem falhar e corromper |
| `EXPLAIN QUERY PLAN SELECT …` | `SCAN` leu tudo · `SEARCH … USING INDEX` usou índice |

## Pratique

- [ ] Faça uma consulta em SQL direto num CSV
- [ ] Peça ao `.expert` um índice para uma consulta sua
- [ ] Ligue `foreign_keys` e veja uma linha órfã ser recusada

---

[← PostgreSQL](01-postgresql.md) · [Manual](../00-indice.md) · [MongoDB e Redis →](03-mongodb-e-redis.md)
