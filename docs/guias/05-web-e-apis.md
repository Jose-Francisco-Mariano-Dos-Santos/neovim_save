# Web e APIs

[← Índice](00-indice.md)

> [!NOTE]
> **Você vai precisar:** Node/npm para projetos JS (`:DevCheck` grupo Essencial);
> Chrome/Chromium ou Firefox para o debug (grupo Web). Site estático não precisa de nada.
> **No fim você sabe:** editar um site vendo o resultado a cada `:w`, abrir no
> celular, depurar no navegador e testar uma API sem sair do editor.

## Site estático com recarga ao salvar

| Atalho | Faz |
|---|---|
| `<leader>Ws` | liga/desliga o **Live Server** (`http://localhost:5500`) — também `:LiveServer` |
| `<leader>Wo` | abre no navegador (`:LiveServerOpen`) |
| `<leader>Wl` | deixa o site aberto também **na rede local** (celular), com prazo; de novo, tira da rede |
| `<leader>Wn` | scripts npm / tarefas do projeto |
| `<leader>Wi` | `npm install` na raiz do projeto |

**O Live Server desta config** é escrito em Lua, sem npm:
- serve a pasta do projeto em `http://localhost:5500` (ou a próxima porta livre até 5520);
- ao salvar, `.css` troca só o estilo, sem recarregar; qualquer outro arquivo recarrega a página;
- `<leader>Ws` num arquivo de outro projeto troca a pasta servida, na mesma porta;
- a porta aparece na barra de status (`󰖟 5500`).

**Na rede local (`<leader>Wl`):** o site passa a abrir em `http://<IP do Wi-Fi>:5500`
pelo prazo que você escolher e aparece na tela de Segurança (`<leader>kz`). Os outros
aparelhos **não veem arquivos ocultos** (`.env`, `.git`) nem saem da pasta (nem por
link simbólico). Com o ufw ligado, a porta é liberada só para a rede local e fechada no fim.

## Escrevendo HTML, CSS e componentes

- **Emmet:** em HTML, CSS, JSX/TSX, Vue, Svelte, Angular, Blade e PHP, digite a
  abreviação e complete:

| Digite | Vira |
|---|---|
| `section.cards>article.card*3>h2+p` | uma `section` com 3 `article.card`, cada um com `h2` e `p` |
| `ul>li.item$*5` | lista com `item1`…`item5` |
| `a[href=#contato]{Fale comigo}` | `<a href="#contato">Fale comigo</a>` |
| `!` | esqueleto HTML5 completo |

- **Tags:** fechar e renomear o par acontece sozinho.
- **Cores:** `#hex`, `rgb()`, `hsl()` e classes do Tailwind (`bg-red-500`) aparecem
  pintadas no próprio código; o Tailwind também vale em Angular, Blade/PHP e markdown.
- **Angular:** o servidor de linguagem só sobe dentro de projetos com `angular.json`.
- **Snippets React:** `rcomp` (componente), `ust` (useState), `uef` (useEffect), `ufetch` (hook de fetch).

## Receita: página pessoal em uma tarde

1. `<leader>Tn` → `html/site-basico`.
2. `<leader>Ws` e `<leader>Wo`: o site abre no navegador.
3. Divida a tela: código de um lado, navegador do outro. Cada `:w` atualiza.
4. Cores aparecem pintadas no próprio código (`#hex`, `rgb()`, classes do Tailwind).
5. Pronto para o mundo? [Publicar](06-publicar.md).

## Mostrar no celular

Para testar no celular **da mesma rede Wi-Fi**, sem servidor nenhum:

1. Rode a app (`<leader>rr`) ou o Live Server com `<leader>Wl`.
2. `<leader>ks` → seção **ESTE PC NA REDE LOCAL**: selecione a porta e `Enter`
   (copia o endereço `http://192.168.x.x:porta`).
3. Aparece `◐ só neste PC (127.0.0.1)`? A app escuta só em localhost; faça ela escutar em `0.0.0.0`:

| Projeto | Como abrir para a rede |
|---|---|
| Vite (React, Vue, Svelte) | `npm run dev -- --host` |
| Next.js | `next dev -H 0.0.0.0` |
| Angular | `ng serve --host 0.0.0.0` |
| Express/Fastify/Nest | `app.listen(port, "0.0.0.0")` (o Express já faz por padrão) |
| Spring Boot | já escuta em todas (ou `server.address=0.0.0.0`) |
| Go | `:8080` sem `localhost` na frente |
| Python | `flask run --host 0.0.0.0` · `uvicorn app:app --host 0.0.0.0` |

4. Ainda não abre? Selecione a porta no painel e aperte `l`: libera **só para a rede
   local** (192.168.0.0/16, 10.0.0.0/8, 172.16.0.0/12), com prévia antes.
5. Celular e PC precisam estar **na mesma rede**. Wi-Fi de visitante costuma isolar os aparelhos.

O que fica aberto aparece em `<leader>kz` (Segurança), com prazo para fechar.

