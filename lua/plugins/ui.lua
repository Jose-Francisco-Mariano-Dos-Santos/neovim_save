-- noice.nvim desativado em favor do snacks.notifier (mais leve).
-- O que o noice fazia e quem assume agora:
--   notificações (vim.notify)  -> snacks.notifier (estilo "fancy", com título/ícone/hora)
--   histórico de notificações  -> <leader>n / <leader>snh / <leader>sna (abaixo)
--   cmdline e mensagens        -> UI nativa do Neovim 0.12 (vim._core.ui2), sem "Press ENTER"
--   bordas de hover/assinatura -> vim.o.winborder
-- Para voltar ao noice: apague este arquivo.
return {
  { "folke/noice.nvim", enabled = false },

  {
    "folke/snacks.nvim",
    opts = {
      notifier = {
        enabled = true,
        style = "fancy", -- borda + título + ícone + horário, parecido com o visual do noice
        timeout = 3000,
        top_down = true,
        date_format = "%H:%M:%S",
        level = vim.log.levels.TRACE, -- tudo vai para o histórico
      },
    },
    keys = {
      { "<leader>sn", "", desc = "+notificações" },
      { "<leader>snh", function() Snacks.notifier.show_history() end, desc = "Histórico de Notificações" },
      { "<leader>sna", function() Snacks.picker.notifications() end, desc = "Buscar nas Notificações" },
      {
        "<leader>snl",
        function()
          local history = Snacks.notifier.get_history({ reverse = true })
          local last = history[1]
          if last then
            vim.notify(last.msg, last.level, { title = last.title })
          end
        end,
        desc = "Última Notificação",
      },
      { "<leader>snd", function() Snacks.notifier.hide() end, desc = "Fechar Todas" },
      { "<leader>snm", "<cmd>messages<cr>", desc = "Mensagens (:messages)" },
    },
    init = function()
      vim.o.winborder = "rounded"
      -- Cmdline/mensagens nativas sem "Press ENTER" (experimental no 0.12).
      local ok, ui2 = pcall(require, "vim._core.ui2")
      if ok then
        pcall(ui2.enable, {})
      end
    end,
  },
}
