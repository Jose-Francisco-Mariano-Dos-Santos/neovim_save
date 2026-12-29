# Analisar programas

[← Índice](00-indice.md)

> [!NOTE]
> **Você vai precisar:** `:DevCheck` grupo **Engenharia reversa** (binutils, file, xxd,
> radare2, patchelf, cfr; strace/ltrace/GEF no Linux). No macOS/Windows, Docker para o laboratório.
> **No fim você sabe:** ver o que um binário contém sem executá-lo, acompanhar o que
> ele faz rodando (chamadas ao sistema, biblioteca, memória), descompilar e mudar bytes.

O painel `<leader>B` (também `:Reverso [arquivo]`) mostra um binário por dentro: o
que ele contém (parado) e o que ele faz (rodando). No topo aparecem o tipo
(descoberto pelos primeiros bytes), o tamanho, a saída do `file` e as proteções.

**Qual arquivo ele analisa:** o arquivo aberto, se for um binário; com um `.c`/`.cpp`
aberto, o programa que o `<leader>r` compilou dele; senão, pergunta. `o` troca o arquivo.

> [!WARNING]
> **Só rode o que é seu ou de confiança.** As ações de "Parado" nunca executam o
> arquivo. As de "Rodando" executam, e o painel pergunta antes (com "Não" na frente)
> quando o binário não veio do seu `<leader>r`. Programa de origem duvidosa: só numa
> **máquina virtual** sem rede. O laboratório em container, mais abaixo, não isola o bastante.

## O que cada letra mostra

| Letra | Programa parado (nada aqui executa o arquivo) |
|---|---|
| `i` | resumo: tipo, sha256 e cada proteção explicada (PIE, NX, RELRO, canário, fortify, símbolos) |
| `d` / `D` | desmonta uma função (`main` primeiro na lista) / o programa inteiro (`objdump`, sintaxe Intel) |
| `c` | descompila de volta para C (radare2 ou Ghidra), Java, Python, Android, WebAssembly |
| `s` | textos dentro do arquivo, com a posição (offset) |
| `y` `S` `b` | símbolos (`nm`) · seções (`readelf`) · bibliotecas que ele pede (lidas do arquivo, sem executar) |
| `x` | editor hexadecimal: mude bytes e salve com `:w` (o original vira `.bak`, que nunca é trocado; recompilou o programa? a cópia nova vai para `.bak2`, `.bak3`…) |
| `p` | `patchelf`: ver ou trocar o carregador (`ld.so`) e o rpath de um ELF, também com `.bak` |

| Letra | Programa rodando |
|---|---|
| `g` | inicia no gdb (com o GEF: registradores, pilha e código a cada passo) |
| `t` | strace: cada chamada ao sistema (abrir arquivo, escrever, rede) |
| `l` | ltrace: cada chamada de biblioteca (`malloc`, `strcmp`, `printf`) |
| `v` | valgrind: vazamentos e acessos inválidos de memória |
| `P` | escolhe um processo seu já rodando (detalhes abaixo) |

O registro do strace/ltrace/valgrind abre ao lado quando o programa termina.

### Proteções, em uma frase cada

| Proteção | O que impede |
|---|---|
| **PIE** | o programa carrega em endereço aleatório a cada execução: endereços fixos não servem para um ataque |
| **NX** | a pilha não executa código: injetar instruções num buffer não funciona |
| **RELRO** | a tabela de funções de biblioteca fica só leitura: não dá para desviar `printf` para outro lugar |
| **Canário** | um valor secreto antes do endereço de retorno: estouro de buffer é detectado antes do `return` |
| **Fortify** | troca `strcpy`/`memcpy` por versões que conferem o tamanho |
| **Símbolos** | sem eles (`strip`), os nomes das funções somem e a análise fica mais difícil |

### Processos rodando (`P`)

