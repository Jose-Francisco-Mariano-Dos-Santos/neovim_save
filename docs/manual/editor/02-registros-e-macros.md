# Registros, macros e repetição

[← Manual](../00-indice.md) · Guia: [Primeiros passos](../../guias/01-primeiros-passos.md)

> [!NOTE]
> Se você vai fazer a mesma coisa mais de duas vezes, o editor faz por você. Do mais
> simples ao mais forte: `.` → `:g` → macro.

## O ponto

`.` repete a última **mudança** inteira (verbo, objeto e texto digitado).

**Trocar só algumas ocorrências de um nome:**

1. `*` na palavra; `N` volta para a primeira.
2. `cgn`, digite o nome novo, `Esc`.
3. `.` troca a próxima; `n` pula uma sem trocar.

`gn` é "a próxima ocorrência da busca", por isso funciona com `.` sem selecionar nada.

## Registros

Tudo que você copia ou apaga vai para um registro. `"` + letra escolhe qual.

| Registro | Guarda |
|---|---|
| `"a` … `"z` | o que você quiser: `"ayy` copia a linha para `a`, `"ap` cola |
| `"A` … `"Z` | o mesmo registro, **acrescentando** no fim |
| `"0` | a última **cópia** (apagar algo não estraga) |
| `"1` … `"9` | as últimas linhas apagadas |
| `"_` | lixo: `"_dd` apaga sem mexer no que foi copiado |
| `"+` | área de transferência do sistema |
| `"/` | a última busca |
| `"%` | nome do arquivo atual |

| No modo de inserção | Faz |
|---|---|
| `<C-r>0` | cola a última cópia sem sair da inserção |
| `<C-r>=` | calcula: `<C-r>=1024*8` + `<CR>` escreve `8192` |

`<leader>s"` mostra tudo que está guardado.

> [!TIP]
> Copiou, apagou outra coisa e o `p` colou o errado? A cópia está em `"0p`.

## Macros

Uma macro grava as teclas e repete.

| Tecla | Faz |
|---|---|
| `qa` | começa a gravar no registro `a` |
| `q` | para de gravar |
| `@a` | executa · `@@` repete a última |
| `20@a` | executa 20 vezes (para sozinha no primeiro erro) |
| `:'<,'>normal @a` | executa em cada linha selecionada |

**Exemplo: CSV para SQL.** De `ana,30` para `INSERT INTO p VALUES ('ana', 30);`

1. Cursor na primeira linha, `qa`.
2. `0` e `IINSERT INTO p VALUES ('` e `Esc`.
3. `f,` e `s', ` e `Esc`; depois `A);` e `Esc`.
4. `j` e `q`.
5. `100@a`.

**Três regras para a macro não quebrar:**

- comece com `0`, para não depender da coluna;
- use `f`, `w` e objetos no lugar de contar com `l`;
- termine indo para a próxima linha (`j`).

**Corrigir uma macro** sem gravar de novo: `"ap` cola as teclas numa linha, você
edita, e `0"ay$` guarda de volta.

## O comando global

`:g/padrão/comando` executa um comando em toda linha que combina; `:v` nas que **não** combinam.

| Comando | Faz |
|---|---|
| `:g/console\.log/d` | apaga as linhas com `console.log` |
| `:v/ERROR/d` | deixa só as linhas com `ERROR` (ótimo num log) |
| `:g/TODO/t$` | copia todos os TODO para o fim do arquivo |
| `:g/^$/d` | tira as linhas vazias |
| `:g/^import/m0` | leva os imports para o topo (na ordem inversa) |
| `:g/func/normal @a` | roda a macro `a` em cada linha com `func` |

## Substituir

| Comando | Faz |
|---|---|
| `:%s/velho/novo/g` | no arquivo inteiro |
| `:%s/velho/novo/gc` | perguntando uma a uma |
| `:'<,'>s/a/b/g` | só na seleção |
| `:%s/\<id\>/uid/g` | só a palavra inteira |
| `:%s/\v(\w+), (\w+)/\2 \1/` | troca a ordem de dois grupos (`\v` = regex sem tanta barra) |
| `:%s//novo/g` | reaproveita a última busca |
| `:%s/\s\+$//e` | tira espaço no fim das linhas |

## Filtrar com programas de fora

O texto do editor passa por qualquer comando do sistema:

| Comando | Faz |
|---|---|
| `:%!sort -u` | ordena e tira repetidas |
| `:%!python3 -m json.tool` | formata um JSON |
| `:'<,'>!column -t` | alinha a seleção em colunas |
| `:r !date` | escreve a saída do comando no arquivo |
| `:w !sh` | roda as linhas do arquivo no shell |

> [!WARNING]
> `:w !sh` (com espaço) executa de verdade. `:w!sh` (sem espaço) grava num arquivo
> chamado `sh`.

## Pratique

- [ ] Troque 3 de 5 ocorrências de um nome com `cgn`, `.` e `n`
- [ ] Grave uma macro que transforma cinco linhas em itens de lista e rode com `4@a`
- [ ] Cole algo com `"0p` depois de ter apagado outra coisa
- [ ] Ordene uma lista com `:'<,'>!sort -u`

---

[← Mover e editar](01-mover-e-editar.md) · [Manual](../00-indice.md) · [Buscar e trocar →](03-buscar-e-trocar.md)
