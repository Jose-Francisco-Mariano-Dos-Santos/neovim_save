-- Atalhos de templates, snippets e utilitários. A lógica fica em lua/custom/
-- e só é carregada (require) quando um atalho/comando é usado.
local function call(mod, fn, ...)
  local args = { ... }
  return function()
    require(mod)[fn](unpack(args))
  end
end

return {
  {
    "folke/snacks.nvim",
    keys = {
      -- Templates (não dependem de arquivo base)
      { "<leader>Tn", call("custom.projetos.templates", "new"), desc = "Novo a partir de Template" },
      { "<leader>Ta", call("custom.projetos.templates", "apply"), desc = "Aplicar Template no Buffer" },
      { "<leader>Te", call("custom.projetos.templates", "export"), desc = "Exportar Pastas/Arquivos → Template" },
      {
        "<leader>To",
        function()
          Snacks.explorer({ cwd = require("custom.projetos.templates").dir })
        end,
        desc = "Pasta de Templates",
      },
      -- Snippets personalizados
      { "<leader>Ts", call("custom.projetos.snippets", "new"), desc = "Novo Snippet" },
      { "<leader>Ts", call("custom.projetos.snippets", "new_from_selection"), mode = "x", desc = "Snippet da Seleção" },
      { "<leader>Tl", call("custom.projetos.snippets", "list"), desc = "Listar/Inserir Snippets" },
      {
        "<leader>TS",
        function()
          Snacks.explorer({ cwd = require("custom.projetos.snippets").dir })
        end,
        desc = "Pasta de Snippets",
      },
      -- Uteis
      { "<leader>Ux", call("custom.projetos.executar_e_compactar", "prompt_run_command"), desc = "Executar comando" },
      { "<leader>Uv", call("custom.projetos.executar_e_compactar", "prompt_check_dependency"), desc = "Verificar dependência" },
      { "<leader>Ucz", call("custom.projetos.executar_e_compactar", "compress_zip"), desc = "Compactar (.zip)" },
      { "<leader>Ucg", call("custom.projetos.executar_e_compactar", "compress_targz"), desc = "Compactar (.tar.gz)" },
      { "<leader>Ud", call("custom.projetos.executar_e_compactar", "decompress"), desc = "Descompactar" },
      { "<leader>Ue", call("custom.projetos.executar_e_compactar", "send_file"), desc = "Enviar (scp/cp)" },
      { "<leader>Ug", call("custom.interface.guias", "open"), desc = "Guias (como fazer)" },
      { "<leader>Um", call("custom.interface.guias", "manual"), desc = "Manual (cada ferramenta a fundo)" },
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
                require("custom.projetos.templates").save_manifest(paths)
              end,
            },
            win = { list = { keys = { ["T"] = "template_export" } } },
          },
        },
      },
    },
  },
}
