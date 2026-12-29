# Requisições HTTP: `.http` e curl

[← Manual](../00-indice.md) · Guia: [Web e APIs](../../guias/05-web-e-apis.md#apis-testar-sem-sair-do-editor)

> [!NOTE]
> O arquivo `.http` serve para guardar e repetir; o curl, para um teste rápido, um
> script ou um servidor sem editor. Dá para converter um no outro.

## Atalhos no `.http`

| Atalho | Faz |
|---|---|
| `<CR>` ou `<leader>Rs` | envia a requisição do cursor |
| `<leader>Rr` | repete a última, de qualquer arquivo |
| `<leader>Rn` / `<leader>Rp` | próxima / anterior |
| `<leader>Rt` | alterna corpo ↔ cabeçalhos da resposta |
| `<leader>RS` | tempos |
| `<leader>Ri` | mostra como ela vai ficar, com as variáveis preenchidas |
| `<leader>Re` | escolhe o **ambiente** |
| `<leader>Rc` / `<leader>RC` | copia como curl / cola um curl como `.http` |
| `<leader>Rb` | rascunho, sem criar arquivo |
| `<leader>Rq` | fecha a resposta |

> [!TIP]
> No navegador: F12 → Rede → botão direito → *Copiar como cURL*. No `.http`,
> `<leader>RC` cola a requisição pronta, com cabeçalhos e cookies.

## Ambientes: local e produção

`http-client.env.json` ao lado do `.http`:

```json
{
  "local": { "baseUrl": "http://localhost:8080", "usuario": "ana" },
  "producao": { "baseUrl": "https://api.exemplo.com", "usuario": "teste" }
}
```

Senhas ficam em `http-client.private.env.json`, com o mesmo formato. **Ponha esse no
`.gitignore`.** `<leader>Re` troca o ambiente e `{{baseUrl}}` muda sozinho.

## Encadear: entrar e usar o token

```http
### Entrar
# @name entrar
POST {{baseUrl}}/login
Content-Type: application/json

{ "usuario": "{{usuario}}", "senha": "{{senha}}" }

### Usar o token da resposta
GET {{baseUrl}}/pedidos
Authorization: Bearer {{entrar.response.body.$.token}}
```

### Outros formatos

```http
### Formulário
POST {{baseUrl}}/contato
Content-Type: application/x-www-form-urlencoded

nome=Ana&idade=30

### Corpo vindo de um arquivo
POST {{baseUrl}}/importar
Content-Type: application/json

< ./dados.json
```

## curl

| Comando | Faz |
|---|---|
| `curl -i URL` | resposta com cabeçalhos |
| `curl -I URL` | só os cabeçalhos |
| `curl -v URL` | tudo: DNS, TLS, o que foi e o que voltou |
| `curl -L URL` | segue redirecionamentos |
| `curl --json '{"a":1}' URL` | POST de JSON, já com os cabeçalhos |
| `curl -X DELETE URL` | outro método |
| `curl -H 'Authorization: Bearer X' URL` | cabeçalho |
| `curl -u ana URL` | usuário; a senha é perguntada (não fica no histórico) |
| `curl -F 'foto=@a.png' URL` | envio de arquivo |
| `curl -c c.txt -b c.txt URL` | guarda e usa cookies |
| `curl -fsS URL` | para scripts: falha em erro HTTP, calado, mas mostra erros |
| `curl --retry 5 --retry-connrefused URL` | espera o serviço subir |
| `curl --resolve site.com:443:1.2.3.4 https://site.com` | testa um servidor **antes** de mudar o DNS |

**Onde está a demora:**

```sh
curl -so /dev/null -w 'dns %{time_namelookup}\nconexao %{time_connect}\ntls %{time_appconnect}\nprimeiro byte %{time_starttransfer}\ntotal %{time_total}\n' https://exemplo.com
```

Os tempos são acumulados. Muito tempo entre `tls` e `primeiro byte` é a **sua
aplicação** pensando, não a rede.

## Ler o código da resposta

| Código | Significa | Olhe primeiro |
|---|---|---|
| `400` / `422` | corpo inválido | o JSON e o `Content-Type` |
| `401` / `403` | não sei quem é / sei, e não pode | o token / a permissão |
| `404` | rota não existe | método e barra no fim |
| `405` | método errado | `GET` × `POST` |
| `409` | conflito | registro repetido |
| `415` | formato não aceito | faltou `Content-Type: application/json` |
| `429` | pedidos demais | o cabeçalho `Retry-After` |
| `500` | erro na aplicação | o log da app |
| `502` / `504` | o proxy não alcançou a app / ela demorou | a app está de pé? a porta é essa? |

**CORS:** funciona no curl e falha no navegador? É o navegador barrando. A correção é
no **servidor** (`Access-Control-Allow-Origin`), nunca no front-end.

## Pratique

- [ ] Encadeie login e uma rota protegida no mesmo `.http`
- [ ] Troque de ambiente e repita a requisição
- [ ] Meça com o curl em que etapa um site demora

---

[← radare2 e Ghidra](../reverso/05-radare2-e-ghidra.md) · [Manual](../00-indice.md) · [Navegador e npm →](02-navegador-e-npm.md)
