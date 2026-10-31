------------------------------------------------------------------
-- ATALHOS · GRUPOS: fonte única dos nomes/ícones/cores dos grupos de atalho
-- e da tradução dos rótulos. Usado pelo painel próprio (init.lua). É o mesmo
-- conteúdo que antes vivia no which-key (lua/plugins/ui.lua), agora
-- independente para o nosso painel poder viver neste branch sem o which-key.
------------------------------------------------------------------
local M = {}

-- lhs (notação <leader>) -> { nome, ícone, cor }
M.groups = {
  ["<leader><tab>"] = { "Abas", "󰓩", "blue" },
  ["<leader>a"] = { "IA/Claude", "󰚩", "orange" },
  ["<leader>b"] = { "Buffers", "󰈔", "cyan" },
  ["<leader>c"] = { "Código", "󰅩", "cyan" },
  ["<leader>cx"] = { "Refatorar", "󰁨", "cyan" },
  ["<leader>d"] = { "Depurar", "󰃤", "red" },
  ["<leader>dp"] = { "Profiler", "󰾆", "orange" },
  ["<leader>D"] = { "Banco de Dados", "󰆼", "azure" },
  ["<leader>E"] = { "Placas (ESP32/Arduino)", "󰻠", "orange" },
  ["<leader>f"] = { "Arquivos", "󰈞", "green" },
  ["<leader>g"] = { "Git", "󰊢", "orange" },
  ["<leader>gh"] = { "Trechos (hunks)", "󰊢", "orange" },
  ["<leader>j"] = { "Java", "󰬷", "red" },
  ["<leader>k"] = { "Cloud/Servidores", "󰒍", "purple" },
  ["<leader>ki"] = { "Rede/Conexão livre", "󰛳", "cyan" },
  ["<leader>kk"] = { "Kubernetes", "󱃾", "blue" },
  ["<leader>kd"] = { "Docker", "󰡨", "blue" },
  ["<leader>m"] = { "CMake", "󱌢", "green" },
  ["<leader>q"] = { "Sair/Sessão", "󰗼", "red" },
  ["<leader>R"] = { "HTTP (Rest)", "󰖟", "blue" },
  ["<leader>s"] = { "Pesquisar", "󰍉", "green" },
  ["<leader>sn"] = { "Noice", "󰈸", "orange" },
  ["<leader>t"] = { "Testes", "󰙨", "green" },
  ["<leader>T"] = { "Templates/Snippets", "󰈙", "purple" },
  ["<leader>u"] = { "Interface", "󰙵", "cyan" },
  ["<leader>U"] = { "Úteis", "󰖷", "yellow" },
  ["<leader>Uc"] = { "Compactar", "󰗄", "yellow" },
  ["<leader>w"] = { "Janelas", "󰖲", "blue" },
  ["<leader>W"] = { "Web", "󰖟", "azure" },
  ["<leader>x"] = { "Diagnósticos", "󱖫", "green" },
}

-- cores (as mesmas usadas no which-key) → hex
M.palette = {
  azure = "#2f9bdb",
  blue = "#4a8bdf",
  cyan = "#3bc3c3",
  green = "#5fb65f",
  grey = "#9aa0a6",
  orange = "#e59a3a",
  purple = "#a86fd6",
  red = "#e05a5a",
  yellow = "#d6c24a",
}

--- define os grupos de destaque AtalhosXxx (chamado uma vez no setup)
function M.setup_highlights()
  for color, hex in pairs(M.palette) do
    local name = "Atalhos" .. color:sub(1, 1):upper() .. color:sub(2)
    vim.api.nvim_set_hl(0, name, { fg = hex, default = true })
  end
  vim.api.nvim_set_hl(0, "AtalhosKey", { link = "Special", default = true })
  vim.api.nvim_set_hl(0, "AtalhosSep", { link = "Comment", default = true })
  vim.api.nvim_set_hl(0, "AtalhosGroup", { link = "Function", default = true })
end

--- grupo de destaque da cor de um grupo ("cyan" → "AtalhosCyan")
function M.hl(color)
  if not color then
    return "AtalhosGroup"
  end
  return "Atalhos" .. color:sub(1, 1):upper() .. color:sub(2)
end

--- tradução curta do rótulo (reaproveita a tabela já existente)
function M.label(desc)
  if not desc or desc == "" then
    return ""
  end
  return require("custom.interface.wk_labels")(desc)
end

return M
