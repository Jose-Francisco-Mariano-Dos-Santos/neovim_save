#!/usr/bin/env bash
# Instala só o leitor de C++ (tree-sitter), sem os plugins, para os testes do <leader>ci
# (tests/codigo.lua) rodarem no CI. No PC de uso normal quem instala é o nvim-treesitter.
#   bash tests/parser-cpp.sh
set -euo pipefail
# a mesma versão que o nvim-treesitter do lazy-lock.json usa
rev=c009222808634c1014f82438d4883753516a2c24
dados=$(nvim --headless -u NONE -c 'lua io.stdout:write((vim.fn.stdpath("data"):gsub("\\", "/")))' -c 'qa!')
destino="$dados/site/parser"
mkdir -p "$destino"
pasta=$(mktemp -d)
trap 'rm -rf "$pasta"' EXIT
cd "$pasta"
curl -fsSL --retry 3 -o cpp.tar.gz "https://github.com/tree-sitter/tree-sitter-cpp/archive/$rev.tar.gz"
tar -xzf cpp.tar.gz
cd "tree-sitter-cpp-$rev"
pic=-fPIC
case "$(uname -s)" in MINGW* | MSYS*) pic= ;; esac # no Windows todo código já é assim
"${CC:-gcc}" -shared $pic -O1 -Isrc -o cpp.so src/parser.c src/scanner.c
mv cpp.so "$destino/cpp.so"
nvim --headless -u NONE -c 'lua vim.opt.rtp:append(vim.fn.stdpath("data") .. "/site"); local ok, e = vim.treesitter.language.add("cpp"); io.stdout:write(ok and "leitor de C++ pronto\n" or ("falhou: " .. tostring(e) .. "\n")); os.exit(ok and 0 or 1)'
