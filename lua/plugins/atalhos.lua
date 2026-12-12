-- Painel de atalhos próprio: desliga o which-key. O painel vive em
-- lua/custom/interface/atalhos/ e é ligado no config/autocmds.lua.
-- Para voltar ao which-key (padrão do LazyVim): apague este arquivo e o bloco
-- do painel em lua/config/autocmds.lua.
return {
  { "folke/which-key.nvim", enabled = false },
}
