# C e C++

[← Índice](00-indice.md)

## Arquivo sozinho (sem projeto)

| Atalho | Faz |
|---|---|
| `<leader>rf` | compila (`g++ -std=c++20`) e roda o arquivo |
| `<leader>ri` | roda lendo de `input.txt` (cria e abre ao lado se não existir) |
| `<leader>rx` | roda com **sanitizers**: acha acesso fora do vetor, vazamento, uso após `free` |
| `<leader>rX` | roda com o ThreadSanitizer (condições de corrida entre threads) |
| `<leader>rd` | compila com `-g` e abre o debugger |
| `<leader>rP` | **perfil** de compilação: Padrão, Release (`-O2`), Pequeno, Análise |
| `<leader>rA` | mostra o **assembly** gerado, ao lado |

Erro de compilação não roda nada: a lista de erros abre com arquivo e linha
(`]q` vai para o próximo).

## Escrevendo C++

| Atalho | Faz |
|---|---|
| `<leader>ch` | alterna `.h` ↔ `.cpp` |
| `<leader>cH` | abre o par `.h`/`.cpp` lado a lado |
| `<leader>ci` | com o cursor numa declaração do header, **cria a definição** no `.cpp` |
| `<leader>cT` | hierarquia de tipos |
| `<leader>cX` | árvore sintática (AST) do trecho |

Snippets de programação competitiva: digite `cpmain`, `fastio`, `cpvec`, `cpbfs`,
`cpdfs`, `cpgraph` ou `forr` e complete.

## Projetos CMake

| Atalho | Faz | Atalho | Faz |
|---|---|---|---|
| `<leader>mg` | configurar | `<leader>mb` | compilar |
| `<leader>mr` | executar | `<leader>md` | depurar |
| `<leader>mt` | testes | `<leader>ms` | escolher o alvo |
| `<leader>mB` | Debug/Release | `<leader>mp` | escolher o preset |

O template `cpp/projeto-biblioteca` já vem com presets `debug`, `release` e `asan`.

## Receita: programação competitiva

1. Crie `a.cpp`, digite `cpmain` e complete.
2. `<leader>ri`: abre o `input.txt` ao lado. Cole a entrada do exemplo.
3. Escreva a solução; `<leader>ri` de novo a cada mudança.
4. Antes de enviar, `<leader>rx`: se houver acesso fora do vetor, o sanitizer
   mostra a linha exata, e você não perde a submissão com "runtime error".

## Receita: achar um bug de memória

```cpp
#include <vector>
int main() {
  std::vector<int> v(3);
  for (int i = 0; i <= 3; i++) v[i] = i; // um a mais
}
```

- `<leader>rf` roda "normal" e pode nem reclamar.
- `<leader>rx` para na hora: `_GLIBCXX_DEBUG` acusa `v[3]` fora do tamanho, com a linha.
- Para vazamentos, o mesmo `<leader>rx` lista cada `new`/`malloc` sem liberação no
  fim. A outra forma de ver isso é o valgrind, em [Analisar programas](04-analisar-programas.md#receita-vazamento-de-memória).

## Receita: ver o que o compilador faz com seu código

1. Escreva uma função pequena (ex.: soma de um vetor).
2. `<leader>rP` → **Padrão**, `<leader>rA`: o assembly sem otimização, linha a linha.
3. `<leader>rP` → **Release** (`-O2`), `<leader>rA` de novo: compare. O laço vira
   instruções vetoriais, chamadas somem (inlining), variáveis viram registradores.
4. O perfil **Análise** (`-O0`, sem PIE nem canário) é o que deixa o binário
   mais fácil de estudar no `<leader>B`. Continua em [Analisar programas](04-analisar-programas.md).

## Receita: um jogo

1. `<leader>Tn` → `cpp/jogo-raylib` (ou `jogo-raylib-raygui` com menu e botões).
2. `<leader>rr`: o CMake baixa a raylib na primeira vez e abre a janela.
3. Com o jogo aberto, o teclado continua no código: mude, salve, `<leader>rl`.

Falta biblioteca gráfica? `:DevCheck`, grupo "Gráficos".

## Ideias para mostrar

- Repositório de soluções com um `README` por problema: enunciado, ideia,
  complexidade numa tabela e o `input.txt` de teste.
- Antes/depois do `-O2` (dois blocos de assembly lado a lado num `.md`) explica
  otimização melhor que qualquer texto.
- Jogo: grave a tela, e publique o executável com um link temporário
  (`<leader>ke` → Pasta), como em [Publicar](06-publicar.md#receita-link-temporário-em-2-minutos).
