-- A lógica fica em lua/custom/uteis.lua e só é carregada (require) quando
-- um dos atalhos abaixo é usado, em vez de montar tudo ao carregar o which-key.
local function uteis(fn)
  return function()
    require("custom.uteis")[fn]()
  end
end

return {
  "folke/which-key.nvim",
  opts = {
    spec = {
      { "<leader>t", group = "Uteis" },
      { "<leader>tt", uteis("apply_template_or_manifest"), desc = "Aplicar Template / Estrutura", mode = "n" },
      { "<leader>tx", uteis("prompt_run_command"), desc = "Executar comando", mode = "n" },
      { "<leader>tv", uteis("prompt_check_dependency"), desc = "Verificar dependência", mode = "n" },
      { "<leader>tc", group = "Compactar" },
      { "<leader>tcz", uteis("compress_zip"), desc = "Compactar (.zip)", mode = "n" },
      { "<leader>tcg", uteis("compress_targz"), desc = "Compactar (.tar.gz)", mode = "n" },
      { "<leader>td", uteis("decompress"), desc = "Descompactar", mode = "n" },
      { "<leader>te", uteis("send_file"), desc = "Enviar (scp/cp)", mode = "n" },
    },
  },
}
