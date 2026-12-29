# C e C++

[← Índice](00-indice.md)

> [!NOTE]
> **Você vai precisar:** `:DevCheck` grupo **C++** (g++, cmake, ninja, gdb, valgrind); para jogos, grupo **Gráficos**.
> **No fim você sabe:** compilar e rodar um arquivo sozinho, achar bugs de memória
> com sanitizers, ler o assembly que o compilador gera, organizar um projeto CMake
> (alvos, presets, kits) e fazer um jogo com janela.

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
(`]q` vai para o próximo). Num `.c`/`.cpp` avulso o clangd usa as mesmas opções
do `<leader>rf` (C++20), sem criar arquivo nenhum na pasta.

### Os perfis de compilação (`<leader>rP`)

| Perfil | Opções | Use para |
|---|---|---|
| **Padrão** | `-g` | o dia a dia: depurar, mensagens de erro com linha |
| **Release** | `-O2` | medir desempenho, ver o que o otimizador faz |
| **Pequeno** | `-Os -s` | executável menor para mandar para alguém |
| **Análise** | `-O0`, sem PIE nem canário | estudar o binário no `<leader>B` ([Analisar programas](04-analisar-programas.md)) |

O perfil fica salvo **por arquivo** e vale para `<leader>rf`, `<leader>ri` e `<leader>rA`.

### Sanitizers: o que pegam e onde funcionam

`<leader>rx` compila com `-fsanitize=address,undefined -D_GLIBCXX_DEBUG`:

| Pega | Exemplo |
|---|---|
| acesso fora do vetor/array | `v[v.size()]` |
| uso depois de liberar | `delete p; *p = 1;` |
| vazamento de memória | `new` sem `delete`, `malloc` sem `free` |
| estouro de inteiro com sinal | `INT_MAX + 1` |
| deslocamento inválido, divisão por zero | `1 << 40` num `int` |

`<leader>rX` usa `-fsanitize=thread` (corridas entre threads).

| Sistema | Como funciona |
|---|---|
| Linux | gcc ou clang, completo |
| macOS | clang; as checagens da STL usam o modo "hardening" da libc++ |
| Windows (MinGW) | não existe ASan/TSan: roda só com as checagens da STL e avisa. Para ASan, use clang ou MSVC |

## Escrevendo C++

| Atalho | Faz |
|---|---|
| `<leader>ch` | alterna `.h` ↔ `.cpp` |
| `<leader>cH` | abre o par `.h`/`.cpp` lado a lado |
| `<leader>ci` | com o cursor numa declaração do header, **cria a definição** no `.cpp` |
| `<leader>cT` | hierarquia de tipos (quem herda de quem) |
| `<leader>cI` | informações do símbolo sob o cursor |
| `<leader>cX` | árvore sintática (AST) do trecho |
| `<leader>cM` | memória que o clangd está usando |

**Exemplo do `<leader>ci`.** No `conta.h`:

```cpp
class Conta {
public:
  virtual void depositar(double valor, bool registrar = true);
};
```

Cursor em `depositar`, `<leader>ci`: no `conta.cpp` aparece

```cpp
void Conta::depositar(double valor, bool registrar) {
}
```

(qualificado com `Conta::`, sem `virtual` e sem o valor padrão). Se a definição já
existe, ele só pula até ela.

- Se o `.cpp` já tem `namespace banco { ... }`, a função entra dentro do bloco.
- Tipos declarados dentro da classe saem completos (`Item*` vira `Conta::Item*`).
- Funciona com `friend`, `operator bool()` e função que devolve ponteiro para função.
- Templates, funções puras, `= default` e `= delete` não têm o que gerar: ele avisa.

**clangd:** usa tantos núcleos quanto a máquina tem (deixando 1 livre quando há
mais de 2) e avisa na primeira vez ("clangd indexando com 2 de 2 núcleos"). Tem
clang-tidy ligado, completa com os parâmetros da função e põe o `#include` que faltar.
As cores de nomes como `std::ranges::sort()` chegam meio segundo depois de abrir o
arquivo (vêm do clangd); isso deixa o `.cpp` abrir ~300 ms mais rápido.

