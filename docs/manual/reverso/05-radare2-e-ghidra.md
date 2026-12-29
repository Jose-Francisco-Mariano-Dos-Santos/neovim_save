# radare2 e Ghidra

[← Manual](../00-indice.md) · Guia: [Analisar programas](../../guias/04-analisar-programas.md#descompiladores)

> [!NOTE]
> O `c` do `<leader>B` usa os dois para descompilar uma função. Abertos direto, eles
> deixam **navegar**: quem chama quem, quem usa este texto, renomear e anotar.

| Use | Quando |
|---|---|
| **radare2** | rápido, no terminal, scripts, alterar bytes |
| **Ghidra** | entender um programa grande com calma, em C legível |

## radare2: a lógica dos comandos

`r2 -A prog` abre e analisa. Cada letra especializa a anterior, e `?` ajuda em qualquer ponto:

| Prefixo | Família | Exemplo |
|---|---|---|
| `a` | analisar | `aaa` tudo · `afl` lista funções |
| `i` | informações | `ii` importações · `iz` textos · `iS` seções |
| `p` | mostrar | `pdf` função · `px` hexadecimal · `ps` texto |
| `s` | ir para | `s main` · `s 0x401136` · `s-` volta |
| `w` | escrever | `wx 9090` bytes · `wa nop` instrução |
| `d` | depurar | `db` breakpoint · `dc` continua |
| `V` | visual | `V` · `VV` gráfico |

### Os comandos do dia a dia

| Comando | Faz |
|---|---|
| `afl` | funções (`afl~main` filtra por "main") |
| `pdf @ main` | desmonta o `main` sem sair do lugar |
| `pdc @ main` | pseudo-C (com o plugin r2ghidra, `pdg` é bem melhor) |
| `axt sym.imp.strcmp` | **quem usa** esta função ou texto |
| `axff` | o que a função atual usa (`axf` olha só o endereço atual) |
| `iz~senha` | textos com "senha" |
| `/ texto` · `/x 9090` | procura texto · bytes |
| `afn novo_nome` | renomeia a função atual |
| `afvn novo velho` | renomeia uma variável |
| `CC anotação` | comentário no endereço atual |
| `Ps projeto` / `P projeto` | salva / abre o trabalho |

Com símbolos de depuração os nomes começam com `dbg.`; sem eles, `sym.` ou `fcn.` + endereço.

| Truque | Faz |
|---|---|
| `~palavra` | filtra a saída (como `grep`) |
| `@ endereço` | executa como se estivesse lá |
| `@@ fcn.*` | repete em cada função |
| `;` | separa comandos · `\| less` usa o shell |
| `j` no fim | saída em JSON (`aflj`) |

### Modo visual

| Tecla | Faz |
|---|---|
| `V` e depois `p` | troca o jeito de mostrar (hex, código, depuração) |
| `VV` | fluxo da função em blocos |
| `x` / `X` | quem chama aqui / o que é chamado daqui |
| `Enter` / `u` | segue a chamada / volta |
| `;` | comenta · `q` sai |

### Receita: do texto ao código

1. `r2 -A prog`
2. `iz~negado` acha o texto e o endereço dele.
3. `axt 0x402010` mostra a função que usa o texto.
4. `s` até ela e `VV`: o bloco **antes** da mensagem é a decisão.

### Alterar o programa

```sh
cp prog prog.mod && r2 -w prog.mod
```

| Comando | Faz |
|---|---|
| `s 0x40117a` e `wa nop` | escreve uma instrução; se for menor que a antiga, sobram bytes |
| `wao recj` | inverte um salto condicional |
| `wao nop` | anula a instrução inteira, no tamanho certo |

> [!WARNING]
> Com `-w` a mudança vai direto para o arquivo. Trabalhe sempre numa cópia.

### Outras peças do pacote

| Programa | Faz |
|---|---|
| `rabin2 -I prog` | proteções e formato |
| `rasm2 -a x86 -b 64 'xor eax, eax'` | assembly → bytes (`-d` faz o contrário) |
| `rax2 0x1f4` | converte bases |
| `radiff2 -C antigo novo` | compara funções entre duas versões |

## Ghidra

`ghidraRun` abre a janela. **File → New Project**, importe o arquivo, dois cliques e
aceite a análise automática.

| Tecla | Faz |
|---|---|
| `G` | ir para endereço ou nome |
| `L` | **renomear** função ou variável |
| `Ctrl+L` | mudar o **tipo** da variável |
| `F` | criar função aqui |
| `;` | comentário |
| `Ctrl+Shift+F` | referências para este ponto |
| `Alt+←` | voltar |

**O método que funciona:**

1. *Window → Defined Strings*: ache um texto conhecido e siga as referências.
2. Renomeie o que entendeu na hora (`L`). Cada nome melhora todas as funções que o usam.
3. Acerte os tipos: um `char *` no lugar de `undefined8` limpa metade da tela.
4. Vê `*(p + 0x18)` repetido? É um campo de struct: botão direito → *Auto Create Structure*.
5. Compare com o assembly quando algo parecer estranho: o descompilador **supõe**.

## Pratique

- [ ] No crackme do guia, chegue do texto `negado` até o `strcmp`
- [ ] Inverta o salto numa cópia: qualquer senha passa
- [ ] Renomeie cinco funções no Ghidra e leia o `main` de novo

---

[← valgrind](04-valgrind.md) · [Manual](../00-indice.md) · [Requisições HTTP →](../web/01-http.md)
