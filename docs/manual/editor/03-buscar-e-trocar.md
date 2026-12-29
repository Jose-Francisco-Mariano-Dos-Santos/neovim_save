# Buscar e trocar no projeto

[← Manual](../00-indice.md) · Guia: [Primeiros passos](../../guias/01-primeiros-passos.md#andar-pelos-arquivos)

> [!NOTE]
> Por baixo de `<leader>/` e `<leader>sr` está o **ripgrep** (`rg`). Saber os filtros
> dele vale no editor e no terminal.

## Qual busca usar

| Quero achar… | Atalho |
|---|---|
| um arquivo pelo nome | `<leader>ff` · só os do git: `<leader>fg` |
| um arquivo aberto há pouco | `<leader>fr` |
| um texto no projeto | `<leader>/` ou `<leader>sg` |
| a palavra sob o cursor (ou a seleção) | `<leader>sw` |
| um texto só nos arquivos abertos | `<leader>sB` |
| uma linha deste arquivo | `<leader>sb` |
| uma função ou classe | `<leader>cs` |
| um atalho, um comando, uma página de ajuda | `<leader>sk` · `<leader>sC` · `<leader>sh` |
| a busca que eu acabei de fechar | `<leader>sR` |

## Dentro da lista

| Tecla | Faz |
|---|---|
| `<C-j>` / `<C-k>` | desce / sobe |
| `<Tab>` | marca vários |
| `<CR>` | abre · `<C-s>` divide embaixo · `<C-v>` divide ao lado · `<C-t>` em aba |
| `<C-q>` | manda os resultados para a **quickfix** |
| `<A-h>` / `<A-i>` | inclui arquivos ocultos / ignorados pelo git |
| `<C-g>` | na busca de texto: alterna entre busca ao vivo e filtro dos resultados |

**Filtro aproximado:** as letras só precisam aparecer na ordem.

| Você digita | Casa com |
|---|---|
| `usrctl` | `user_controller.go` |
| `'user` | exatamente `user` |
| `^src` | começa com `src` |
| `.ts$` | termina com `.ts` |
| `!test` | **não** contém `test` |

Na busca de texto, o que vem depois de ` -- ` vai direto para o ripgrep:
`senha -- -g *.env` procura "senha" só nos `.env`.

## ripgrep no terminal

| Comando | Faz |
|---|---|
| `rg 'TODO'` | procura, respeitando o `.gitignore` |
| `rg -i 'erro'` | sem diferenciar maiúsculas · `-S` só diferencia se você usar uma |
| `rg -w 'id'` | palavra inteira |
| `rg -F 'a.b(c)'` | texto literal, sem regex |
| `rg -t py 'import os'` | só Python (`rg --type-list` mostra os tipos) |
| `rg -g '!dist/**' 'api'` | pulando uma pasta |
| `rg -C 3 'panic'` | com 3 linhas em volta |
| `rg -l 'axios'` | só os nomes dos arquivos |
| `rg --files-without-match 'license'` | os que **não** têm |
| `rg -c 'fixme'` | quantas por arquivo |
| `rg -o '\bv\d+\.\d+'` | só o pedaço que casou |
| `rg -uuu 'token'` | tudo: ignorados, ocultos e binários |
| `rg -U 'fn main\(\) \{\n'` | padrão que atravessa linhas |

## A quickfix: uma lista de lugares

A quickfix guarda posições (erros, resultados) e deixa agir em todas.

| Comando | Faz |
|---|---|
| `]q` / `[q` | próximo / anterior |
| `<leader>xq` | abre a lista |
| `:cdo s/velho/novo/g \| update` | roda em **cada resultado** e salva |
| `:cfdo %s/velho/novo/g \| update` | roda uma vez em **cada arquivo** |
| `:colder` / `:cnewer` | volta para a lista anterior / seguinte |

**Refatorar em 20 arquivos:**

1. `<leader>/` e a busca; `<C-q>` leva os resultados para a quickfix.
2. Confira com `]q`.
3. `:cdo s/antigo/novo/gc | update` confirma uma a uma.
4. Revise o diff em `<leader>gg` antes de commitar.

> [!TIP]
> Para um nome de função ou variável, prefira `<leader>cr`: o servidor de linguagem
> entende o código e não troca um texto igual que não é o mesmo símbolo.

## Expressões que resolvem quase tudo

| Regex (ripgrep) | Casa com |
|---|---|
| `\bfoo\b` | a palavra `foo` |
| `foo\|bar` | um ou outro |
| `^\s*$` | linha vazia |
| `"[^"]*"` | texto entre aspas |
| `\d{1,3}(\.\d{1,3}){3}` | algo com cara de IP |
| `(?i)senha\s*=` | `senha =`, em qualquer caixa |

A busca `/` do Vim usa outra sintaxe: comece com `\v` para ficar parecida (`/\v(foo|bar)`).

## Pratique

- [ ] Ache um arquivo digitando só três letras do meio do nome
- [ ] Procure um texto só nos `.md` usando ` -- -g *.md`
- [ ] Mande uma busca para a quickfix e ande com `]q`
- [ ] Troque uma palavra em vários arquivos com `:cdo` e desfaça tudo pelo git

---

[← Registros e macros](02-registros-e-macros.md) · [Manual](../00-indice.md) · [Git →](04-git.md)
