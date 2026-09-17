return {
  "L3MON4D3/LuaSnip",
  opts = function(_, opts)
    local ls = require("luasnip")
    local s = ls.snippet
    local t = ls.text_node
    local i = ls.insert_node

    -- Snippet para CMakeLists.txt (gatilho: cmake:5)
    ls.add_snippets("cmake", {
      s("cmake:5", {
        t({
          "cmake_minimum_required(VERSION 3.15)",
          "project(",
        }),
        i(1, "NomeDoProjeto"),
        t({
          " VERSION 1.0.0 LANGUAGES CXX)",
          "",
          "set(CMAKE_CXX_STANDARD 20)",
          "set(CMAKE_CXX_STANDARD_REQUIRED ON)",
          "set(CMAKE_RUNTIME_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/bin)",
          "",
          "add_executable(${PROJECT_NAME} src/main.cpp)",
        }),
      }),
    })

    -- Snippet para C++ (gatilho: cpp:5)
    ls.add_snippets("cpp", {
      s("cpp:5", {
        t({
          "#include <iostream>",
          "",
          "int main() {",
          '    std::cout << "Pronto para programar com CMake!" << std::endl;',
          "    return 0;",
          "}",
        }),
      }),
    })
  end,
}
