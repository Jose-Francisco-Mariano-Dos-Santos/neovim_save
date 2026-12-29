# valgrind

[← Manual](../00-indice.md) · Guia: [Analisar programas](../../guias/04-analisar-programas.md#receita-vazamento-de-memória)

> [!NOTE]
> O valgrind é uma **família** de ferramentas. O `v` do `<leader>B` usa a mais famosa
> (memcheck); as outras medem memória, desempenho e threads. Compile com `-g -O0` ou `-Og`.

| Ferramenta | Responde | Fica quantas vezes mais lento |
|---|---|---:|
| `memcheck` (padrão) | há vazamento ou acesso inválido? | 10 a 30 |
| `massif` | **o que** usa tanta memória, e quando? | 10 a 20 |
| `callgrind` | em que função o tempo é gasto? | 20 a 50 |
| `cachegrind` | o acesso à memória aproveita o cache? | 20 a 50 |
| `helgrind` / `drd` | há corrida entre threads? | 20 a 100 |

## memcheck

```sh
valgrind --leak-check=full --track-origins=yes ./prog
```

| Opção | Faz |
|---|---|
| `--leak-check=full` | cada vazamento, com a pilha de quem alocou |
| `--show-leak-kinds=all` | inclui os `still reachable` |
| `--track-origins=yes` | de onde veio o valor não inicializado (mais lento) |
| `--error-exitcode=1` | sai com erro se achar algo: use nos testes e no CI |
| `--log-file=vg.%p.txt` | um relatório por processo |
| `--trace-children=yes` | segue os processos filhos |
| `--gen-suppressions=all` | escreve a regra para ignorar cada erro |
| `--suppressions=arq.supp` | usa as regras |

### O que cada mensagem quer dizer

| Mensagem | Causa comum |
|---|---|
| `Invalid read/write of size 4` | passou do fim do vetor, ou usou depois do `free` |
| `Conditional jump … depends on uninitialised value` | um `if` com variável nunca preenchida |
| `Invalid free()` | `free` duas vezes, ou de algo que não veio do `malloc` |
| `Mismatched free() / delete` | `new[]` com `delete`, `malloc` com `delete` |
| `Source and destination overlap` | `memcpy` com áreas que se cruzam: use `memmove` |

> [!TIP]
> Corrija sempre o **primeiro** erro e rode de novo. Os seguintes costumam ser consequência.

O memcheck **não** pega estouro em vetor local ou global. Para isso, `<leader>rx`
(sanitizers). Os dois se completam:

| | valgrind | sanitizer |
|---|---|---|
| precisa recompilar | não | sim |
| velocidade | 10 a 30 vezes mais lento | cerca de 2 vezes |
| variável não inicializada | sim | não (só com o MSan do clang) |
| estouro na pilha e em globais | não | sim |

## massif: quem usa a memória

```sh
valgrind --tool=massif ./prog
ms_print massif.out.12345
```

O gráfico mostra o uso ao longo do tempo, e a árvore embaixo, quem alocou no
**pico**. Uso que só sobe sem nenhum vazamento acusado? É memória guardada sem
necessidade (uma lista que nunca esvazia), e só o massif mostra.

## callgrind: onde o tempo vai

```sh
valgrind --tool=callgrind ./prog
callgrind_annotate callgrind.out.12345 | head -40
```

| Opção | Faz |
|---|---|
| `callgrind_annotate --inclusive=yes` | soma o que a função chamou |
| `callgrind_annotate --auto=yes` | custo por **linha** do fonte |
| `--toggle-collect='Loja::fechar*'` | mede só dentro dessa função |
| `kcachegrind arquivo` | o mesmo, em janela com gráfico |

Ele conta **instruções**, não segundos: o resultado se repete entre execuções e serve
para comparar antes e depois.

## helgrind: threads

```sh
valgrind --tool=helgrind ./prog
```

| Mensagem | Significa |
|---|---|
| `Possible data race` | duas threads no mesmo dado sem trava |
| `lock order violated` | uma pega A depois B, outra B depois A: pode travar |

## Junto com o gdb

```sh
valgrind --vgdb-error=0 ./prog        # espera o gdb antes de começar
# em outro terminal:
gdb ./prog -ex 'target remote | vgdb'
```

O gdb para **no momento** de cada erro do memcheck, com as variáveis à mão.

## Pratique

- [ ] Crie um vazamento de propósito e ache a linha
- [ ] Ache o mesmo erro com o valgrind e com `<leader>rx`
- [ ] Veja no massif o pico de um programa que enche uma lista

---

[← strace e ltrace](03-strace-e-ltrace.md) · [Manual](../00-indice.md) · [radare2 e Ghidra →](05-radare2-e-ghidra.md)
