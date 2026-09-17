-- ~/.config/nvim/lua/plugins/disabled.lua
return {
  -- ==========================================
  -- 1. INTERFACE, ESTÉTICA E NAVEGAÇÃO PESADA
  -- ==========================================
  { "folke/todo-comments.nvim", enabled = false },
  { "nvim-mini/mini.ai", enabled = false }, -- Extensão de objetos de texto do mini.nvim (difícil de decorar, poucos usam)
  -- "mini.comment" foi removido daqui: não aparece no seu lazy-lock.json,
  -- ou seja, não está instalado — essa entrada não tinha nenhum efeito.

  -- ==========================================
  -- 2. PLUGINS DE LINGUAGEM NÃO USADOS
  -- ==========================================
  -- Fecha/renomeia tags automaticamente em HTML/JSX/Vue/TSX. Você não edita
  -- esse tipo de arquivo no Neovim (usa WebStorm/VSCode pra isso), então é
  -- carga de plugin sem nenhum benefício — só custo de carregamento no
  -- filetype correspondente e mais um item no lockfile pra manter.
  { "windwp/nvim-ts-autotag", enabled = false },
}
