-- OBS: este plugin duplica o que já é feito (e ampliado) pelo seu
-- lua/plugins/interactive_templates.lua (mesma sintaxe {{_..._}}, mesmo
-- temp_dir). Considere remover este arquivo por completo. Se for manter,
-- ao menos carregue sob demanda (cmd), nunca em BufReadPre — isso força
-- o plugin a subir em TODO buffer aberto, já no startup.
return {
  "nvimdev/template.nvim",
  cmd = { "Template", "TemProject" },
  opts = {
    temp_dir = vim.fn.stdpath("config") .. "/templates",
    author = "Draedon: JFMS",
    email = "josefranciscomarino.santos@gmail.com",
  },
}
