# PostgreSQL

[← Manual](../00-indice.md) · Guia: [Bancos de dados](../../guias/10-bancos-de-dados.md)

> [!NOTE]
> `<leader>Dd` → **Abrir no `psql`** entra já conectado. O lazysql serve para olhar e
> editar; o `psql`, para investigar, medir e automatizar.

## Comandos do psql

| Comando | Mostra / faz |
|---|---|
| `\l` · `\c banco` | bancos · muda de banco |
| `\dt` · `\dt+` | tabelas · com tamanho |
| `\d tabela` | colunas, índices e chaves de uma tabela |
| `\di+` · `\dv` · `\df` · `\du` | índices · views · funções · usuários |
| `\x auto` | linhas largas viram uma coluna por linha |
| `\timing` | tempo de cada consulta |
| `\e` | edita a consulta no editor |
| `\i arquivo.sql` | roda um arquivo |
| `\watch 2` | repete a última consulta a cada 2 s |
| `\copy tabela to 'a.csv' csv header` | exporta (`from` importa) |
| `\gset` | guarda o resultado em variáveis |
| `\?` · `\h ALTER TABLE` | ajuda do psql · do SQL |

```sh
psql "$DATABASE_URL" -c 'select count(*) from cliente'
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -1 -f migra.sql   # tudo ou nada
psql "$DATABASE_URL" -At -c 'select id from cliente'      # só os valores, para scripts
```

## Mexer sem medo

```sql
BEGIN;
UPDATE cliente SET ativo = false WHERE ultimo_acesso < now() - interval '1 year';
-- o psql diz "UPDATE 37": era o esperado?
SELECT * FROM cliente WHERE NOT ativo LIMIT 10;
ROLLBACK;   -- ou COMMIT, se estiver certo
```

> [!TIP]
> Faça primeiro o `SELECT` com o mesmo `WHERE`. E acrescente `RETURNING *` ao
> `UPDATE`/`DELETE`: ele mostra exatamente o que mudou.

## Consultas que resolvem muito

**Inserir ou atualizar:**

```sql
INSERT INTO estoque (produto_id, qtd) VALUES (7, 10)
ON CONFLICT (produto_id) DO UPDATE SET qtd = estoque.qtd + EXCLUDED.qtd;
```

**O mais recente de cada grupo:**

```sql
SELECT DISTINCT ON (cliente_id) * FROM pedido ORDER BY cliente_id, criado_em DESC;
```

**Comparar com a linha anterior e somar acumulado:**

```sql
SELECT dia, total,
       total - lag(total) OVER (ORDER BY dia) AS variacao,
       sum(total) OVER (ORDER BY dia) AS acumulado
FROM vendas;
```

**Contar com condição, numa passada:**

```sql
SELECT count(*) AS todos, count(*) FILTER (WHERE pago) AS pagos FROM pedido;
```

**Dentro de um JSON (`jsonb`):**

```sql
SELECT dados->>'cidade' FROM cliente WHERE dados @> '{"plano": "pro"}';
CREATE INDEX ON cliente USING gin (dados);
```

## Consulta lenta: `EXPLAIN`

```sql
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM pedido WHERE cliente_id = 42;
```

| No plano | Significa |
|---|---|
| `Seq Scan` | leu a tabela inteira: normal em tabela pequena, ruim numa grande com filtro |
| `Index Scan` | usou o índice |
| `Rows Removed by Filter: 990000` | leu muito para aproveitar pouco: falta índice |
| `rows=10` previsto × `rows=50000` real | estatística velha: rode `ANALYZE tabela` |
| `Sort Method: external merge Disk` | não coube em `work_mem` |

> [!WARNING]
> `EXPLAIN ANALYZE` **executa** a consulta. Com `UPDATE` ou `DELETE`, só dentro de
> `BEGIN; … ROLLBACK;`.

### Índices

| Caso | Índice |
|---|---|
| filtro por igualdade | `CREATE INDEX ON pedido (cliente_id)` |
| filtro e ordenação | `CREATE INDEX ON pedido (cliente_id, criado_em DESC)` |
| só parte das linhas interessa | `CREATE INDEX ON pedido (criado_em) WHERE NOT pago` |
| sem diferenciar maiúsculas | `CREATE INDEX ON cliente (lower(email))` |
| tabela em uso em produção | `CREATE INDEX CONCURRENTLY …` (não trava as gravações) |

Um índice `(a, b)` serve para `a` e para `a, b`, mas em geral não para `b` sozinho.
Chave estrangeira **não** cria índice sozinha.

## O que está acontecendo agora

| Pergunta | Consulta |
|---|---|
| o que está rodando? | `SELECT pid, state, now()-query_start AS ha, query FROM pg_stat_activity WHERE state <> 'idle';` |
| quem trava quem? | `SELECT pid, pg_blocking_pids(pid), query FROM pg_stat_activity WHERE cardinality(pg_blocking_pids(pid)) > 0;` |
| cancelar uma consulta | `SELECT pg_cancel_backend(PID);` |
| maiores tabelas | `SELECT relname, pg_size_pretty(pg_total_relation_size(oid)) FROM pg_class WHERE relkind='r' ORDER BY pg_total_relation_size(oid) DESC LIMIT 10;` |
| índices nunca usados | `SELECT relname, indexrelname FROM pg_stat_user_indexes WHERE idx_scan = 0;` |

`idle in transaction` há muito tempo é uma app que abriu `BEGIN` e esqueceu: segura
travas e impede a limpeza.

## Cópia de segurança

```sh
pg_dump -Fc "$DATABASE_URL" -f loja.dump           # comprimido
pg_restore --clean --if-exists -d "$DESTINO" loja.dump
pg_restore -l loja.dump                            # o que tem dentro
pg_dump --schema-only "$DATABASE_URL" > esquema.sql
```

- [ ] Use um `pg_dump` da mesma versão do servidor, ou mais nova
- [ ] **Restaure num banco vazio de vez em quando**: cópia nunca testada não é cópia
- [ ] Guarde uma fora da máquina do banco

## Pratique

- [ ] Faça um `UPDATE` dentro de `BEGIN` e desfaça
- [ ] Rode o `EXPLAIN` antes e depois de criar um índice
- [ ] Faça uma cópia e **restaure** em outro banco

---

[← Navegador e npm](../web/02-navegador-e-npm.md) · [Manual](../00-indice.md) · [MySQL e SQLite →](02-mysql-e-sqlite.md)
