# Binário parado: ler sem executar

[← Manual](../00-indice.md) · Guia: [Analisar programas](../../guias/04-analisar-programas.md)

> [!NOTE]
> São as ferramentas por trás das letras `i` `d` `s` `y` `S` `b` `x` `p` do
> `<leader>B`. **Nenhuma executa o arquivo.** Os exemplos usam `prog`, na pasta atual.

## Por onde começar

| Ordem | Pergunta | Comando |
|---|---|---|
| 1 | que arquivo é este? | `file prog` |
| 2 | já é conhecido? | `sha256sum prog` (procure o hash, não envie o arquivo) |
| 3 | que textos ele traz? | `strings -n 8 prog` |
| 4 | que bibliotecas pede? | `readelf -d prog` |
| 5 | que funções importa? | `nm -D --undefined-only prog` |
| 6 | por onde começa? | `readelf -h prog` (campo *Entry point*) |
| 7 | o que o `main` faz? | `objdump -d -M intel --disassemble=main prog` |

As importações já contam muito: `socket` e `connect` falam em rede, `ptrace` em
depuração, `dlopen` em carregar código depois.

> [!WARNING]
> Não use `ldd` em arquivo desconhecido: ele pode **executar** o carregador escolhido
> pelo próprio arquivo. `readelf -d` só lê.

## file e strings

| Comando | Faz |
|---|---|
| `file -k prog` | não para no primeiro formato que reconhecer |
| `strings -t x prog` | mostra a posição em hexadecimal (a mesma do editor hex) |
| `strings -e l prog` | textos UTF-16, comuns em programas do Windows |
| `strings prog \| grep -Ei 'http\|/etc\|passw'` | endereços, caminhos, senhas |

## readelf: a estrutura

| Comando | Mostra |
|---|---|
| `readelf -h prog` | cabeçalho: arquitetura, tipo (`DYN` costuma ser PIE), entrada |
| `readelf -S -W prog` | **seções**: como o arquivo é organizado |
| `readelf -l -W prog` | **segmentos**: como ele vai para a memória, com permissões |
| `readelf -d prog` | bibliotecas (`NEEDED`) e caminhos (`RUNPATH`) |
| `readelf -s -W prog` | símbolos |
| `readelf -r prog` | relocações: o que o carregador preenche |
| `readelf -p .comment prog` | o compilador e a versão |
| `readelf -n prog` | notas, com o *Build ID* |

| Seção | O que guarda |
|---|---|
| `.text` | o código |
| `.rodata` | textos e constantes |
| `.data` / `.bss` | variáveis globais com valor / zeradas (não ocupa o arquivo) |
| `.plt` / `.got` | o caminho até as funções das bibliotecas |
| `.init_array` | funções que rodam **antes** do `main` |
| `.eh_frame` | como desfazer a pilha (exceções) |

## nm: os símbolos

| Comando | Mostra |
|---|---|
| `nm -C prog` | todos, com nomes de C++ legíveis |
| `nm -D prog` | só os dinâmicos (existem mesmo depois do `strip`) |
| `nm -S --size-sort prog` | do menor para o maior: quem engorda o programa |
| `nm -A *.o \| grep ' T conta'` | qual objeto **define** a função |

| Letra | Significa |
|---|---|
| `T` / `t` | código, visível fora / só neste arquivo |
| `D` `B` `R` | dado com valor · zerado · só leitura |
| `U` | usado aqui, definido em outro lugar |
| `W` | fraco: pode ser substituído |

"undefined reference" ao ligar? Um objeto tem `U nome` e nenhum tem `T nome`.

## objdump: o código

| Comando | Faz |
|---|---|
| `objdump -d -M intel -C prog` | desmonta tudo |
| `objdump -d -M intel --disassemble=soma prog` | só uma função |
| `objdump -d -S prog` | com o fonte no meio (precisa de `-g`) |
| `objdump -s -j .rodata prog` | bytes de uma seção |
| `objdump -d -M intel --visualize-jumps prog` | desenha as setas dos saltos |

### Reconhecer padrões

| No assembly | No C |
|---|---|
| `cmp` + `jne`/`jle` | `if` |
| salto **para trás** no fim do bloco | laço |
| `lea rdi, [rip+…]` + `call puts@plt` | chamada com um texto fixo |
| `test eax, eax` | comparação com zero |
| `xor eax, eax` | zera (`return 0`) |
| `jmp [tabela+rax*8]` | `switch` |
| `mov rax, fs:0x28` | canário da pilha |

## Editor hex e patchelf

No painel, `x` abre os bytes e `:w` grava, guardando o original em `.bak`.

| Regra | Por quê |
|---|---|
| troque por **mesmo tamanho** | inserir um byte desloca todo o resto |
| texto menor: complete com `00` | o C para no primeiro zero |
| para anular uma instrução use `90` (`nop`) em todos os bytes dela | sobra de instrução vira outra instrução |

| patchelf | Faz |
|---|---|
| `patchelf --print-rpath prog` | caminho de bibliotecas |
| `patchelf --set-rpath '$ORIGIN/lib' prog` | procura na pasta `lib` ao lado do programa |
| `patchelf --print-interpreter prog` | o carregador |
| `patchelf --replace-needed libx.so.1 libx.so.2 prog` | troca uma biblioteca |

`$ORIGIN` é a pasta do próprio executável: é o que deixa um programa portátil.

## Pratique

- [ ] Siga os sete passos com um programa seu
- [ ] Compare `nm` antes e depois de um `strip` (numa cópia)
- [ ] Ache no `objdump` o `if` que você escreveu

---

[← Go e Rust](../codigo/05-go-e-rust.md) · [Manual](../00-indice.md) · [gdb e GEF →](02-gdb-e-gef.md)
