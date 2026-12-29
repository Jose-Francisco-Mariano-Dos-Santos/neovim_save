# Depurador: parar no lugar certo

[← Manual](../00-indice.md) · Guia: [Projetos](../../guias/02-projetos.md#depurar)

> [!NOTE]
> O básico (`<leader>db`, `<leader>dc`) está no guia. Aqui está o que evita apertar
> "continuar" 500 vezes: condições, logpoints, a pilha e o console.

## Todos os atalhos

| Atalho | Faz |
|---|---|
| `<leader>db` / `<leader>dB` | breakpoint / breakpoint **com condição** |
| `<leader>dc` | começa ou continua |
| `<leader>dC` | roda até a linha do cursor, sem marcar nada |
| `<leader>dO` / `<leader>di` / `<leader>do` | próxima linha / entra na função / sai dela |
| `<leader>dk` / `<leader>dj` | sobe / desce na pilha de chamadas |
| `<leader>dg` | pula para a linha do cursor **sem executar** o que está no meio |
| `<leader>de` | avalia a expressão (ou a seleção) |
| `<leader>dw` | valor sob o cursor numa janelinha |
| `<leader>dr` | console (REPL) do programa parado |
| `<leader>du` | mostra / esconde o painel |
| `<leader>dl` | repete a última sessão |
| `<leader>da` | começa pedindo argumentos |
| `<leader>dP` / `<leader>dt` | pausa um programa que está rodando / encerra |
| `<leader>td` | depura o teste mais próximo do cursor |

## Breakpoint com condição

`<leader>dB` pede uma expressão **na linguagem do programa**. Ele só para quando ela for verdadeira.

| Situação | Condição |
|---|---|
| o bug aparece só no item 731 | `i == 731` |
| um cliente específico | `pedido.clienteId === 42` |
| ponteiro nulo | `p == nullptr` |
| valor impossível | `total < 0` |

**Parar só na centésima vez, ou só registrar:** pela linha de comando:

```vim
:lua require("dap").set_breakpoint(nil, "100")
:lua require("dap").set_breakpoint(nil, nil, "i={i} total={total}")
```

A segunda é um **logpoint**: escreve no console e segue sem parar. É um `printf` que
não precisa recompilar nem apagar depois.

`:lua require("dap").list_breakpoints()` põe todos na quickfix (`]q` / `[q` andam) e
`:lua require("dap").clear_breakpoints()` apaga todos.

## Subir na pilha

O erro aparece numa função, mas a causa costuma estar em quem a chamou.

1. Parou no erro: olhe as variáveis.
2. `<leader>dk` sobe para quem chamou, com as variáveis **daquele** ponto.
3. Repita até achar onde o valor ficou errado. `<leader>dj` desce.

## O console

Com o programa parado, `<leader>dr` abre o REPL:

| Digite | Para |
|---|---|
| `total * 2` | calcular com os valores de agora (em C, C++ e Rust: `?total * 2`) |
| `itens.length` | consultar sem mexer no código |
| `.scopes` · `.frames` · `.threads` | variáveis · pilha · threads |
| `.help` | todos os comandos |

Em C, C++ e Rust (codelldb) o console espera **comandos do LLDB**; por isso uma expressão
precisa do `?` na frente. Sem ele aparece `'total' is not a valid command`.

| Comando | Faz |
|---|---|
| `watchpoint set variable saldo` | para quando **alguém escrever** em `saldo` |
| `memory read --size 1 --count 32 p` | 32 bytes a partir de `p` |
| `expression saldo = 0` | muda o valor e continua o teste |
| `thread backtrace all` | pilha de todas as threads |

> [!TIP]
> "Quem está mudando essa variável?" é caso de *watchpoint*, não de breakpoint.

## Método para achar um bug

- [ ] Reproduza com a **menor** entrada possível e salve em `<leader>rI`
- [ ] Escreva o que você espera em um ponto do meio
- [ ] Pare ali: o valor já está errado? O bug está antes. Está certo? Está depois
- [ ] Repita no meio da metade que sobrou
- [ ] Achou: escreva um teste que falha, corrija, veja passar

## Pratique

- [ ] Pare num laço só quando `i` valer um número que você escolheu
- [ ] Troque um `print` por um logpoint
- [ ] Num erro, suba na pilha até a função que passou o valor errado

---

[← Terminal e shell](../editor/06-terminal.md) · [Manual](../00-indice.md) · [CMake e testes →](02-cmake-e-testes.md)
