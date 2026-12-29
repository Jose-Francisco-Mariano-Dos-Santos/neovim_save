# gdb e GEF

[← Manual](../00-indice.md) · Guia: [Analisar programas](../../guias/04-analisar-programas.md)

> [!NOTE]
> `<leader>B` → `g` abre o gdb com o **GEF**, que redesenha registradores, código e
> pilha a cada parada. Compile no perfil **Análise** (`<leader>rP`) para ver o fonte.

> [!WARNING]
> O gdb **executa** o programa de verdade, com as suas permissões. Arquivo de
> origem duvidosa só numa máquina virtual sem rede: o laboratório em container do
> `<leader>B` não isola. Comece por [Binário parado](01-binario-parado.md).

## O essencial

| Comando | Curto | Faz |
|---|---|---|
| `run arg1 < entrada.txt` | `r` | começa, com argumentos e entrada |
| `start` | | começa e para no `main` |
| `break main` · `break a.c:42` · `break *0x401136` | `b` | para na função · na linha · no endereço |
| `continue` | `c` | segue |
| `next` / `step` | `n` / `s` | próxima linha / entrando nas funções |
| `nexti` / `stepi` | `ni` / `si` | o mesmo, por **instrução** |
| `finish` | `fin` | roda até a função voltar e mostra o retorno |
| `until 50` | `u` | roda até a linha 50 (sai de laços) |
| `backtrace` | `bt` | quem chamou quem (`bt full` traz as variáveis) |
| `frame 2` · `up` · `down` | `f` | muda de função na pilha |
| `quit` | `q` | sai |

`Enter` vazio repete o último comando.

## Ver valores

`print` mostra uma expressão; `x` mostra memória crua.

| Comando | Mostra |
|---|---|
| `p total` · `p *ptr` · `p v[3]@5` | valor · o que o ponteiro aponta · 5 itens a partir do 3 |
| `p/x n` · `p/t n` · `p/c n` | em hexadecimal · binário · caractere |
| `ptype struct pedido` | a definição do tipo (`ptype /o` traz posições e buracos) |
| `info locals` · `info args` | variáveis · parâmetros |
| `info registers` | registradores (`p $rax` mostra um) |
| `display/i $pc` | mostra a cada parada |

**O comando `x`:** `x/` + quantidade + formato + tamanho.

| Exemplo | Mostra |
|---|---|
| `x/s $rdi` | texto apontado por `rdi` |
| `x/16xb p` | 16 bytes |
| `x/8gx $rsp` | 8 valores de 64 bits da pilha |
| `x/10i $pc` | as próximas 10 instruções |

| Formato | | Tamanho | |
|---|---|---|---|
| `x` hexadecimal | `d` decimal | `b` 1 byte | `h` 2 |
| `s` texto | `i` instrução | `w` 4 | `g` 8 |

## Parar só quando interessa

| Comando | Para quando |
|---|---|
| `break soma if x > 100` | a condição vale |
| `condition 2 i == 731` | acrescenta condição ao breakpoint 2 |
| `ignore 2 500` | pula as 500 primeiras vezes |
| `watch saldo` | alguém **escreve** em `saldo` |
| `rwatch saldo` | alguém lê |
| `watch -l p->saldo` | vigia o endereço, mesmo saindo da função |
| `catch throw` | uma exceção de C++ é lançada |
| `catch syscall openat` | o programa abre um arquivo |
| `tbreak main` | uma vez só |

**Automatizar um breakpoint** (vira um registro, sem parar):

```text
break strcmp
commands
  silent
  printf "%s | %s\n", $rdi, $rsi
  continue
end
```

> [!TIP]
> Descobrir **em qual volta** algo quebra: `break laco`, `ignore 1 99999`, `run`.
> Quando cair, `info breakpoints` diz quantas vezes passou. Rode de novo com
> `ignore 1 N-1` e você para na volta exata.

## Mudar o programa rodando

| Comando | Faz |
|---|---|
| `set var total = 0` | muda uma variável |
| `set $rax = 1` | muda um registrador |
| `call dobro(21)` | chama uma função do programa |
| `return 0` | sai da função agora com esse valor |
| `jump 42` | continua da linha 42 |

## Voltar no tempo

```text
start
record
continue
reverse-next
reverse-continue
```

Depois de `record`, os comandos `reverse-*` andam para trás. É lento e gasta memória:
ligue perto do problema. Programas que usam AVX podem não gravar.

## Threads, processos e core dumps

| Comando | Faz |
|---|---|
| `info threads` · `thread 3` | lista · muda |
| `thread apply all bt` | pilha de todas: o primeiro passo num **travamento** |
| `set scheduler-locking on` | só a thread atual anda |
| `set follow-fork-mode child` | segue o filho depois do `fork` |
| `gdb prog core` | abre a queda gravada; comece por `bt full` |
| `gcore` | grava um core do processo sem matá-lo |

## O que o GEF acrescenta

| Comando | Mostra |
|---|---|
| `context` | redesenha a tela |
| `vmmap` | mapa de memória com permissões |
| `telescope $rsp` | a pilha, seguindo cada ponteiro até o valor |
| `checksec` | proteções do programa |
| `got` | tabela de funções das bibliotecas |
| `heap chunks` · `heap bins` | blocos do `malloc` · listas de livres |
| `search-pattern texto` | procura na memória (também `grep`) |
| `xinfo endereço` | a que região um endereço pertence |
| `registers` | registradores seguindo ponteiros |

## Receita: programa que cai

1. `<leader>B` → `g`, `run` com a mesma entrada.
2. Parou em `SIGSEGV`: `bt` mostra o caminho até lá.
3. `up` até o primeiro quadro que é código **seu**.
4. `info locals`: algum ponteiro `0x0` ou com lixo?
5. Valor já chegou errado? `watch -l variavel`, `run` de novo, e o gdb para em quem estragou.

## Pratique

- [ ] Pare num laço na volta 50, com condição
- [ ] Descubra com `watch` quem muda uma variável
- [ ] Mostre a pilha com `telescope` e ache o endereço de retorno

---

[← Binário parado](01-binario-parado.md) · [Manual](../00-indice.md) · [strace e ltrace →](03-strace-e-ltrace.md)
