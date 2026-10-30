-- Markdown renderizado dentro do editor (render-markdown.nvim): tabelas com bordas e
-- colunas alinhadas, títulos com fundo, blocos de código com moldura e checkboxes.
-- Só muda o que aparece na tela; o arquivo continua igual. Na linha do cursor o texto
-- cru volta (anti_conceal), para editar sem surpresas. Pensado para as aulas do
-- :Aprender (aulas/*.md, PLANO.md, PROGRESSO.md), mas vale para todo .md.
-- <leader>um liga/desliga.

return {
  {
    "MeanderingProgrammer/render-markdown.nvim",
    ft = { "markdown" },
    dependencies = { "nvim-treesitter/nvim-treesitter" },
    opts = {
      file_types = { "markdown" },
      -- no modo de inserção mostra o texto cru; nos outros, renderizado
      render_modes = { "n", "c", "t" },
      anti_conceal = { enabled = true },
      heading = {
        sign = false,
        width = "block",
        left_pad = 1,
        right_pad = 2,
        icons = { "󰲡 ", "󰲣 ", "󰲥 ", "󰲧 ", "󰲩 ", "󰲫 " },
      },
      code = {
        sign = false,
        width = "block",
        left_pad = 2,
        right_pad = 4,
        border = "thick",
      },
      pipe_table = {
        preset = "round", -- cantos arredondados: ╭─┬─╮
        cell = "padded", -- alinha as colunas mesmo quando o .md não está alinhado
        alignment_indicator = "━", -- marca a coluna alinhada (:---: / ---:) na borda
        head = "RenderMarkdownTableHead",
        row = "RenderMarkdownTableRow",
        filler = "RenderMarkdownTableFill",
      },
      bullet = { icons = { "●", "○", "◆", "◇" } },
      checkbox = {
        unchecked = { icon = "󰄱 " },
        checked = { icon = "󰱒 ", scope_highlight = "@markup.strikethrough" },
      },
      quote = { repeat_linebreak = true },
      win_options = {
        conceallevel = { default = vim.o.conceallevel, rendered = 3 },
        concealcursor = { default = vim.o.concealcursor, rendered = "" },
      },
    },
    keys = {
      {
        "<leader>um",
        function()
          require("render-markdown").toggle()
        end,
        desc = "Markdown renderizado",
        ft = "markdown",
      },
    },
  },
}