> [!WARNING]
> Não confunda com o "IP:porta" do deploy: aquele publica **num servidor** para a
> internet ([Publicar](06-publicar.md#as-5-formas-de-publicar)). Este é **o seu PC na sua rede**.

## Debug no navegador

Num arquivo JS/TS/HTML/Vue/Svelte, `<leader>dc` oferece:
- **Chrome/Chromium**, com o site aberto e **parando nos breakpoints** que você marcou com `<leader>db`;
- **anexar** a um Chrome já aberto com depuração na porta 9222;
- **Firefox**.

Em HTML puro, o Live Server sobe sozinho. No macOS os navegadores são procurados
em `/Applications`; no Windows, em Arquivos de Programas.

**Exemplo:** num `app.js`, marque `<leader>db` dentro do `addEventListener("click", …)`,
`<leader>dc` → Chrome, clique no botão da página: o Neovim para na linha, com as variáveis à mostra.

## APIs: testar sem sair do editor

| Atalho | Faz |
|---|---|
| `<leader>Ra` | **lê as rotas do código** e gera `http/api.http` (`:RequestsFromRoutes`) |
| `<leader>Ro` | abre/cria um arquivo da coleção em `http/` (`:Requests`) |
| `<CR>` ou `<leader>Rs` no `.http` | envia a requisição sob o cursor; a resposta abre ao lado |

**Rotas que o `<leader>Ra` reconhece:**

| Framework | Exemplo no código |
|---|---|
| Spring | `@GetMapping("/x")` + `@RequestMapping` da classe |
| NestJS | `@Get()` + `@Controller("x")` |
| Express / Fastify / Hono | `app.get('/x', …)`, com o prefixo de `app.use('/api', rotas)` |
| Laravel | `Route::get(…)`, `Route::apiResource(…)` |
| Go | `HandleFunc("GET /x", …)`, gin, echo, chi |

Rodou `<leader>Ra` de novo depois de criar rotas? Ele **acrescenta só as novas**; o que você editou fica.

**Um `.http` completo**, com variável, corpo, cabeçalho e uma resposta usada na próxima:

```http
@baseUrl = http://localhost:8080

### Criar tarefa
# @name criar
POST {{baseUrl}}/api/tarefas
Content-Type: application/json

{ "titulo": "Estudar" }

### Buscar a tarefa criada (usa o id da resposta anterior)
GET {{baseUrl}}/api/tarefas/{{criar.response.body.$.id}}

### Rota protegida
GET {{baseUrl}}/api/admin
Authorization: Bearer {{token}}
```

Separe as requisições com `###`. O cursor em qualquer linha de uma delas + `<CR>` envia só aquela.

## Receita: front + back juntos

1. `<leader>Tn` → `fullstack/monorepo` (React + API + Postgres).
2. `<leader>rs` → suba o banco (Compose) e depois `npm run dev`: sobe web e API juntos.
3. `<leader>Ra` na API para gerar as requisições; `<CR>` para popular dados.
4. Abra no celular como em [Mostrar no celular](#mostrar-no-celular).

## Mostrar para alguém de fora

Alguém em outra cidade quer ver **agora**, sem você ter servidor?
`<leader>kie` → **App** → a porta → prazo. Sai um link `https://….trycloudflare.com`
que funciona até o prazo. Passo a passo em [Publicar](06-publicar.md#receita-link-temporário-em-2-minutos).
Na rede da escola/empresa o link não abre? Use `<leader>kiP`, que tenta caminhos
que furam o bloqueio ([Independência de rede](18-independencia-de-rede.md)).

## Problemas comuns

| Sintoma | O que fazer |
|---|---|
| Celular não abre | a app escuta em `127.0.0.1`? (tabela acima) · firewall: `l` no `<leader>ks` · mesma rede? |
| `<leader>dc` não acha o navegador | `:DevCheck` → Web instala Chrome/Firefox |
| `<leader>Ra` não achou rotas | o framework está na tabela acima? rotas montadas em tempo de execução não são lidas |
| CSS não atualiza | confira se o Live Server está ligado (`󰖟` na barra) e se o arquivo está dentro da pasta servida |

## Ideias para mostrar

- Um `.http` com o "roteiro da demo" (criar, listar, editar, apagar) faz a
  apresentação de uma API em 1 minuto: `<CR>`, `<CR>`, `<CR>`.
- Site + API no celular durante uma apresentação impressiona mais que no notebook.
- Grave a tela do celular usando o site: vira GIF no README.

## Pratique

- [ ] Suba o `html/site-basico` com `<leader>Ws`, mude uma cor e salve: a página se atualiza?
- [ ] Abra a mesma página no celular com `<leader>Wl`
- [ ] Gere o `http/api.http` de uma API com `<leader>Ra` e mande uma requisição com erro de propósito
- [ ] Pare no clique de um botão com `<leader>db` e `<leader>dc`

> [!TIP]
> **A fundo, no manual:** [Requisições HTTP](../manual/web/01-http.md) · [Navegador e npm](../manual/web/02-navegador-e-npm.md)

---

[← Anterior: Analisar programas](04-analisar-programas.md) · [Índice](00-indice.md) · [Próximo: Publicar →](06-publicar.md)
