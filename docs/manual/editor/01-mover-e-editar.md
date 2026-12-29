# Mover e editar

[← Manual](../00-indice.md) · Guia: [Primeiros passos](../../guias/01-primeiros-passos.md)

> [!NOTE]
> O Vim é uma **língua**: verbo + quantidade + objeto. Aprender 5 verbos e 10 objetos
> dá 50 comandos, sem decorar nenhum. Esta página ensina a gramática.

## A gramática

| Parte | Exemplos | Lê-se |
|---|---|---|
| **verbo** | `d` apagar · `c` trocar · `y` copiar · `>` recuar · `gu`/`gU` minúsculas/maiúsculas · `gc` comentar | o que fazer |
| **movimento** | `w` palavra · `$` fim da linha · `}` parágrafo · `/texto` · `]f` próxima função | até onde |
| **objeto** | `iw` palavra · `i"` entre aspas · `ip` parágrafo · `it` dentro da tag | em quê |

| Você digita | Acontece |
|---|---|
| `ciw` | troca a palavra inteira, com o cursor em qualquer letra dela |
| `di"` | apaga o texto entre as aspas |
| `yi(` | copia os argumentos da chamada |
| `ca{` | troca o bloco e as próprias chaves |
| `dt,` | apaga até a próxima vírgula (sem ela) |
| `d/fim` + `<CR>` | apaga até a palavra "fim" |
| `gcip` | comenta o parágrafo |
| `gUiw` | palavra em MAIÚSCULAS |
| `>ip` | recua o parágrafo |

> [!TIP]
> `i` (*inner*) pega só o conteúdo; `a` (*around*) leva junto as aspas, os parênteses
> ou o espaço. Para apagar uma palavra da frase use `daw`: não sobra espaço duplo.

## Movimentos

### Na linha

| Tecla | Vai para |
|---|---|
| `w` / `b` / `e` | começo da próxima / começo da anterior / fim da palavra |
| `W` / `B` / `E` | o mesmo, contando `foo.bar(x)` como uma palavra só |
| `0` / `^` / `$` | coluna zero / primeiro caractere / fim |
| `f)` / `t)` | até o próximo `)` / logo antes dele |
| `;` / `,` | repete o último `f`/`t` para a frente / para trás |
| `%` | parêntese, colchete ou chave que faz par |

### No arquivo

| Tecla | Vai para |
|---|---|
| `gg` / `G` / `42G` | começo / fim / linha 42 |
| `{` / `}` | parágrafo anterior / próximo |
| `<C-d>` / `<C-u>` | meia tela para baixo / para cima |
| `zz` `zt` `zb` | põe a linha atual no meio / em cima / embaixo da tela |
| `*` / `#` | próxima / anterior ocorrência da palavra sob o cursor |

### No código (tree-sitter)

| Tecla | Vai para |
|---|---|
| `]f` / `[f` | começo da próxima / anterior função (`]F` = o fim dela) |
| `]c` / `[c` | próxima / anterior classe |
| `]a` / `[a` | próximo / anterior parâmetro |
| `]i` / `[i` | borda de baixo / de cima do bloco recuado |
| `]d` / `]e` / `]w` | próximo aviso qualquer / só erro / só alerta |
| `]h` / `[h` | próximo / anterior trecho alterado no git |

Os movimentos também servem de alvo: `d]f` apaga daqui até a próxima função.

## Voltar para onde estava

| Tecla | Volta para |
|---|---|
| `<C-o>` / `<C-i>` | posição anterior / seguinte na lista de saltos (entre arquivos) |
| `g;` / `g,` | lugar da última / próxima **edição** |
| `` `` `` | antes do último salto |
| `gi` | onde você parou de digitar, já no modo de inserção |
| `gv` | refaz a última seleção visual |
| `ma` … `` `a `` | marca um ponto com a letra `a` e volta nele (`A` maiúsculo vale entre arquivos) |

`<leader>sj` lista os saltos e `<leader>sm` lista as marcas.

## Seleção visual

| Tecla | Seleciona |
|---|---|
| `v` / `V` / `<C-v>` | caracteres / linhas / **bloco** (coluna) |
| `o` | troca a ponta que se move |
| `J` | junta as linhas selecionadas |

**Editar várias linhas de uma vez, em coluna:**

1. `<C-v>` no começo da coluna e `j` até a última linha.
2. `I` para escrever antes, ou `$A` para escrever no fim de cada uma.
3. Digite e aperte `Esc`: o texto aparece em todas.

**Numerar uma lista:** escreva `0.` em cinco linhas, selecione com `V` e aperte
`g<C-a>`: vira `1.` a `5.`.

## Desfazer sem medo

| Tecla | Faz |
|---|---|
| `u` / `<C-r>` | desfaz / refaz |
| `<leader>su` | **árvore** do desfazer: recupera até o que você desfez e reescreveu por cima |
| `:earlier 10m` | o arquivo como estava há 10 minutos (`:later 10m` avança) |

## Pratique

- [ ] Troque uma string com `ci"` sem levar o cursor até as aspas
- [ ] Apague um argumento de função com `dt,`
- [ ] Comente uma função inteira: `V]Fgc`
- [ ] Ande por um arquivo só com `]f` e `[f`
- [ ] Escreva `;` no fim de 4 linhas usando `<C-v>` e `$A`

---

[Manual](../00-indice.md) · [Registros e macros →](02-registros-e-macros.md)
