local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not (vim.uv or vim.loop).fs_stat(lazypath) then
  local lazyrepo = "https://github.com/folke/lazy.nvim.git"
  local out = vim.fn.system({ "git", "clone", "--filter=blob:none", "--branch=stable", lazyrepo, lazypath })
  if vim.v.shell_error ~= 0 then
    vim.api.nvim_echo({
      { "Failed to clone lazy.nvim:\n", "ErrorMsg" },
      { out, "WarningMsg" },
      { "\nPress any key to exit..." },
    }, true, {})
    vim.fn.getchar()
    os.exit(1)
  end
end
vim.opt.rtp:prepend(lazypath)

-- PATH completo ANTES de procurar as toolchains abaixo: ~/.local/bin, Homebrew
-- (Neovim aberto por ícone no macOS), nvim-tools e WinGet (Windows)... Sem isto
-- os has() daqui rodavam antes do extend_path() de custom/base/inicializacao.lua e os de
-- lua/plugins/*.lua depois: a mesma ferramenta ficava "meio ligada".
require("custom.base.sistema_operacional").extend_path()

--- true se algum dos executáveis existir no PATH
local function has(...)
  for _, bin in ipairs({ ... }) do
    if vim.fn.executable(bin) == 1 then
      return true
    end
  end
  return false
end

require("lazy").setup({
  spec = {
    -- add LazyVim and import its plugins
    { "LazyVim/LazyVim", import = "lazyvim.plugins" },
    -- Stacks condicionais: só carregam (e só instalam LSP/formatters via Mason)
    -- quando a toolchain existe no sistema. Instalou o JDK? Java liga sozinho.
    -- Os extras sempre ativos ficam em lazyvim.json (:LazyExtras).
    { import = "lazyvim.plugins.extras.lang.java", cond = has("java") },
    { import = "lazyvim.plugins.extras.lang.go", cond = has("go") },
    { import = "lazyvim.plugins.extras.lang.php", cond = has("php") },
    { import = "lazyvim.plugins.extras.lang.docker", cond = has("docker", "podman") },
    { import = "lazyvim.plugins.extras.lang.helm", cond = has("helm") },
    { import = "lazyvim.plugins.extras.lang.terraform", cond = has("terraform", "tofu") },
    -- import/override with your plugins
    { import = "plugins" },
  },
  defaults = {
    -- By default, only LazyVim plugins will be lazy-loaded. Your custom plugins will load during startup.
    -- If you know what you're doing, you can set this to `true` to have all your custom plugins lazy-loaded by default.
    -- Seguro aqui: todo plugin próprio em lua/plugins já declara event/cmd/keys.
    lazy = true,
    -- It's recommended to leave version=false for now, since a lot the plugin that support versioning,
    -- have outdated releases, which may break your Neovim install.
    version = false, -- always use the latest git commit
    -- version = "*", -- try installing the latest stable version for plugins that support semver
  },
  install = { colorscheme = { "tokyonight", "habamax" } },
  change_detection = { notify = false }, -- sem popup ao salvar a config
  -- Nenhum plugin usa luarocks: desligado evita o erro do :checkhealth e o
  -- download/compilação do hererocks. Se um plugin futuro exigir rocks,
  -- apague esta linha (o lazy instala o hererocks sozinho).
  rocks = { enabled = false },
  checker = {
    enabled = true, -- check for plugin updates periodically
    notify = false, -- notify on update
    frequency = 86400, -- checa 1x por dia (padrão: a cada 1h)
  }, -- automatically check for plugin updates
  performance = {
    rtp = {
      -- disable some rtp plugins
      disabled_plugins = {
        "gzip",
        -- "matchit",
        -- "matchparen",
        "netrwPlugin", -- snacks.explorer já substitui o netrw (replace_netrw)
        "tarPlugin",
        "tohtml",
        "tutor",
        "zipPlugin",
      },
    },
  },
})
