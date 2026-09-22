-- noice.nvim desativado em favor do snacks.notifier (mais leve).
-- O que o noice fazia e quem assume agora (detalhes em lua/custom/ui.lua):
--   notificações (vim.notify)       -> snacks.notifier (estilo "fancy")
--   histórico (notificações + msgs) -> <leader>n / <leader>snh / <leader>sna
--   cmdline flutuante               -> vim._core.ui2 + lua/custom/ui.lua
--   erros/avisos como notificação   -> lua/custom/ui.lua
--   <S-Enter> redirecionar cmdline  -> lua/custom/ui.lua
--   progresso do LSP                -> lua/custom/ui.lua
--   "recording @q" na lualine       -> componente abaixo
--   bordas de hover/assinatura      -> vim.o.winborder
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
        -- Mensagens comuns (:echo, "arquivo salvo"...) entram só no histórico
        filter = function(notif)
          return not notif.silent
        end,
      },
    },
    keys = {
      { "<leader>sn", "", desc = "+notificações" },
      { "<leader>snh", function() Snacks.notifier.show_history() end, desc = "Histórico de Notificações" },
      { "<leader>sna", function() Snacks.picker.notifications() end, desc = "Buscar nas Notificações" },
      {
        "<leader>snl",
        function()
          local last = Snacks.notifier.get_history({ reverse = true })[1]
          if last then
            vim.notify(last.msg, last.level, { title = last.title, history = false })
          end
        end,
        desc = "Última Notificação",
      },
      { "<leader>snd", function() Snacks.notifier.hide() end, desc = "Fechar Todas" },
      { "<leader>snm", "<cmd>messages<cr>", desc = "Mensagens (:messages)" },
    },
    init = function()
      vim.o.winborder = "rounded"
      require("custom.ui").setup()
    end,
  },

  {
    "nvim-lualine/lualine.nvim",
    opts = function(_, opts)
      table.insert(opts.sections.lualine_x, 1, {
        function()
          return "recording @" .. vim.fn.reg_recording()
        end,
        cond = function()
          return vim.fn.reg_recording() ~= ""
        end,
        color = function()
          return { fg = Snacks.util.color("Constant") }
        end,
      })
      vim.api.nvim_create_autocmd({ "RecordingEnter", "RecordingLeave" }, {
        callback = function()
          -- no RecordingLeave o registro ainda aparece como ativo
          vim.schedule(function()
            require("lualine").refresh()
          end)
        end,
      })
    end,
  },
}
