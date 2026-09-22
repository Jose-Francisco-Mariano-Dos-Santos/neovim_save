-- Atalhos de templates, snippets e utilitários. A lógica fica em lua/custom/
-- e só é carregada (require) quando um atalho/comando é usado.
local function call(mod, fn, ...)
  local args = { ... }
  return function()
    require("custom." .. mod)[fn](unpack(args))
  end
end

return {
  {
    "folke/which-key.nvim",
    opts = {
      spec = {
        { "<leader>T", group = "+Templates/Snippets" },
        { "<leader>U", group = "+Uteis" },
        { "<leader>Uc", group = "Compactar" },
      },
    },
  },
  {
    "folke/snacks.nvim",
    keys = {
      -- Templates (não dependem de arquivo base)
      { "<leader>Tn", call("templates", "new"), desc = "Novo a partir de Template" },
      { "<leader>Ta", call("templates", "apply"), desc = "Aplicar Template no Buffer" },
      { "<leader>Te", call("templates", "export"), desc = "Exportar Pastas/Arquivos → Template" },
      { "<leader>To", function() Snacks.explorer({ cwd = require("custom.templates").dir }) end, desc = "Pasta de Templates" },
      -- Snippets personalizados
      { "<leader>Ts", call("snippets", "new"), desc = "Novo Snippet" },
      { "<leader>Ts", call("snippets", "new_from_selection"), mode = "x", desc = "Snippet da Seleção" },
      { "<leader>Tl", call("snippets", "list"), desc = "Listar/Inserir Snippets" },
      { "<leader>TS", function() Snacks.explorer({ cwd = require("custom.snippets").dir }) end, desc = "Pasta de Snippets" },
      -- Uteis
      { "<leader>Ux", call("uteis", "prompt_run_command"), desc = "Executar comando" },
      { "<leader>Uv", call("uteis", "prompt_check_dependency"), desc = "Verificar dependência" },
      { "<leader>Ucz", call("uteis", "compress_zip"), desc = "Compactar (.zip)" },
      { "<leader>Ucg", call("uteis", "compress_targz"), desc = "Compactar (.tar.gz)" },
      { "<leader>Ud", call("uteis", "decompress"), desc = "Descompactar" },
      { "<leader>Ue", call("uteis", "send_file"), desc = "Enviar (scp/cp)" },
    },
    opts = {
      picker = {
        sources = {
          explorer = {
            -- No explorer: marque pastas/arquivos com <Tab> e aperte T para exportar
            actions = {
              template_export = function(picker)
                local paths = vim.tbl_map(function(item)
                  return item.file
                end, picker:selected({ fallback = true }))
                picker.list:set_selected() -- limpa a seleção
                require("custom.templates").save_manifest(paths)
              end,
            },
            win = { list = { keys = { ["T"] = "template_export" } } },
          },
        },
      },
    },
  },
}
