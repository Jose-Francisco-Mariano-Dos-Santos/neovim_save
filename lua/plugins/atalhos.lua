-- Interface de atalhos própria (branch interface-atalhos): desliga o which-key;
-- o painel vive em lua/custom/interface/atalhos/ e é ligado no config/autocmds.lua.
return {
  { "folke/which-key.nvim", enabled = false },
}
