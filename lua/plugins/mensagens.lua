-- noice.nvim com a configuração padrão do LazyVim.
-- Única mudança: o contador de busca [1/5] não aparece no fim da linha;
-- ele é mostrado em cima do resultado por lua/custom/interface/contador_de_busca.lua.
return {
  {
    "folke/noice.nvim",
    opts = function(_, opts)
      opts.routes = opts.routes or {}
      table.insert(opts.routes, 1, {
        filter = { event = "msg_show", kind = "search_count" },
        opts = { skip = true },
      })
    end,
  },
}
