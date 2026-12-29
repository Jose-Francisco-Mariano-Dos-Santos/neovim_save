# Desempenho: medir antes de mexer

[← Manual](../00-indice.md) · Guia: [C e C++](../../guias/03-cpp.md)

> [!NOTE]
> A intuição erra sobre o que é lento. A ordem é: **medir → achar o ponto → mudar uma
> coisa → medir de novo**. Meça sempre no perfil **Release** (`<leader>rP`).

## Que ferramenta usar

| Pergunta | Ferramenta |
|---|---|
| quanto demora, no total? | `time`, hyperfine |
| em que função? | `perf`, [callgrind](../reverso/04-valgrind.md#callgrind-onde-o-tempo-vai) |
| é CPU ou espera? | `time`: compare `real` com `user` + `sys` |
| é o disco ou a rede? | [`strace -c`](../reverso/03-strace-e-ltrace.md) |
| é memória demais? | [massif](../reverso/04-valgrind.md#massif-quem-usa-a-memória) |

| `time` mostra | Significa |
|---|---|
| `user` perto de `real` | gasta CPU: vale otimizar o código |
| `real` muito maior | **espera** disco, rede ou trava: otimizar a conta não ajuda |
| `user` maior que `real` | usa vários núcleos |
| `sys` alto | muitas chamadas ao kernel: leituras pequenas demais |

## Comparar duas versões

```sh
hyperfine --warmup 3 './antigo dados.txt' './novo dados.txt'
```

Ele repete, mostra média e desvio e diz qual ganhou. Uma única medida não prova nada.

## perf (Linux)

| Comando | Faz |
|---|---|
| `perf stat ./prog` | ciclos, instruções, falhas de cache e de previsão |
| `perf record -g ./prog` | grava onde o tempo vai |
| `perf report` | lista as funções, da mais cara para a menos |
| `perf annotate` | a linha e a instrução |
| `perf top -p PID` | ao vivo, num programa rodando |

Compile com `-O2 -g -fno-omit-frame-pointer`, para a pilha sair completa. "Permission
denied"? `sudo sysctl kernel.perf_event_paranoid=1` vale até reiniciar.

## Onde o ganho costuma estar

| Ordem | Troque | Ganho típico |
|---:|---|---|
| 1 | o algoritmo (laço dentro de laço → tabela hash) | enorme, cresce com os dados |
| 2 | trabalho repetido (consulta dentro do laço → uma só) | grande |
| 3 | muitas alocações pequenas (`reserve`, reutilizar) | médio |
| 4 | lista ligada → vetor contíguo (cache) | médio |
| 5 | instruções e opções do compilador | pequeno |

> [!TIP]
> Se uma função gasta 5% do tempo, deixá-la **infinitamente** rápida só ganha 5%.
> Comece pela maior fatia do `perf report`.

## O compilador

| Opção | Faz |
|---|---|
| `-O2` | o normal para entregar |
| `-O3` | tenta mais; às vezes piora: meça |
| `-march=native` | usa tudo do **seu** processador; pode não rodar em outro |
| `-flto` | otimiza entre arquivos |
| `-fopt-info-vec-missed` | (gcc) diz por que não vetorizou |

`<leader>rA` mostra o assembly: a função sumiu (*inline*)? O laço usa registradores
`xmm`/`ymm` (vetorizou)?

> [!WARNING]
> Num teste pequeno, o compilador pode **apagar** a conta cujo resultado ninguém usa,
> e o tempo fica zero. Imprima ou retorne o resultado.

## Pratique

- [ ] Rode um programa com `time` e diga se ele gasta CPU ou espera
- [ ] Compare os perfis Padrão e Release com a mesma entrada
- [ ] Ache a função mais cara antes de mudar qualquer linha

---

[← CMake e testes](02-cmake-e-testes.md) · [Manual](../00-indice.md) · [Python →](04-python.md)
