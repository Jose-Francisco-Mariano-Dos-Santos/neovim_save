-- Substitutos leves para plugins removidos em disable.lua.

--- Arquivos do projeto (rg --files respeita o .gitignore; sem rg, glob)
local function project_files()
  if vim.fn.executable("rg") == 1 then
    return vim.fn.systemlist({ "rg", "--files" })
  end
  return vim.tbl_filter(function(f)
    return vim.fn.isdirectory(f) == 0
  end, vim.fn.glob("**/*", false, true))
end

--- Linhas que casam com a regex do Vim (a mesma que o :s usa depois;
--- o rg usa outra sintaxe e \<palavra\>, \d... não batiam)
---@return table[]? itens da quickfix, ou nil se a regex for inválida
local function vim_grep(pattern)
  local ok, re = pcall(vim.regex, pattern)
  if not ok then
    return nil
  end
  local items = {}
  for _, file in ipairs(project_files()) do
    local stat = vim.uv.fs_stat(file)
    local f = stat and stat.size < 1024 * 1024 and io.open(file, "rb")
    if f then
      local text = f:read("*a")
      f:close()
      if not text:find("\0", 1, true) then -- pula binários
        local lnum = 0
        -- sem linha fantasma depois do "\n" final
        for line in (text:sub(-1) == "\n" and text or (text .. "\n")):gmatch("(.-)\r?\n") do
          lnum = lnum + 1
          local s = re:match_str(line)
          if s then
            items[#items + 1] = { filename = file, lnum = lnum, col = s + 1, text = line }
          end
        end
      end
    end
  end
  return items
end

--- Buscar e substituir no projeto (substitui o grug-far):
--- regex do Vim -> quickfix -> :cdo s///gc (confirma cada troca) -> salva.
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
      local items = vim_grep(search)
      if not items then
        vim.notify("Regex inválida: " .. search, vim.log.levels.ERROR)
        return
      elseif #items == 0 then
        vim.notify("Nada encontrado para: " .. search, vim.log.levels.WARN)
        return
      end
      vim.fn.setqflist({}, " ", { title = "Substituir: " .. search, items = items })
      -- só a "/" separa o :s (a "\" da regex fica como está); \C = maiúsculas
      -- iguais à busca acima (vim.regex não usa o 'ignorecase')
      local esc = function(s)
        return (s:gsub("/", "\\/"))
      end
      vim.cmd("copen")
      vim.cmd(("cdo s/\\C%s/%s/gc | update"):format(esc(search), esc(replace)))
    end)
  end)
end

return {
  {
    "folke/snacks.nvim",
    keys = {
      -- trouble -> snacks picker
      {
        "<leader>xx",
        function()
          Snacks.picker.diagnostics_buffer()
        end,
        desc = "Diagnósticos (buffer)",
      },
      {
        "<leader>xX",
        function()
          Snacks.picker.diagnostics()
        end,
        desc = "Diagnósticos (projeto)",
      },
      {
        "<leader>cs",
        function()
          Snacks.picker.lsp_symbols()
        end,
        desc = "Símbolos (LSP)",
      },
      -- grug-far -> rg + quickfix
      { "<leader>sr", project_replace, desc = "Buscar e Substituir (projeto)" },
    },
  },
}
