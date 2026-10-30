# Analisar programas

[← Índice](00-indice.md)

O painel `<leader>B` mostra um binário por dentro: o que ele contém (parado) e o
que ele faz (rodando). Com um `.c`/`.cpp` aberto, o alvo é o programa que o
`<leader>r` compilou dele; `o` troca o arquivo.

> **Só rode o que é seu ou de confiança.** As ações de "Parado" nunca executam o
> arquivo. As de "Rodando" executam, e o painel pergunta antes quando o binário não
> veio do seu `<leader>r`. Programa de origem duvidosa: rode no laboratório Linux
> (container), mais abaixo.

## O que cada letra mostra

| Letra | Programa parado |
|---|---|
| `i` | resumo: tipo, sha256 e cada proteção explicada (PIE, NX, RELRO, canário) |
| `d` / `D` | desmonta uma função (`main` primeiro) / o programa inteiro |
| `c` | descompila de volta para C (radare2 ou Ghidra), Java, Python, Android, WebAssembly |
| `s` | textos dentro do arquivo, com a posição |
| `y` `S` `b` | símbolos · seções · bibliotecas que ele pede |
| `x` | editor hexadecimal: mude bytes e salve com `:w` (o original vira `.bak`) |

| Letra | Programa rodando |
|---|---|
| `g` | inicia no gdb (com o GEF: registradores, pilha e código a cada passo) |
| `t` | strace: cada chamada ao sistema (abrir arquivo, escrever, rede) |
| `l` | ltrace: cada chamada de biblioteca (`malloc`, `strcmp`, `printf`) |
| `v` | valgrind: vazamentos e acessos inválidos de memória |
| `P` | escolhe um processo já rodando: memória, arquivos abertos, anexar o gdb |

O registro do strace/ltrace/valgrind abre ao lado quando o programa termina.

**No macOS e no Windows**, `g`/`t`/`l`/`v` aparecem com "(lab Linux)": rodam num
container Debian que já traz essas ferramentas (precisa do Docker; o `:DevCheck`
instala). Fonte `.c`/`.cpp` é compilado lá dentro.

## Receita: do seu código ao binário

O jeito mais rápido de aprender a ler assembly é ler o do **seu** código.

1. Escreva um `.c` pequeno com duas funções e um `if`.
2. `<leader>rP` → **Análise** (sem otimização, sem PIE: endereços fixos e fáceis de seguir).
3. `<leader>rf` para compilar e rodar.
4. `<leader>B`:
   - `i`: veja quais proteções ficaram **desligadas** e o porquê de cada uma;
   - `d` → `main`: ache o seu `if` (um `cmp` seguido de um salto `je`/`jne`);
   - `c`: o descompilador reconstrói o C. Compare com o original: o que se perdeu? (nomes de variáveis locais, tipos)
5. Troque o perfil para **Release** e repita: a função pequena pode **sumir** (virou parte do `main`).

## Receita: um "crackme" seu

```c
#include <stdio.h>
#include <string.h>
int main(void) {
  char s[64];
  printf("senha: ");
  if (!fgets(s, sizeof s, stdin)) return 1;
  s[strcspn(s, "\n")] = 0;
  puts(strcmp(s, "abacaxi42") == 0 ? "entrou" : "negado");
}
```

Compile no perfil Análise e finja que não sabe a senha:

1. `<leader>B` → `s`: a senha aparece entre os textos. **Lição:** texto fixo no binário não é segredo.
2. `l` (ltrace) e digite qualquer coisa: o registro mostra `strcmp("qualquer", "abacaxi42")`.
3. `g` (gdb): `break strcmp`, `run`, e olhe os registradores `rdi`/`rsi` (os dois textos comparados).
4. `x` (hex): ache o texto `negado` e troque por `nao!!!` (mesmo tamanho). `:w`, rode: a mensagem mudou. O original ficou em `.bak`.

Depois, melhore o programa (guardar só o hash da senha) e veja o `s` não entregar mais nada.

## Receita: vazamento de memória

```c
#include <stdlib.h>
#include <string.h>
int main(void) {
  char *p = malloc(32);
  strcpy(p, "oi");
  return 0; // esqueceu o free
}
```

- `<leader>B` → `v` (valgrind): o registro diz `definitely lost: 32 bytes in 1 blocks`
  e a linha do `malloc`.
- Compare com o `<leader>rx` (sanitizer): mesma conclusão, outro caminho. O
  sanitizer precisa recompilar; o valgrind roda o binário como está.

## Receita: o que um programa faz no sistema

1. Pegue um programa que lê um arquivo de configuração e acessa a rede (um seu, ou `curl`).
2. `<leader>B` → `t` (strace).
3. No registro: `openat` mostra **cada arquivo** que ele tentou abrir (inclusive os
   que não existem), `connect` mostra **para onde** ele conectou, `write(1, …)` é o que saiu na tela.

Ótimo para descobrir "de onde esse programa tira a configuração" sem ler o código.

## Receita: programa que já está rodando

1. Rode um programa que fica aberto (um servidor, um jogo).
2. `<leader>B` → `P` → escolha o processo.
3. Veja mapas de memória, bibliotecas carregadas, arquivos abertos; anexe o gdb ou o
   debugger do Neovim (breakpoints no fonte).

No Ubuntu/Mint, o kernel só deixa anexar a processos filhos: o painel explica e
oferece o `sudo` só naquele comando.

## Outros formatos

| Arquivo | `c` usa |
|---|---|
| `.jar` / `.class` | CFR (fonte Java) ou `javap` |
| `.pyc` | `pycdc` ou `dis` |
| `.apk` / `.dex` | jadx |
| `.wasm` | `wasm-decompile` / `wasm2wat` |

## Ideias para mostrar

Escreva um **relatório de análise** em markdown (a tabela fica desenhada no editor):

| Item | Achado | Como vi |
|---|---|---|
| Proteções | sem PIE, sem canário | `<leader>B` → `i` |
| Senha | texto fixo `abacaxi42` | `s` |
| Comparação | `strcmp` com a entrada | `l` (ltrace) |
| Correção | hash em vez de texto | `s` não acha mais |

Um repositório com 3 ou 4 relatórios desses ("crackme", "vazamento", "o que o
programa X faz no sistema") mostra raciocínio, não só código.