Escolha um processo seu e:
- anexe o `gdb`, ou o **debugger do Neovim** (breakpoints direto no fonte);
- rode `strace`/`ltrace` nele;
- veja memória, bibliotecas carregadas e arquivos abertos (`/proc`);
- copie uma região da memória para o editor hex;
- gere um core dump (`gcore`) ou veja as variáveis de ambiente.

No Ubuntu/Mint o kernel só deixa anexar a processos filhos (`ptrace_scope=1`), e isso
barra o gdb e o strace até num programa aberto pelo Neovim. O
painel explica e deixa escolher: `sudo` só naquele comando, ou liberar até
reiniciar (o comando aparece numa prévia antes). Nada no sistema muda sozinho.

## Descompiladores

O `c` oferece só os que servem para o tipo do arquivo e estão instalados:

| Arquivo | Opções |
|---|---|
| Código de máquina (ELF, PE, Mach-O) | **radare2**: uma função por vez, na hora (usa o r2ghidra se tiver). **Ghidra**: o programa inteiro em C, bem mais legível; leva de segundos a minutos e o resultado fica guardado enquanto o arquivo não mudar |
| `.jar` / `.class` | **CFR** (fonte Java) ou `javap` (bytecode, vem com o JDK) |
| `.pyc` | `pycdc` ou `dis` (só com a mesma versão do Python que gerou) |
| `.apk` / `.dex` | **jadx** |
| `.wasm` | `wasm-decompile` / `wasm2wat` |

