------------------------------------------------------------------
-- ATALHOS · GRUPOS: fonte única dos nomes/ícones/cores dos grupos de atalho
-- e da tradução dos rótulos. Usado pelo painel próprio (init.lua). É o mesmo
-- conteúdo que antes vivia na configuração do which-key (lua/plugins/aparencia.lua).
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
  ["<leader>i"] = { "Painéis (IDE)", "󰕰", "azure" },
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

-- Seções de cada grupo, na ordem em que aparecem: { título, teclas }. Só organiza
-- a tela: tecla fora da lista vai para "Outros", e tecla que não existe é ignorada.
M.sections = {
  ["<leader>"] = {
    { "Código", { "c", "r", "m", "j", "t", "d", "x" } },
    { "Arquivos e busca", { "f", "s", " ", "/", ",", "e", ".", "S", ":" } },
    { "Projeto", { "g", "D", "W", "R", "E", "T", "B" } },
    { "Segurança", { "H", "A" } },
    { "IA e servidores", { "a", "k" } },
    { "Janelas e editor", { "i", "b", "w", "\t", "`", "-", "|", "u", "U", "n", "K", "l", "L", "q" } },
  },
  ["<leader>a"] = {
    { "Conversa", { "c", "f", "C", "r", "m", "b", "s" } },
    { "Pedidos prontos", { "p", "e", "x", "R", "T", "D", "L" } },
    { "Alterações propostas", { "a", "d", "q" } },
  },
  ["<leader>cx"] = {
    { "Extrair", { "f", "F", "v", "s" } },
    { "Inline", { "i", "I" } },
    { "Prints de debug", { "p", "e", "l", "c" } },
  },
  ["<leader>d"] = {
    { "Sessão", { "c", "a", "l", "C", "P", "t", "s" } },
    { "Passo a passo", { "O", "i", "o", "j", "k", "g" } },
    { "Pontos e valores", { "b", "B", "e", "w", "r", "u", "p" } },
  },
  ["<leader>E"] = {
    { "Compilar e gravar", { "b", "u", "g", "f", "t", "s", "x", "X" } },
    { "Monitor e portas", { "m", "q", "o", "p", "d", "v" } },
    { "Projeto", { "n", "i", "N", "a", "e", "l", "c", "P", "U" } },
  },
  ["<leader>g"] = {
    { "Repositório", { "g", "G", "s", "l", "L", "S" } },
    { "Arquivo e linha", { "h", "d", "D", "f", "b", "B", "Y" } },
    { "GitHub", { "i", "I", "p", "P" } },
  },
  ["<leader>k"] = {
    { "Servidores", { "s", "r", "o", "m" } },
    { "Publicar", { "w", "b", "x", "v" } },
    { "Este PC", { "h", "A", "S", "p", "z" } },
    { "Rede e containers", { "i", "d", "k" } },
  },
  ["<leader>kd"] = {
    { "Ver e gerenciar", { "l", "d", "i" } },
    { "Projeto", { "c", "b" } },
    { "Limpeza", { "x" } },
  },
  ["<leader>ki"] = {
    { "Saída para a internet", { "s", "p", "v", "o", "h" } },
    { "Compartilhar e túneis", { "e", "P", "c", "t" } },
    { "Rede local", { "n", "f" } },
  },
  ["<leader>m"] = {
    { "Compilar e rodar", { "g", "b", "r", "R", "C", "G" } },
    { "Alvo e ajustes", { "s", "B", "k", "p", "a", "i" } },
    { "Depurar e testar", { "d", "D", "t" } },
  },
  ["<leader>s"] = {
    { "Texto", { "g", "G", "w", "W", "b", "B", "r", "/", '"', "R" } },
    { "Código", { "s", "S", "d", "D", "q", "l", "t", "T" } },
    { "Neovim", { "h", "k", "c", "C", "a", "H", "i", "M", "m", "j", "u", "p", "n" } },
  },
  ["<leader>t"] = {
    { "Rodar", { "r", "t", "T", "l", "w", "d", "a", "S" } },
    { "Resultado", { "s", "o", "O" } },
  },
  ["<leader>T"] = {
    { "Templates", { "n", "a", "e", "o" } },
    { "Snippets", { "l", "s", "S" } },
  },
}

-- cores (as mesmas usadas no which-key) → hex
M.palette = {
  azure = "#6b9bfa",
  blue = "#56a8f5",
  cyan = "#2aacb8",
  green = "#5fad65",
  grey = "#868a91",
  orange = "#e08855",
  purple = "#a571e6",
  red = "#db5c5c",
  yellow = "#d6ae58",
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
  vim.api.nvim_set_hl(0, "AtalhosSecao", { link = "Title", default = true })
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
  return require("custom.interface.atalhos.rotulos")(desc)
end

return M