**Testes GoogleTest:** `<leader>tt` (arquivo), `<leader>tr` (o mais próximo), `<leader>ts` (resumo).

Snippets de programação competitiva: digite `cpmain`, `fastio`, `cpvec`, `cpbfs`,
`cpdfs`, `cpgraph` ou `forr` e complete. Para jogos: `rlmain`, `rlmove`, `rltex`,
`rlcam`, `rlsom`; OpenGL/Vulkan: `glwin`, `glshader`, `glvao`, `vkcheck`… (lista em
[Templates e snippets](14-templates-e-snippets.md#os-snippets-que-já-existem)).

## Projetos CMake

O `<leader>m` só aparece com o `cmake` instalado. Ele compila **fora do terminal**,
com os erros do compilador e do `CMakeLists.txt` na lista de erros.

| Atalho | Faz | Atalho | Faz |
|---|---|---|---|
| `<leader>mg` | configurar (gera o build) | `<leader>mG` | apagar `build/` e configurar do zero |
| `<leader>mb` | compilar tudo | `<leader>mC` | limpar (clean) |
| `<leader>mr` | compilar e executar o alvo | `<leader>md` | depurar o alvo |
| `<leader>mt` | testes (CTest) | `<leader>ms` | **escolher o alvo** |
| `<leader>mB` | tipo: Debug/Release/RelWithDebInfo/MinSizeRel | `<leader>mp` | escolher o preset |
| `<leader>mk` | escolher o **kit** (compilador) | `<leader>ma` | argumentos do programa |
| `<leader>mi` | info: raiz, pasta, preset, kit, tipo, alvo… | `<leader>mR` / `<leader>mD` | executar / depurar **só o arquivo atual**, fora do CMake |

**Como ele decide as coisas:**
- **Raiz:** o `CMakeLists.txt` **mais externo** acima do arquivo atual.
- **Pasta de build:** `<raiz>/build`, ou a do preset escolhido.
- **Alvo:** `<leader>ms` lista os `add_executable` de verdade (lidos do próprio CMake).
- **Entrada:** `<leader>mr` usa os argumentos (`<leader>ma`) e o arquivo de entrada do painel (`<leader>r` → `I`).
- **clangd:** o `compile_commands.json` é gerado a cada configuração e o clangd reinicia
  quando a pasta de build muda. Um arquivo comum na raiz nunca é apagado (só avisa).
- **Projeto copiado ou movido:** o CMake se recusa a compilar ("CMakeCache.txt directory
  is different"). O `<leader>mr` percebe e pergunta se pode apagar `build/` e configurar de novo.

### Kit ou preset?

| | Kit (`<leader>mk`) | Preset (`<leader>mp`) |
|---|---|---|
| O que é | qual compilador usar (g++, g++-13, clang++, cross…) | configuração pronta do `CMakePresets.json` |
| Quando | projeto **sem** `CMakePresets.json` | projeto **com** presets (`debug`, `release`, `asan`) |
| Efeito | trocar apaga `build/` (pede confirmação) | tipo de build e kit passam a vir do preset |

O template `cpp/projeto-biblioteca` já vem com presets `debug`, `release` e `asan`.
Tipo, kit, preset, alvo e argumentos ficam salvos **por projeto**.

## Receita: programação competitiva

1. Crie `a.cpp`, digite `cpmain` e complete.
2. `<leader>ri`: abre o `input.txt` ao lado. Cole a entrada do exemplo.
3. Escreva a solução; `<leader>ri` de novo a cada mudança.
4. Antes de enviar, `<leader>rx`: se houver acesso fora do vetor, o sanitizer
   mostra a linha exata, e você não perde a submissão com "runtime error".
5. Vários casos: `a.in`, `a.txt` também são achados (o `<leader>ri` procura `<nome>.in` primeiro).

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

## Receita: corrida entre threads

```cpp
#include <thread>
int contador = 0;
int main() {
  std::thread a([] { for (int i = 0; i < 100000; i++) contador++; });
  std::thread b([] { for (int i = 0; i < 100000; i++) contador++; });
  a.join(); b.join();
  return contador != 200000;
}
```

`<leader>rf` às vezes dá certo, às vezes não. `<leader>rX` aponta "data race" nas
duas linhas do `contador++`. Troque por `std::atomic<int>` e rode de novo: limpo.

## Receita: ver o que o compilador faz com seu código

1. Escreva uma função pequena (ex.: soma de um vetor).
2. `<leader>rP` → **Padrão**, `<leader>rA`: o assembly sem otimização, linha a linha.
3. `<leader>rP` → **Release** (`-O2`), `<leader>rA` de novo: compare. O laço vira
   instruções vetoriais, chamadas somem (inlining), variáveis viram registradores.
4. O perfil **Análise** (`-O0`, sem PIE nem canário) é o que deixa o binário
   mais fácil de estudar no `<leader>B`. Continua em [Analisar programas](04-analisar-programas.md).

## Receita: um projeto CMake com biblioteca e testes

1. `<leader>Tn` → `cpp/projeto-biblioteca`.
2. `<leader>mp` → `debug`; `<leader>mg` configura.
3. `<leader>ms` → escolha o executável; `<leader>mr` compila e roda.
4. `<leader>mt` roda os testes (GoogleTest pelo CTest).
5. `<leader>mp` → `asan` e `<leader>mt`: os mesmos testes, agora com o sanitizer.

## Receita: um jogo

1. `<leader>Tn` → `cpp/jogo-raylib` (ou `jogo-raylib-raygui` com menu e botões).
2. `<leader>rr`: o CMake baixa a raylib na primeira vez e abre a janela.
3. Com o jogo aberto, o teclado continua no código: mude, salve, `<leader>rl`.
4. Quer 3D? `cpp/opengl-glfw` (OpenGL 3.3) ou `cpp/vulkan-triangulo` (Vulkan 1.3).

Falta biblioteca gráfica? `:DevCheck`, grupo "Gráficos".

## Problemas comuns

| Sintoma | O que fazer |
|---|---|
| Autocompletar errado, `#include` "não encontrado" | falta o `compile_commands.json`: `<leader>mg` |
| `<leader>m` não aparece | `cmake` não está instalado (`:DevCheck`) |
| "CMakeCache.txt directory … is different" | projeto copiado/movido: aceite apagar o build ou `<leader>mG` |
| macOS: `gcc`/`g++` não encontrados | `xcode-select --install` (traz o clang, que a config usa igual) |
| Windows: `<leader>rx` avisa que não tem ASan | normal no MinGW; use clang para ter o ASan |

## Ideias para mostrar

- Repositório de soluções com um `README` por problema: enunciado, ideia,
  complexidade numa tabela e o `input.txt` de teste.
- Antes/depois do `-O2` (dois blocos de assembly lado a lado num `.md`) explica
  otimização melhor que qualquer texto.
- Biblioteca com presets e CI: o mesmo `<leader>mt` passando em `debug` e `asan`.
- Jogo: grave a tela, e publique o executável com um link temporário
  (`<leader>kie` → Pasta), como em [Publicar](06-publicar.md#receita-link-temporário-em-2-minutos).

## Pratique

- [ ] Rode o exemplo do `v[3]` com `<leader>rf` e com `<leader>rx`: só um acusa
- [ ] Na corrida entre threads, troque por `std::atomic<int>` e veja o `<leader>rX` calar
- [ ] Compare o assembly da mesma função em **Padrão** e em **Release** (`<leader>rA`)
- [ ] Crie o `cpp/projeto-biblioteca`, acrescente um teste que falha e faça-o passar

> [!TIP]
> **A fundo, no manual:** [CMake e testes](../manual/codigo/02-cmake-e-testes.md) · [Depurador](../manual/codigo/01-depurador.md) · [Desempenho](../manual/codigo/03-desempenho.md) · [valgrind](../manual/reverso/04-valgrind.md)

---

[← Anterior: Projetos](02-projetos.md) · [Índice](00-indice.md) · [Próximo: Analisar programas →](04-analisar-programas.md)