Ghidra (~1 GB, precisa do JDK 21), jadx, wabt e Frida são **opcionais** no
`:DevCheck` (aparecem com `○`): instale só se for usar
([como](15-instalacao-e-manutencao.md#devcheck-o-que-falta-instalar)).

## Laboratório Linux (macOS e Windows)

valgrind, strace, ltrace e gdb+GEF só existem no Linux. No macOS e no Windows,
`g`/`t`/`l`/`v` aparecem com "(lab Linux)" e rodam num **container Debian** que já
traz essas ferramentas:

| Você analisa | O laboratório |
|---|---|
| fonte `.c`/`.cpp` | compila lá dentro no perfil Análise (`-O0`, sem PIE nem canário) |
| ELF (binário Linux) | roda direto |
| Mach-O/PE (binário do seu sistema) | procura o fonte de mesmo nome e compila; se não achar, pergunta |

A pasta do arquivo é montada no container e o registro volta para o mesmo lugar.
Precisa do Docker ou do Podman (o `:DevCheck` instala). A imagem é construída na
primeira vez (alguns minutos). Anexar a processos (`P`) continua só no Linux.

> [!WARNING]
> **O laboratório é para depurar, não para conter um vírus.** Ele tem internet, escreve na
> pasta que você montou e roda com proteções desligadas (`seccomp`, `ptrace`), porque o gdb e o
> strace precisam disso. Para algo suspeito, use uma máquina virtual sem rede e sem pasta
> compartilhada; ou fique só nas ações de "Parado", que não executam nada.

## Receita: do seu código ao binário

O jeito mais rápido de aprender a ler assembly é ler o do **seu** código.

1. Escreva um `.c` pequeno com duas funções e um `if`:

   ```c
   #include <stdio.h>
   int dobro(int x) { return x * 2; }
   int main(void) {
     int n = 7;
     if (n > 5) printf("%d e grande\n", dobro(n));
     else printf("%d e pequeno\n", n);
   }
   ```

2. `<leader>rP` → **Análise** (sem otimização, sem PIE: endereços fixos e fáceis de seguir).
3. `<leader>rf` para compilar e rodar.
4. `<leader>B`:
   - `i`: veja quais proteções ficaram **desligadas** e o porquê de cada uma;
   - `d` → `main`: ache o seu `if`: um `cmp` com 5 seguido de um salto. O salto é o **contrário** do que você escreveu: `n > 5` vira `jle` (pula para o `else` se for menor ou igual);
   - `c`: o descompilador reconstrói o C. Compare com o original: o que se perdeu? (nomes de variáveis locais, tipos)
5. Troque o perfil para **Release** e repita: a função pequena pode **sumir** (virou parte do `main`).

**Lendo as primeiras linhas de uma função (x86-64, sintaxe Intel):**

| Instrução | Significa |
|---|---|
| `push rbp` / `mov rbp, rsp` | guarda a base da pilha anterior e cria a da função |
| `sub rsp, 32` | reserva 32 bytes para variáveis locais |
| `mov DWORD PTR [rbp-4], edi` | guarda o 1º argumento (`edi`) numa variável local |
| `cmp eax, 10` / `jle .L2` | compara com 10 e pula se for menor ou igual (o seu `if`) |
| `call printf` | chama a função; o resultado volta em `eax` |
| `leave` / `ret` | desfaz a pilha e volta para quem chamou |

Argumentos chegam em `rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9`, nessa ordem (Linux/macOS).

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
   (O ltrace só enxerga programa com ligação tardia: o perfil Análise já usa `-no-pie -Wl,-z,lazy`.)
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

| Valgrind diz | Significa |
|---|---|
| `definitely lost` | memória perdida de vez: ninguém aponta mais para ela |
| `indirectly lost` | perdida porque quem apontava para ela foi perdido |
| `still reachable` | ainda tinha ponteiro no fim; em geral não é bug |
| `Invalid read/write of size N` | acesso fora do bloco (o mesmo que o sanitizer acusa) |

## Receita: o que um programa faz no sistema

1. Pegue um programa que lê um arquivo de configuração e acessa a rede (um seu, ou `curl`).
2. `<leader>B` → `t` (strace).
3. No registro: `openat` mostra **cada arquivo** que ele tentou abrir (inclusive os
   que não existem, com `ENOENT`), `connect` mostra **para onde** ele conectou,
   `write(1, …)` é o que saiu na tela.

Ótimo para descobrir "de onde esse programa tira a configuração" sem ler o código.

## Receita: programa que já está rodando

1. Rode um programa que fica aberto (um servidor, um jogo).
2. `<leader>B` → `P` → escolha o processo.
3. Veja mapas de memória, bibliotecas carregadas, arquivos abertos; anexe o gdb ou o
   debugger do Neovim (breakpoints no fonte).

## Receita: trocar a biblioteca que um programa usa

1. `<leader>B` → `b`: veja as bibliotecas que o programa pede.
2. `p` (patchelf) → rpath → aponte para uma pasta com uma versão sua da biblioteca.
3. Rode de novo: o programa carrega a sua. O `.bak` guarda o original.

## Receita: comparar o seu Java com o descompilado

Compile um `.java` seu, abra o `.class` e `<leader>B` → `c`
→ CFR. Compare o fonte gerado com o original: `for` com iterador vira `while`,
strings concatenadas viram `StringBuilder`/`invokedynamic`.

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

## Pratique

- [ ] Compile o crackme do guia e ache a senha só com a letra `s` do `<leader>B`
- [ ] Mude a comparação da senha no código e ache a diferença no assembly (`d`)
- [ ] Esqueça um `free` de propósito e chegue à linha com `v`
- [ ] Veja com `t` que arquivos um programa seu abre

> [!TIP]
> **A fundo, no manual:** [Binário parado](../manual/reverso/01-binario-parado.md) · [gdb e GEF](../manual/reverso/02-gdb-e-gef.md) · [strace e ltrace](../manual/reverso/03-strace-e-ltrace.md) · [valgrind](../manual/reverso/04-valgrind.md) · [radare2 e Ghidra](../manual/reverso/05-radare2-e-ghidra.md)

---

[← Anterior: C e C++](03-cpp.md) · [Índice](00-indice.md) · [Próximo: Web e APIs →](05-web-e-apis.md)
