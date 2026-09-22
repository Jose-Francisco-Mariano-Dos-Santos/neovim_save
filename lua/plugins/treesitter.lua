return {
  {
    "nvim-treesitter/nvim-treesitter",
    init = function()
      -- Usa a query enxuta de injeções de C++ (ver ts/cpp_injections.scm).
      -- query.set tem prioridade sobre qualquer arquivo queries/ no runtimepath.
      local path = vim.fn.stdpath("config") .. "/ts/cpp_injections.scm"
      local f = io.open(path, "r")
      if f then
        vim.treesitter.query.set("cpp", "injections", f:read("*a"))
        f:close()
      end
    end,
  },
}
