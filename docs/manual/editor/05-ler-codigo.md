# Ler código que não é seu

[← Manual](../00-indice.md) · Guia: [Primeiros passos](../../guias/01-primeiros-passos.md#ler-e-mudar-código)

> [!NOTE]
> Quem responde "onde isto é definido?" é o **servidor de linguagem** (LSP), que
> entende o código. `:Ferramentas` mostra qual está ligado em cada linguagem.

## Perguntar ao código

| Pergunta | Tecla |
|---|---|
| onde é definido? | `gd` |
| onde é usado? | `gr` |
| quem implementa esta interface? | `gI` |
| qual é o **tipo** disto? | `gy` |
| o que é e como se usa? | `K` (de novo entra na janela, para rolar ou copiar) |
| quais parâmetros esta chamada recebe? | `gK` |
| que funções há neste arquivo? | `<leader>cs` |
| quem chama esta função? | `:lua vim.lsp.buf.incoming_calls()` |
| o que esta função chama? | `:lua vim.lsp.buf.outgoing_calls()` |

`<C-o>` volta de cada salto. Entrar cinco níveis com `gd` e voltar com cinco `<C-o>` é
a forma normal de explorar.

## Mudar com segurança

| Atalho | Faz |
|---|---|
| `<leader>cr` | renomeia o símbolo em todo o projeto |
| `<leader>ca` | ações do ponto: importar, corrigir, implementar interface |
| `<leader>cf` | formata |
| `<leader>cd` | mostra o erro completo da linha |
| `<leader>uh` | liga/desliga os tipos deduzidos no meio do código |
| `<leader>uf` | liga/desliga a formatação ao salvar |

> [!TIP]
> O erro mais útil costuma ser o **primeiro** do arquivo: `[D` vai até ele. Um ponto e
> vírgula faltando pode gerar vinte erros falsos abaixo.

## Método: entender um projeto em 30 minutos

- [ ] Leia o `README` e o arquivo de dependências (`package.json`, `go.mod`, `pom.xml`)
- [ ] Rode o projeto (`<leader>rr`) antes de ler qualquer código
- [ ] Ache a entrada: `main`, as rotas ou o comando
- [ ] Escolha **uma** ação do usuário e siga com `gd` até o banco
- [ ] Marque os pontos importantes com `mA`, `mB`… e volte com `` `A ``
- [ ] Leia os testes dessa ação: dizem o que o autor esperava
- [ ] Veja quem mudou e por quê: `<leader>gf`

## Quando o LSP não ajuda

| Sintoma | O que fazer |
|---|---|
| `gd` não vai a lugar nenhum | `:checkhealth vim.lsp`: o servidor está ligado neste arquivo? |
| tudo sublinhado em vermelho | falta instalar as dependências, ou o arquivo está fora da raiz do projeto |
| erros antigos que não saem | `:lsp restart` |
| `#include` não encontrado | falta o `compile_commands.json` ([CMake](../codigo/02-cmake-e-testes.md)) |
| linguagem sem servidor | `<leader>/` com o nome, e `*` dentro do arquivo |

## Pratique

- [ ] Siga uma chamada por três níveis com `gd` e volte com `<C-o>`
- [ ] Renomeie uma função usada em dois arquivos com `<leader>cr`
- [ ] Faça o roteiro de 30 minutos num projeto que você nunca abriu

---

[← Git](04-git.md) · [Manual](../00-indice.md) · [Terminal e shell →](06-terminal.md)
