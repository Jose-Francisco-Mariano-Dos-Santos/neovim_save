# Navegador e npm

[← Manual](../00-indice.md) · Guia: [Web e APIs](../../guias/05-web-e-apis.md)

> [!NOTE]
> O Neovim edita e depura; o navegador mostra o que aconteceu de verdade. Saber as
> ferramentas do F12 encurta quase todo problema de front-end.

## F12: qual aba responde o quê

| Aba | Pergunta |
|---|---|
| **Elementos** | por que este estilo não pega? (riscado = outro venceu) |
| **Console** | qual erro? quanto vale isto? |
| **Rede** | o que foi pedido, o que voltou, quanto demorou |
| **Desempenho** | o que trava a tela |
| **Aplicação** | cookies, `localStorage`, service worker |
| **Lighthouse** | nota de desempenho e acessibilidade |

| No console | Faz |
|---|---|
| `$0` | o elemento selecionado em Elementos |
| `$$('a')` | todos os links, como lista |
| `console.table(lista)` | objetos em tabela |
| `console.trace()` | quem chamou |
| `monitorEvents($0, 'click')` | mostra os eventos (Chrome) |
| `copy(objeto)` | copia como JSON |
| `getEventListeners($0)` | quem escuta este elemento (Chrome) |

**Na aba Rede:** marque *Desativar cache*, e escolha *3G lento* para ver o que o
usuário com internet ruim vê.

> [!TIP]
> Mudou o código e nada acontece? Em Aplicação → Service workers, desregistre. É a
> causa clássica do "só funciona na janela anônima".

## Depurar a partir do Neovim

`<leader>dc` abre o navegador parando nos seus breakpoints. As condições e o
console estão em [Depurador](../codigo/01-depurador.md).

Para um `node` já rodando: comece com `node --inspect-brk app.js` (para na primeira
linha) e anexe com `<leader>dc`.

## npm

| Comando | Faz |
|---|---|
| `npm ci` | instala **exatamente** o que está no lock (use em servidor e CI) |
| `npm install x@1.2.3` | uma versão exata · `-D` só para desenvolvimento |
| `npm outdated` | o que tem versão nova |
| `npm ls pacote` | **por que** isto está instalado · `npm explain pacote` detalha |
| `npm audit --omit=dev` | falhas só no que vai para produção |
| `npm dedupe` | tira cópias repetidas |
| `npm run` | lista os scripts |
| `npm run dev -- --host` | o que vem depois de `--` vai para o programa |
| `npx pacote` | roda sem instalar |
| `npm pack --dry-run` | o que seria publicado |
| `npm link` | usa um pacote seu, local, em outro projeto |

| No `package.json` | Aceita |
|---|---|
| `^1.4.2` | 1.x a partir da 1.4.2 |
| `~1.4.2` | só 1.4.x |
| `1.4.2` | exatamente essa |

**Scripts antes e depois:** `prebuild` e `postbuild` rodam sozinhos em volta do `build`.

> [!WARNING]
> Instalar um pacote pode executar código dele. Para um pacote desconhecido, use
> `npm install --ignore-scripts` e leia antes. `npm audit fix --force` pode trocar
> versões principais e quebrar o projeto: confira o diff.

## Node: medir

| Comando | Faz |
|---|---|
| `node --watch app.js` | reinicia ao salvar |
| `node --env-file=.env app.js` | lê o `.env` sem biblioteca |
| `node --test` | roda testes sem instalar nada |
| `node --cpu-prof app.js` | grava um perfil; abra em F12 → Desempenho |
| `node --heapsnapshot-signal=SIGUSR2 app.js` | `kill -USR2 PID` grava a memória |
| `node --trace-warnings app.js` | de onde vem o aviso |

## Pratique

- [ ] Ache por que um estilo não pega, na aba Elementos
- [ ] Pare num clique com `<leader>db` e `<leader>dc`
- [ ] Descubra quem trouxe um pacote com `npm explain`

---

[← Requisições HTTP](01-http.md) · [Manual](../00-indice.md) · [PostgreSQL →](../bancos/01-postgresql.md)
