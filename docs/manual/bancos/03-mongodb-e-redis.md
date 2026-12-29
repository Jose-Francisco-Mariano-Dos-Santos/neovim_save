# MongoDB e Redis

[← Manual](../00-indice.md) · Guia: [Bancos de dados](../../guias/10-bancos-de-dados.md#6-usando-cada-tela)

> [!NOTE]
> `<leader>Dd` abre o vi-mongo e o iredis. Um arquivo rodado com `<leader>Dr` é
> JavaScript do `mongosh`, ou um comando do Redis por linha.

## MongoDB

| Comando | Faz |
|---|---|
| `show dbs` · `use loja` · `show collections` | bancos · entra · coleções |
| `db.pedido.findOne()` | um exemplo: mostra o formato |
| `db.pedido.find({ total: { $gt: 100 } }).sort({ total: -1 }).limit(5)` | filtrar e ordenar |
| `db.pedido.find({}, { total: 1, _id: 0 })` | só alguns campos |
| `db.pedido.countDocuments({ pago: true })` | contar |
| `db.pedido.updateOne({ _id: id }, { $set: { pago: true } })` | mudar um campo |
| `db.pedido.updateMany({}, { $inc: { versao: 1 } })` | somar em todos |

| Filtro | Exemplo |
|---|---|
| um destes | `{ status: { $in: ["novo", "pago"] } }` |
| campo não existe | `{ cupom: { $exists: false } }` |
| dentro de um objeto | `{ "endereco.cidade": "Recife" }` |
| um item da lista atende tudo | `{ itens: { $elemMatch: { sku: "A1", qtd: { $gte: 2 } } } }` |

> [!WARNING]
> `updateOne` com o documento sem `$set` dá erro, e `replaceOne` troca o documento
> **inteiro**. Rode o `find` com o mesmo filtro antes de qualquer `updateMany` ou `deleteMany`.

### Agregação: uma linha de montagem

```js
db.pedido.aggregate([
  { $match: { pago: true } },                       // filtre primeiro
  { $unwind: "$itens" },                            // um documento por item
  { $group: { _id: "$itens.sku", qtd: { $sum: "$itens.qtd" } } },
  { $sort: { qtd: -1 } },
  { $limit: 10 },
]);
```

`$lookup` faz o papel do `JOIN`:

```js
{ $lookup: { from: "cliente", localField: "clienteId", foreignField: "_id", as: "cliente" } }
```

### Desempenho

```js
db.pedido.createIndex({ clienteId: 1, criadoEm: -1 });
db.sessao.createIndex({ criadaEm: 1 }, { expireAfterSeconds: 3600 }); // apaga sozinho
db.pedido.find({ clienteId: 7 }).explain("executionStats");
```

`COLLSCAN` leu tudo; `IXSCAN` usou índice. Compare `totalDocsExamined` com
`nReturned`: devem ser próximos.

```sh
mongodump --uri "$MONGO_URL" --gzip --archive=loja.gz
mongorestore --uri "$DESTINO" --gzip --archive=loja.gz
```

## Redis

| Tipo | Comandos | Serve para |
|---|---|---|
| texto | `SET k v EX 60` · `GET k` · `INCR k` | cache, contador |
| hash | `HSET u:1 nome Ana` · `HGETALL u:1` | objeto |
| lista | `LPUSH fila x` · `BRPOP fila 0` | fila simples |
| conjunto | `SADD tags a` · `SISMEMBER tags a` | itens únicos |
| conjunto ordenado | `ZADD placar 50 ana` · `ZRANGE placar 0 9 REV WITHSCORES` | ranking |
| stream | `XADD ev * tipo novo` · `XREAD BLOCK 0 STREAMS ev $` | eventos que ficam guardados depois de lidos |

**Receitas curtas:**

| Quero | Comando |
|---|---|
| trava entre processos | `SET trava:x meu-id NX PX 10000` (só cria se não existir, vence em 10 s) |
| limitar pedidos por minuto | `INCR lim:ip` e, na primeira vez, `EXPIRE lim:ip 60` |
| ver quanto falta | `TTL chave` (`-1` nunca vence, `-2` não existe) |

### Investigar

| Comando | Mostra |
|---|---|
| `redis-cli --scan --pattern 'user:*'` | chaves, sem travar |
| `redis-cli --bigkeys` | as maiores |
| `redis-cli --latency` | tempo de resposta |
| `SLOWLOG GET 10` | comandos lentos |
| `INFO memory` | uso de memória |
| `MEMORY USAGE chave` | quanto uma chave ocupa |

> [!WARNING]
> `KEYS *` e `MONITOR` pesam no servidor inteiro: só no seu PC. `FLUSHALL` apaga
> **todos** os bancos, sem perguntar.

Sem `maxmemory` e uma política (`allkeys-lru` para cache), o Redis cresce até acabar a memória.

## Pratique

- [ ] Some vendas por produto com `aggregate`
- [ ] Monte um ranking com `ZADD` e mostre os três primeiros
- [ ] Crie uma chave que vence em 10 segundos e acompanhe o `TTL`

---

[← MySQL e SQLite](02-mysql-e-sqlite.md) · [Manual](../00-indice.md) · [SSH →](../servidores/01-ssh.md)
