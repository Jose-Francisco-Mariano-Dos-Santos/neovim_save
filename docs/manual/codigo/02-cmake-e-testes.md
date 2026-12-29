# CMake e testes

[← Manual](../00-indice.md) · Guia: [C e C++](../../guias/03-cpp.md#projetos-cmake)

> [!NOTE]
> Os atalhos `<leader>m` fazem o dia a dia. Aqui está o que escrever no
> `CMakeLists.txt` e os comandos que eles rodam por baixo.

## Um `CMakeLists.txt` moderno

```cmake
cmake_minimum_required(VERSION 3.21)
project(loja VERSION 1.0 LANGUAGES CXX)

add_library(loja_core src/pedido.cpp)
target_include_directories(loja_core PUBLIC include)
target_compile_features(loja_core PUBLIC cxx_std_20)

add_executable(loja src/main.cpp)
target_link_libraries(loja PRIVATE loja_core)
```

A regra: tudo é propriedade de um **alvo**. Evite `include_directories()` e
`CMAKE_CXX_FLAGS`, que vazam para o projeto inteiro.

| Palavra | Quem recebe |
|---|---|
| `PRIVATE` | só este alvo |
| `INTERFACE` | só quem usa este alvo |
| `PUBLIC` | os dois |

## Receitas para o CMakeLists

| Quero | Escreva |
|---|---|
| todos os avisos | `target_compile_options(loja PRIVATE -Wall -Wextra -Wpedantic)` |
| uma biblioteca do sistema | `find_package(OpenSSL REQUIRED)` e `target_link_libraries(loja PRIVATE OpenSSL::SSL)` |
| otimização entre arquivos (LTO) | `set_property(TARGET loja PROPERTY INTERPROCEDURAL_OPTIMIZATION ON)` |
| copiar arquivos ao instalar | `install(TARGETS loja)` e `install(DIRECTORY dados DESTINATION share/loja)` |

**Baixar uma dependência na configuração:**

```cmake
include(FetchContent)
FetchContent_Declare(fmt
  GIT_REPOSITORY https://github.com/fmtlib/fmt.git
  GIT_TAG 11.0.2)
FetchContent_MakeAvailable(fmt)
target_link_libraries(loja PRIVATE fmt::fmt)
```

> [!TIP]
> Fixe sempre `GIT_TAG` numa versão. Com `main`, o projeto pode parar de compilar
> amanhã sem você ter mudado nada.

## Presets

Um `CMakePresets.json` na raiz faz qualquer pessoa compilar do mesmo jeito.
`<leader>mp` lista os presets.

```json
{
  "version": 3,
  "configurePresets": [
    { "name": "base", "hidden": true, "generator": "Ninja", "binaryDir": "build/${presetName}" },
    { "name": "debug", "inherits": "base", "cacheVariables": { "CMAKE_BUILD_TYPE": "Debug" } },
    { "name": "asan", "inherits": "debug",
      "cacheVariables": { "CMAKE_CXX_FLAGS": "-fsanitize=address,undefined" } }
  ],
  "buildPresets": [{ "name": "debug", "configurePreset": "debug" }]
}
```

## No terminal

| Comando | Faz |
|---|---|
| `cmake -S . -B build -G Ninja` | configura |
| `cmake --build build -j 4` | compila com 4 processos |
| `cmake --build build --target loja` | só um alvo |
| `cmake --build build --verbose` | mostra a linha exata do compilador |
| `cmake -B build -LH` | opções do projeto, com explicação |
| `cmake --preset debug` | configura pelo preset |
| `cmake --install build --prefix ~/.local` | instala |
| `cmake -B build --graphviz=grafo.dot` | desenha quem depende de quem |

## Testes com CTest

```cmake
enable_testing()
find_package(GTest REQUIRED)
add_executable(testes tests/pedido_test.cpp)
target_link_libraries(testes PRIVATE loja_core GTest::gtest_main)
include(GoogleTest)
gtest_discover_tests(testes)
```

| Comando | Faz |
|---|---|
| `ctest --test-dir build --output-on-failure` | roda tudo e mostra a saída só do que falhou |
| `ctest --test-dir build -R pedido` | só os que casam com o nome |
| `ctest --test-dir build --rerun-failed` | só os que falharam da última vez |
| `ctest --test-dir build -j 4` | em paralelo |
| `ctest --test-dir build --repeat until-fail:50 -R rede` | repete para pegar teste **instável** |

## Testes no editor

Vale para GoogleTest, Go e PHP pelo painel de testes:

| Atalho | Faz |
|---|---|
| `<leader>tr` / `<leader>tt` / `<leader>tT` | o mais próximo / o arquivo / todos |
| `<leader>tl` | repete o último |
| `<leader>tw` | **vigia**: roda de novo ao salvar |
| `<leader>to` / `<leader>tO` | saída do teste / painel com toda a saída |
| `<leader>ts` | resumo em árvore |
| `<leader>td` | depura o mais próximo |

## Pratique

- [ ] Separe um programa em biblioteca e executável
- [ ] Crie os presets `debug` e `asan` e rode os testes nos dois
- [ ] Rode só um teste com `ctest -R`

---

[← Depurador](01-depurador.md) · [Manual](../00-indice.md) · [Desempenho →](03-desempenho.md)
