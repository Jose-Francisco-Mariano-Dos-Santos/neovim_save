-- Formatação: completa o conform.nvim do LazyVim nas linguagens que não têm
-- formatter por extra nem por LSP. Já cobertos fora daqui: Lua (stylua), shell
-- (shfmt), web (prettier), Go (gofumpt), SQL (sqlfluff), Java (jdtls) e C/C++
-- (clangd, que lê o .clang-format do projeto; sem ele usa o estilo LLVM).
-- Modelos de .clang-format, .editorconfig, rustfmt.toml e ruff.toml: <leader>T, categoria formato/.
-- Formatter que não está instalado é ignorado pelo conform (vale o LSP, se houver).
local by_ft = {
  python = { "ruff_format", "black", stop_after_first = true },
  rust = { "rustfmt" },
  zig = { "zigfmt" },
  cmake = { "gersemi", "cmake_format", stop_after_first = true },
}

return {
  {
    "stevearc/conform.nvim",
    optional = true,
    opts = function(_, opts)
      opts.formatters_by_ft = opts.formatters_by_ft or {}
      for ft, list in pairs(by_ft) do
        -- extra do LazyVim ligado depois (lang.python, lang.rust...) continua mandando
        opts.formatters_by_ft[ft] = opts.formatters_by_ft[ft] or list
      end
    end,
  },
  -- ruff pelo Mason só quando há Python (mesma regra dos stacks em config/lazy.lua)
  {
    "mason-org/mason.nvim",
    optional = true,
    opts = function(_, opts)
      if vim.fn.executable("python3") == 1 or vim.fn.executable("python") == 1 then
        opts.ensure_installed = opts.ensure_installed or {}
        table.insert(opts.ensure_installed, "ruff")
      end
    end,
  },
}
