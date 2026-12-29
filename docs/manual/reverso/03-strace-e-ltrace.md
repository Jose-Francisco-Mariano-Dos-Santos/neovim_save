# strace e ltrace

[← Manual](../00-indice.md) · Guia: [Analisar programas](../../guias/04-analisar-programas.md#receita-o-que-um-programa-faz-no-sistema)

> [!NOTE]
> **strace** mostra o que o programa pede ao **kernel** (arquivos, rede, processos).
> **ltrace** mostra o que ele pede às **bibliotecas** (`malloc`, `strcmp`). No painel
> `<leader>B` são `t` e `l`; aqui estão as opções para usar no terminal.

> [!WARNING]
> O strace (e o ltrace) **executa** o programa de verdade, com as suas permissões. Arquivo de
> origem duvidosa só numa máquina virtual sem rede: o laboratório em container do
> `<leader>B` não isola. Comece por [Binário parado](01-binario-parado.md).

## strace: escolher o que ver

Sem filtro sai muita coisa. `-e trace=` corta:

| Filtro | Mostra |
|---|---|
| `-e trace=%file` | tudo que recebe um caminho: abrir, renomear, apagar |
| `-e trace=%network` | `socket`, `connect`, `sendto`… |
| `-e trace=%process` | `fork`, `execve`, `exit` |
| `-e trace=%memory` | `mmap`, `brk` |
| `-e trace=openat,read` | só essas |
| `-P /etc/passwd` | só o que toca nesse caminho |
| `-Z` / `-z` | só o que **falhou** / só o que deu certo |

## strace: opções que mudam tudo

| Opção | Faz |
|---|---|
| `-f` | segue os processos filhos e as threads (quase sempre use) |
| `-o saida.txt` | grava num arquivo, sem misturar com a tela |
| `-ff -o saida` | um arquivo por processo |
| `-y` / `-yy` | mostra o caminho / o endereço de rede no lugar do número do descritor |
| `-s 200` | textos de até 200 caracteres (o padrão é 32) |
| `-tt` / `-T` | hora de cada chamada / quanto demorou |
| `-k` | a pilha: **quem no programa** fez a chamada |
| `-c` | só o resumo: quantas, quanto tempo, quantos erros |
| `-p 1234` | entra num processo que já roda |

## Ler uma linha

```text
openat(AT_FDCWD, "/etc/app.conf", O_RDONLY) = -1 ENOENT (No such file or directory)
```

Função, argumentos e, depois do `=`, o resultado. `-1` é erro, e o nome diz qual:

| Erro | Quer dizer |
|---|---|
| `ENOENT` | não existe |
| `EACCES` | sem permissão |
| `ECONNREFUSED` | ninguém escutando naquela porta |
| `ETIMEDOUT` | não respondeu (firewall?) |
| `EADDRINUSE` | porta já ocupada |
| `EAGAIN` | nada agora, tente depois (normal em programa assíncrono) |

## Perguntas e respostas

| Pergunta | Comando |
|---|---|
| de onde ele lê a configuração? | `strace -f -e trace=%file prog 2>&1 \| grep -i conf` |
| por que diz só "erro ao iniciar"? | `strace -f -Z prog` e leia o fim |
| com quem ele conversa? | `strace -f -yy -e trace=%network prog` |
| por que está travado? | `strace -f -p PID`: a última linha é onde ele espera |
| o que está lento? | `strace -f -T -tt -o s.txt prog` e procure os `<…>` altos |
| o que ele escreve num arquivo ou socket? | `strace -f -s 500 -yy -e trace=write prog` |

| Travado em | Espera |
|---|---|
| `futex(…)` | outra thread: possível *deadlock* (veja `thread apply all bt` no [gdb](02-gdb-e-gef.md)) |
| `read(0, …)` | você digitar algo |
| `connect(…)` / `recvfrom(…)` | a rede |
| `wait4(…)` | um processo filho terminar |

## Simular falhas

O strace faz uma chamada **falhar de propósito**, para testar o tratamento de erro:

```sh
strace -f -e inject=openat:error=EACCES:when=5 ./prog      # a 5ª abertura falha
strace -f -e inject=write:error=ENOSPC:when=3+ ./prog      # disco cheio da 3ª em diante
strace -f -e inject=connect:delay_enter=2000000 ./prog     # 2 s de atraso
```

> [!TIP]
> Sem encher o disco nem derrubar a rede, você descobre se o programa avisa direito
> ou perde dados em silêncio.

## ltrace

| Comando | Faz |
|---|---|
| `ltrace ./prog` | cada chamada de biblioteca |
| `ltrace -e malloc+free ./prog` | só essas duas |
| `ltrace -e strcmp -s 200 ./prog` | comparações de texto, sem cortar |
| `ltrace -c ./prog` | resumo por função |
| `ltrace -S ./prog` | junto com as chamadas ao kernel |
| `ltrace -f -o l.txt ./prog` | segue os filhos e grava |

> [!WARNING]
> O ltrace não mostrou nada? Muitas distribuições ligam tudo na carga
> (`-z now`) e aí ele não enxerga. Recompile com `-no-pie -Wl,-z,lazy` (o perfil
> Análise já faz) ou use `break função` no gdb. Programa estático também não aparece.

## Quando não usar

Os dois deixam o programa **muito** mais lento (cada chamada para duas vezes). Em
produção, use por poucos segundos, com filtro.

## Pratique

- [ ] Descubra que arquivos de configuração o `git status` lê
- [ ] Faça um programa seu falhar com `inject` e veja se a mensagem ajuda
- [ ] Compare `strace -c` lendo um arquivo byte a byte e em blocos

---

[← gdb e GEF](02-gdb-e-gef.md) · [Manual](../00-indice.md) · [valgrind →](04-valgrind.md)
