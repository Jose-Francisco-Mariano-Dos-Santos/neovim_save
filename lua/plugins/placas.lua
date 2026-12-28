-- Placas pelo PlatformIO CLI (ESP32, ESP8266, Arduino, Pico, STM32…):
-- lua/custom/codigo/placas.lua (+ script bin/esp).
-- Comando :Esp em custom/base/inicializacao.lua. Grupo no painel de atalhos: custom/interface/atalhos/grupos.lua.
local function esp(key, fn, desc)
  return {
    "<leader>E" .. key,
    function()
      require("custom.codigo.placas")[fn]()
    end,
    desc = desc,
  }
end

return {
  {
    "folke/snacks.nvim",
    keys = {
      esp("n", "novo", "Novo Projeto"),
      esp("i", "importar", "Importar Sketch (.ino)"),
      esp("N", "renomear", "Renomear Projeto"),
      esp("b", "build", "Compilar"),
      esp("u", "upload", "Gravar na Placa"),
      esp("m", "monitor", "Monitor Serial"),
      esp("g", "up", "Gravar + Monitor"),
      esp("q", "parar", "Fechar Monitor Serial (libera a porta)"),
      esp("e", "ambiente", "Placa do Projeto (vários [env])"),
      esp("a", "placa", "Acrescentar Placa ao Projeto"),
      esp("o", "porta", "Porta Serial do Projeto"),
      esp("l", "lib", "Bibliotecas"),
      esp("f", "fs", "Gravar Arquivos (pasta data/)"),
      esp("s", "tamanho", "Tamanho do Programa"),
      esp("t", "teste", "Testes"),
      esp("x", "limpar", "Limpar Build"),
      esp("X", "apagar", "Apagar a Flash"),
      esp("U", "atualizar", "Atualizar Plataforma/Bibliotecas"),
      esp("p", "portas", "Portas Seriais (placa não aparece?)"),
      esp("d", "detectar", "Detectar ao Plugar (o que o sistema vê)"),
      esp("v", "usb", "Dispositivos USB (o chip aparece?)"),
      esp("P", "placas", "Placas Suportadas"),
      esp("c", "clangd", "Gerar compile_commands.json (clangd)"),
    },
  },
}
