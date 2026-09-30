-- ESP32 pelo PlatformIO CLI: lua/custom/codigo/esp.lua (+ script ~/.local/bin/esp).
-- Comando :Esp em custom/base/setup.lua. Grupo do which-key: plugins/ui.lua.
local function esp(key, fn, desc)
  return {
    "<leader>E" .. key,
    function()
      require("custom.codigo.esp")[fn]()
    end,
    desc = desc,
  }
end

return {
  {
    "folke/snacks.nvim",
    keys = {
      esp("n", "novo", "Novo Projeto"),
      esp("N", "renomear", "Renomear Projeto"),
      esp("b", "build", "Compilar"),
      esp("u", "upload", "Gravar na Placa"),
      esp("m", "monitor", "Monitor Serial"),
      esp("g", "up", "Gravar + Monitor"),
      esp("p", "portas", "Portas Seriais (placa não aparece?)"),
      esp("P", "placas", "Placas Suportadas"),
      esp("c", "clangd", "Gerar compile_commands.json (clangd)"),
    },
  },
}
