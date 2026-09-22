-- Substitutos leves para plugins removidos em disable.lua.

--- Buscar e substituir no projeto (substitui o grug-far):
--- rg -> quickfix -> :cdo s///gc (confirma cada troca) -> salva.
local function project_replace()
  local word = vim.fn.expand("<cword>")
  Snacks.input({ prompt = "Buscar (regex vim)", default = word }, function(search)
    if not search or search == "" then
      return
    end
    Snacks.input({ prompt = "Substituir '" .. search .. "' por" }, function(replace)
      if replace == nil then
        return
      end
      local ok = pcall(vim.cmd, "silent grep! " .. vim.fn.shellescape(search))
      if not ok or #vim.fn.getqflist() == 0 then
        vim.notify("Nada encontrado para: " .. search, vim.log.levels.WARN)
        return
      end
      local esc = function(s)
        return vim.fn.escape(s, "/\\")
      end
      vim.cmd("copen")
      vim.cmd(("cdo s/%s/%s/gc | update"):format(esc(search), esc(replace)))
    end)
  end)
end

return {
  {
    "folke/snacks.nvim",
    keys = {
      -- trouble -> snacks picker
      { "<leader>xx", function() Snacks.picker.diagnostics_buffer() end, desc = "Diagnósticos (buffer)" },
      { "<leader>xX", function() Snacks.picker.diagnostics() end, desc = "Diagnósticos (projeto)" },
      { "<leader>cs", function() Snacks.picker.lsp_symbols() end, desc = "Símbolos (LSP)" },
      -- grug-far -> rg + quickfix
      { "<leader>sr", project_replace, desc = "Buscar e Substituir (projeto)" },
    },
  },
}
