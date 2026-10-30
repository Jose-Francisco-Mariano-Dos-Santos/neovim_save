# Web e APIs

[← Índice](00-indice.md)

## Site estático com recarga ao salvar

| Atalho | Faz |
|---|---|
| `<leader>Ws` | liga/desliga o **Live Server** (`http://localhost:5500`) |
| `<leader>Wo` | abre no navegador |
| `<leader>Wl` | deixa o site aberto também **na rede local** (celular), com prazo |

Ao salvar: `.css` troca só o estilo, sem recarregar; o resto recarrega a página.

**Emmet:** em HTML/JSX/Vue/Svelte, digite `section.cards>article.card*3>h2+p` e
complete: vira a estrutura inteira.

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
3. Aparece `◐ só neste PC (127.0.0.1)`? A app escuta só em localhost:

| Projeto | Como abrir para a rede |
|---|---|
| Vite (React, Vue, Svelte) | `npm run dev -- --host` |
| Next.js | `next dev -H 0.0.0.0` |
| Angular | `ng serve --host 0.0.0.0` |
| Go | `:8080` sem `localhost` na frente |
| Python | `--host 0.0.0.0` |

4. Ainda não abre? Selecione a porta no painel e aperte `l`: libera **só para a rede local**.

O que fica aberto aparece em `<leader>kz` (Segurança), com prazo para fechar.

## Debug no navegador

Num arquivo JS/TS/HTML/Vue/Svelte, `F5` (ou `<leader>dc`) abre o Chrome **parando nos
breakpoints** que você marcou com `<leader>db`. Também anexa a um Chrome aberto ou usa o Firefox.

## APIs: testar sem sair do editor

| Atalho | Faz |
|---|---|
| `<leader>Ra` | **lê as rotas do código** e gera `http/api.http` (Spring, Nest, Express, Fastify, Hono, Laravel, Go) |
| `<leader>Ro` | abre/cria um arquivo da coleção |
| `<CR>` no `.http` | envia a requisição sob o cursor; a resposta abre ao lado |

```http
@baseUrl = http://localhost:8080

### Criar tarefa
POST {{baseUrl}}/api/tarefas
Content-Type: application/json

{ "titulo": "Estudar" }
```

Rodou `<leader>Ra` de novo depois de criar rotas? Ele **acrescenta só as novas**; o que você editou fica.

## Receita: front + back juntos

1. `<leader>Tn` → `fullstack/monorepo` (React + API + Postgres).
2. `<leader>rs` → suba o banco (Compose) e depois `npm run dev`: sobe web e API juntos.
3. `<leader>Ra` na API para gerar as requisições; `<CR>` para popular dados.
4. Abra no celular como em [Mostrar no celular](#mostrar-no-celular).

## Mostrar para alguém de fora

Alguém em outra cidade quer ver **agora**, sem você ter servidor?
`<leader>ke` → **App** → a porta → prazo. Sai um link `https://….trycloudflare.com`
que funciona até o prazo. Passo a passo em [Publicar](06-publicar.md#receita-link-temporário-em-2-minutos).

## Ideias para mostrar

- Um `.http` com o "roteiro da demo" (criar, listar, editar, apagar) faz a
  apresentação de uma API em 1 minuto: `<CR>`, `<CR>`, `<CR>`.
- Site + API no celular durante uma apresentação impressiona mais que no notebook.
- Grave a tela do celular usando o site: vira GIF no README.
