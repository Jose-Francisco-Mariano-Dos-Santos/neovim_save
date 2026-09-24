------------------------------------------------------------------
-- DEVCHECK — tudo o que esta config precisa fora do Neovim
--
-- Verifica programas, pacotes do sistema, fonte e clipboard; lista o que
-- falta e instala (pacotes pelo gerenciador do sistema, o resto em
-- ~/.local/bin sem sudo). Funciona em apt, dnf, pacman e zypper, x86_64
-- e arm64.
--
-- Sistema novo (antes mesmo dos plugins existirem):
--     nvim -l ~/.config/nvim/lua/custom/devcheck.lua          interativo
--     nvim -l ~/.config/nvim/lua/custom/devcheck.lua --list   só lista
--     nvim -l ~/.config/nvim/lua/custom/devcheck.lua --yes    instala tudo
--   No fim, oferece restaurar os plugins nas versões do lazy-lock.json.
--
-- Dentro do Neovim:  :DevCheck
--     i = instalar o que falta (terminal)   y = copiar comando da linha
--     Y = copiar comando que instala tudo   q = fechar
--
-- Para acrescentar uma ferramenta: adicione em M.groups (bin, why e
-- pkg e/ou script). Não depende de nenhum plugin nem de outro módulo.
------------------------------------------------------------------
local M = {}

---------------------------------------------------------------
-- Gerenciadores de pacote
---------------------------------------------------------------
---@class DevManager
---@field name string
---@field bin string
---@field update? string
---@field install string

---@type DevManager[]
M.managers = {
  { name = "apt", bin = "apt-get", update = "sudo apt-get update", install = "sudo apt-get install -y" },
  { name = "dnf", bin = "dnf", install = "sudo dnf install -y" },
  { name = "pacman", bin = "pacman", update = "sudo pacman -Sy", install = "sudo pacman -S --needed --noconfirm" },
  { name = "zypper", bin = "zypper", update = "sudo zypper refresh", install = "sudo zypper install -y" },
}

---@return DevManager?
function M.manager()
  for _, m in ipairs(M.managers) do
    if vim.fn.executable(m.bin) == 1 then
      return m
    end
  end
end

---------------------------------------------------------------
-- Instaladores sem sudo (vão para ~/.local/bin)
---------------------------------------------------------------
-- A = amd64|arm64 · X = x86_64|arm64 · latest dono/repo = última tag no GitHub
M.prelude = [[
set -e
B="$HOME/.local/bin"; mkdir -p "$B"
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT; cd "$W"
case "$(uname -m)" in
  x86_64) A=amd64; X=x86_64 ;;
  aarch64|arm64) A=arm64; X=arm64 ;;
  *) echo "arquitetura $(uname -m) não suportada"; exit 1 ;;
esac
latest() { curl -fsSL "https://api.github.com/repos/$1/releases/latest" | grep -o '"tag_name": *"[^"]*"' | cut -d'"' -f4; }
]]

local scripts = {
  lazygit = [[v=$(latest jesseduffield/lazygit)
curl -fsSL "https://github.com/jesseduffield/lazygit/releases/download/$v/lazygit_${v#v}_Linux_$X.tar.gz" | tar xz lazygit
install -m755 lazygit "$B/"]],
  nerdfont = [[v=$(latest ryanoasis/nerd-fonts)
D="$HOME/.local/share/fonts/JetBrainsMonoNerd"; mkdir -p "$D"
curl -fsSLo font.tar.xz "https://github.com/ryanoasis/nerd-fonts/releases/download/$v/JetBrainsMono.tar.xz"
tar xJf font.tar.xz -C "$D"
fc-cache -f "$D"
echo ">> Escolha 'JetBrainsMono Nerd Font' nas preferências do seu terminal"]],
  gradle = [[url=$(curl -fsSL https://services.gradle.org/versions/current | grep -o '"downloadUrl" *: *"[^"]*"' | cut -d'"' -f4)
curl -fsSLo gradle.zip "$url"
rm -rf "$HOME/.local/gradle"; mkdir -p "$HOME/.local/gradle"
unzip -q gradle.zip -d "$HOME/.local/gradle"
ln -sf "$(ls -d "$HOME"/.local/gradle/gradle-*)/bin/gradle" "$B/gradle"]],
  oci = [[bash -c "$(curl -fsSL https://raw.githubusercontent.com/oracle/oci-cli/master/scripts/install/install.sh)" -- --accept-all-defaults --exec-dir "$B"
echo ">> Depois rode: oci setup config (passo a passo em :Servers vps)"]],
  cloudflared = [[curl -fsSLo cloudflared "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-$A"
install -m755 cloudflared "$B/"]],
  kubectl = [[v=$(curl -fsSL https://dl.k8s.io/release/stable.txt)
curl -fsSLo kubectl "https://dl.k8s.io/release/$v/bin/linux/$A/kubectl"
install -m755 kubectl "$B/"]],
  k9s = [[curl -fsSL "https://github.com/derailed/k9s/releases/latest/download/k9s_Linux_$A.tar.gz" | tar xz k9s
install -m755 k9s "$B/"]],
  helm = [[v=$(latest helm/helm)
curl -fsSL "https://get.helm.sh/helm-$v-linux-$A.tar.gz" | tar xz
install -m755 "linux-$A/helm" "$B/"]],
  tofu = [[v=$(latest opentofu/opentofu)
curl -fsSLo tofu.zip "https://github.com/opentofu/opentofu/releases/download/$v/tofu_${v#v}_linux_$A.zip"
unzip -oq tofu.zip tofu
install -m755 tofu "$B/"]],
  lazydocker = [[v=$(latest jesseduffield/lazydocker)
curl -fsSL "https://github.com/jesseduffield/lazydocker/releases/download/$v/lazydocker_${v#v}_Linux_$X.tar.gz" | tar xz lazydocker
install -m755 lazydocker "$B/"]],
  aws = [[curl -fsSLo aws.zip "https://awscli.amazonaws.com/awscli-exe-linux-$(uname -m).zip"
unzip -q aws.zip
./aws/install -i "$HOME/.local/aws-cli" -b "$B" --update]],
  gcloud = [[G=$([ "$A" = amd64 ] && echo x86_64 || echo arm)
curl -fsSL "https://dl.google.com/dl/cloudsdk/channels/rapid/downloads/google-cloud-cli-linux-$G.tar.gz" | tar xz -C "$HOME/.local"
"$HOME/.local/google-cloud-sdk/install.sh" --quiet --usage-reporting=false --path-update=false --command-completion=false
for b in gcloud gsutil bq; do ln -sf "$HOME/.local/google-cloud-sdk/bin/$b" "$B/$b"; done]],
}

---------------------------------------------------------------
-- Checagens especiais
---------------------------------------------------------------
local function has_nerd_font()
  if vim.fn.executable("fc-list") == 0 then
    return nil
  end
  local out = vim.fn.system({ "fc-list", ":", "family" })
  return out:find("Nerd Font") and "Nerd Font" or nil
end

--- GitHub por SSH: a porta 22 costuma ser bloqueada em redes de empresa,
--- faculdade e alguns provedores. Só verifica; a correção (porta 443) fica
--- explicada no README (seção 1.6) — nada é alterado sozinho.
local function github_ssh()
  local cfg = io.open(vim.fn.expand("~/.ssh/config"), "r")
  if cfg then
    local text = cfg:read("*a")
    cfg:close()
    if text:find("ssh%.github%.com") then
      return "via porta 443"
    end
  end
  if vim.fn.executable("timeout") == 0 or vim.fn.executable("bash") == 0 then
    return nil
  end
  local ok, res = pcall(function()
    return vim.system({ "timeout", "3", "bash", "-c", "exec 3<>/dev/tcp/github.com/22" }):wait()
  end)
  return ok and res.code == 0 and "porta 22 ok" or nil
end

local function has_venv()
  if vim.fn.executable("python3") == 0 then
    return nil
  end
  vim.fn.system({ "python3", "-c", "import ensurepip, venv" })
  return vim.v.shell_error == 0 and "venv" or nil
end

local function wayland()
  return (vim.env.WAYLAND_DISPLAY or "") ~= "" or vim.env.XDG_SESSION_TYPE == "wayland"
end

---------------------------------------------------------------
-- Ferramentas
---------------------------------------------------------------
---@class DevTool
---@field bin? string|string[]        executável (qualquer um da lista serve)
---@field check? fun():string?        checagem própria (retorna o que achou)
---@field label? string               nome exibido (padrão: primeiro bin)
---@field why string
---@field pkg? string|table<string,string>|fun(pm:string):string  pacote(s); tabela por gerenciador
---@field script? string              instalador sem sudo (usa M.prelude)
---@field post? string                comando depois de instalar o pacote

local build = { apt = "build-essential", dnf = "gcc gcc-c++ make", pacman = "base-devel", zypper = "gcc gcc-c++ make" }

---@type {name:string, tools:DevTool[]}[]
M.groups = {
  {
    name = "Essencial (Neovim / LazyVim)",
    tools = {
      { bin = "git", why = "lazy.nvim baixa os plugins", pkg = "git" },
      { bin = "curl", why = "downloads do Mason e destes instaladores", pkg = "curl" },
      { bin = "unzip", why = "Mason extrai pacotes", pkg = "unzip" },
      { bin = "tar", why = "Mason extrai pacotes", pkg = "tar" },
      { bin = "gzip", why = "Mason extrai pacotes", pkg = "gzip" },
      { bin = { "cc", "gcc" }, label = "gcc/make", why = "compilar parsers do tree-sitter", pkg = build },
      { bin = "node", why = "LSPs (TS, HTML, CSS, JSON...), prettier, eslint", pkg = "nodejs" },
      { bin = "npm", why = "Mason instala LSPs de Node", pkg = "npm" },
      { bin = "python3", why = "Mason (pacotes pip)", pkg = { apt = "python3", dnf = "python3", pacman = "python", zypper = "python3" } },
      { check = has_venv, label = "python3-venv", why = "Mason cria ambientes para pacotes pip (sqlfluff...)", pkg = { apt = "python3-venv", dnf = "python3", pacman = "python", zypper = "python3" } },
      {
        bin = { "xclip", "xsel", "wl-copy" },
        label = "clipboard",
        why = "copiar/colar com o sistema (clipboard=unnamedplus)",
        pkg = function()
          return wayland() and "wl-clipboard" or "xclip"
        end,
      },
      { bin = "rg", why = "busca de texto (<leader>/, <leader>sg, <leader>sr)", pkg = "ripgrep" },
      { bin = { "fd", "fdfind" }, label = "fd", why = "busca de arquivos (<leader><space>)", pkg = { apt = "fd-find", dnf = "fd-find", pacman = "fd", zypper = "fd" } },
      { bin = "lazygit", why = "git em tela cheia (<leader>gg)", script = scripts.lazygit },
      { check = has_nerd_font, label = "Nerd Font", why = "ícones da interface", script = scripts.nerdfont },
    },
  },
  {
    name = "C++",
    tools = {
      { bin = "g++", why = "compilar (<leader>rf, <leader>rx, <leader>rd)", pkg = build },
      { bin = "cmake", why = "projetos CMake (<leader>m)", pkg = "cmake" },
      { bin = "ninja", why = "build rápido do CMake", pkg = { apt = "ninja-build", dnf = "ninja-build", pacman = "ninja", zypper = "ninja" } },
      { bin = "gdb", why = "debugger alternativo", pkg = "gdb" },
      { bin = "valgrind", why = "vazamentos de memória (além dos sanitizers)", pkg = "valgrind" },
    },
  },
  {
    name = "Java / Spring Boot",
    tools = {
      { bin = "java", why = "liga jdtls, debug, testes e Spring Boot tools", pkg = { apt = "openjdk-21-jdk", dnf = "java-21-openjdk-devel", pacman = "jdk21-openjdk", zypper = "java-21-openjdk-devel" } },
      { bin = "mvn", why = "projetos Maven", pkg = "maven" },
      { bin = "gradle", why = "projetos Gradle (ou o ./gradlew do projeto)", script = scripts.gradle },
    },
  },
  {
    name = "Web (front-end)",
    tools = {
      { bin = { "chromium", "chromium-browser", "google-chrome", "google-chrome-stable", "brave-browser", "microsoft-edge" }, label = "chromium", why = "debug no Chrome (<leader>dc)", pkg = "chromium" },
      { bin = "firefox", why = "debug no Firefox", pkg = "firefox" },
    },
  },
  {
    name = "Back-end",
    tools = {
      { bin = "php", why = "liga PHP/Laravel (intelephense, Blade, artisan)", pkg = { apt = "php-cli php-xml php-mbstring php-curl php-sqlite3", dnf = "php-cli php-xml php-mbstring php-pdo", pacman = "php php-sqlite", zypper = "php8 php8-mbstring php8-sqlite" } },
      { bin = "composer", why = "pacotes PHP / criar projeto Laravel", pkg = "composer" },
      { bin = "go", why = "liga Go (gopls, delve, testes)", pkg = { apt = "golang-go", dnf = "golang", pacman = "go", zypper = "go" } },
      { bin = "psql", why = "cliente PostgreSQL (<leader>D)", pkg = { apt = "postgresql-client", dnf = "postgresql", pacman = "postgresql", zypper = "postgresql" } },
      { bin = { "mysql", "mariadb" }, label = "mysql", why = "cliente MySQL/MariaDB (<leader>D)", pkg = { apt = "mariadb-client", dnf = "mariadb", pacman = "mariadb-clients", zypper = "mariadb-client" } },
      { bin = "sqlite3", why = "cliente SQLite (<leader>D)", pkg = { apt = "sqlite3", dnf = "sqlite", pacman = "sqlite", zypper = "sqlite3" } },
    },
  },
  {
    name = "Cloud native",
    tools = {
      {
        bin = { "docker", "podman" },
        label = "docker",
        why = "liga Docker (Dockerfile/compose, <leader>k)",
        pkg = { apt = "docker.io docker-compose-v2", dnf = "moby-engine docker-compose", pacman = "docker docker-compose", zypper = "docker docker-compose" },
        post = 'sudo usermod -aG docker "$USER" && echo ">> Docker sem sudo: saia e entre de novo na sessão"',
      },
      { bin = "kubectl", why = "Kubernetes (<leader>ka/kd/kc)", script = scripts.kubectl },
      { bin = "k9s", why = "painel do cluster (<leader>kk)", script = scripts.k9s },
      { bin = "helm", why = "liga Helm", script = scripts.helm },
      { bin = { "tofu", "terraform" }, label = "tofu", why = "liga Terraform/OpenTofu (AWS/GCP)", script = scripts.tofu },
      { bin = "lazydocker", why = "painel do Docker (<leader>kD)", script = scripts.lazydocker },
      { bin = "aws", why = "AWS CLI", script = scripts.aws },
      { bin = "gcloud", why = "Google Cloud CLI", script = scripts.gcloud },
    },
  },
  {
    name = "Servidores e rede",
    tools = {
      { bin = "ss", why = "portas escutando (:Servers portas)", pkg = { apt = "iproute2", dnf = "iproute", pacman = "iproute2", zypper = "iproute2" } },
      { bin = "ip", why = "interfaces, IPs e rotas (:Servers rede)", pkg = { apt = "iproute2", dnf = "iproute", pacman = "iproute2", zypper = "iproute2" } },
      { bin = "ssh", why = "servidores remotos e túneis (<leader>kr/kt)", pkg = { apt = "openssh-client", dnf = "openssh-clients", pacman = "openssh", zypper = "openssh-clients" } },
      { bin = "ufw", why = "firewall local (<leader>kf)", pkg = "ufw" },
      { bin = "rsync", why = "deploy de projetos para servidores (<leader>kw)", pkg = "rsync" },
      { bin = "oci", why = "Oracle Cloud: criar VPS e abrir portas pelo Neovim (<leader>kv)", script = scripts.oci },
      { bin = "cloudflared", why = "link temporário na internet para pasta/app (<leader>ke)", script = scripts.cloudflared },
      {
        check = github_ssh,
        label = "GitHub SSH",
        why = "git push por SSH — porta 22 bloqueada nesta rede? use a 443 (README, seção 1.6)",
      },
    },
  },
}

---------------------------------------------------------------
-- Verificação
---------------------------------------------------------------
local function label(tool)
  return tool.label or (type(tool.bin) == "table" and tool.bin[1] or tool.bin)
end

---@return string? found o que foi encontrado (nil = falta)
function M.found(tool)
  if tool.check then
    return tool.check()
  end
  for _, bin in ipairs(type(tool.bin) == "table" and tool.bin or { tool.bin }) do
    if vim.fn.executable(bin) == 1 then
      return bin
    end
  end
end

---@param pm? DevManager
---@return string?
function M.pkg_for(tool, pm)
  local p = tool.pkg
  if type(p) == "function" then
    return p(pm and pm.name or "")
  elseif type(p) == "table" then
    return pm and p[pm.name] or nil
  end
  return p
end

---@return {name:string, items:{tool:DevTool, found:string?}[], missing:DevTool[]}[]
function M.status()
  local result = {}
  for _, group in ipairs(M.groups) do
    local g = { name = group.name, items = {}, missing = {} }
    for _, tool in ipairs(group.tools) do
      local found = M.found(tool)
      g.items[#g.items + 1] = { tool = tool, found = found }
      if not found then
        g.missing[#g.missing + 1] = tool
      end
    end
    result[#result + 1] = g
  end
  return result
end

--- Script bash que instala as ferramentas pedidas
---@param tools DevTool[]
---@return string script, string[] manual o que não dá para instalar automaticamente
function M.install_script(tools)
  local pm = M.manager()
  local pkgs, seen, posts, manual = {}, {}, {}, {}
  local parts = { "#!/usr/bin/env bash", M.prelude }
  for _, tool in ipairs(tools) do
    local pkg = M.pkg_for(tool, pm)
    if pkg and pm then
      for name in pkg:gmatch("%S+") do
        if not seen[name] then
          seen[name] = true
          pkgs[#pkgs + 1] = name
        end
      end
      if tool.post then
        posts[#posts + 1] = tool.post
      end
    elseif tool.script then
      parts[#parts + 1] = ("echo; echo '==> %s'\n(\n%s\n) || echo '!! falhou: %s'"):format(label(tool), tool.script, label(tool))
    else
      manual[#manual + 1] = label(tool)
    end
  end
  if #pkgs > 0 then
    local cmd = pm.install .. " " .. table.concat(pkgs, " ")
    if pm.update then
      cmd = pm.update .. " && " .. cmd
    end
    table.insert(parts, 3, "echo '==> pacotes do sistema (" .. pm.name .. ")'\n" .. cmd)
  end
  vim.list_extend(parts, posts)
  parts[#parts + 1] = "echo; echo '==> pronto'"
  return table.concat(parts, "\n\n") .. "\n", manual
end

---------------------------------------------------------------
-- Janela dentro do Neovim (:DevCheck)
---------------------------------------------------------------
function M.open()
  local pm = M.manager()
  local lines, cmds, all_missing = {}, {}, {}
  local ok_count, total = 0, 0
  for _, g in ipairs(M.status()) do
    lines[#lines + 1] = "## " .. g.name
    for _, it in ipairs(g.items) do
      total = total + 1
      if it.found then
        ok_count = ok_count + 1
        lines[#lines + 1] = ("  ✓ %-12s %s"):format(it.found, it.tool.why)
      else
        all_missing[#all_missing + 1] = it.tool
        local pkg = M.pkg_for(it.tool, pm)
        local how = pkg and pm and (pm.install .. " " .. pkg) or (it.tool.script and "instalador em ~/.local/bin (tecla i)") or "instale manualmente"
        lines[#lines + 1] = ("  ✗ %-12s %s"):format(label(it.tool), it.tool.why)
        lines[#lines + 1] = "      $ " .. how
        cmds[#lines] = pkg and pm and how or nil
      end
    end
    lines[#lines + 1] = ""
  end
  local header = {
    ("# Ferramentas: %d de %d instaladas · sistema: %s"):format(ok_count, total, pm and pm.name or "gerenciador desconhecido"),
    "  i = instalar o que falta · y = copiar comando da linha · Y = copiar tudo · q = fechar",
    "",
  }
  local offset = #header
  vim.list_extend(header, lines)
  local line_cmd = {}
  for l, c in pairs(cmds) do
    line_cmd[l + offset] = c
  end

  local function copy(text)
    if text then
      vim.fn.setreg("+", text)
      vim.notify("Copiado para o clipboard", vim.log.levels.INFO, { title = "DevCheck" })
    end
  end

  local win
  win = Snacks.win({
    text = header,
    title = " DevCheck ",
    title_pos = "center",
    border = "rounded",
    width = 0.8,
    height = math.min(#header + 1, math.floor(vim.o.lines * 0.85)),
    bo = { filetype = "markdown", modifiable = false },
    wo = { wrap = false, conceallevel = 2 },
    keys = {
      q = "close",
      y = function()
        copy(line_cmd[vim.fn.line(".")] or line_cmd[vim.fn.line(".") + 1])
      end,
      Y = function()
        copy(#all_missing > 0 and M.install_script(all_missing) or nil)
      end,
      i = function()
        if #all_missing == 0 then
          vim.notify("Nada faltando", vim.log.levels.INFO, { title = "DevCheck" })
          return
        end
        win:close()
        -- mesmo fluxo interativo do terminal (pergunta antes de instalar)
        local nvim = vim.v.progpath
        Snacks.terminal.open({ nvim, "-l", debug.getinfo(1, "S").source:sub(2) }, {
          auto_close = false,
          win = { position = "float", width = 0.85, height = 0.85, title = " DevCheck: instalação " },
        })
      end,
    },
  })
end

---------------------------------------------------------------
-- Modo terminal: nvim -l devcheck.lua [--list|--yes]
---------------------------------------------------------------
local tty = vim.uv.guess_handle(1) == "tty"
-- print() do `nvim -l` escapa códigos de controle; escreve direto no stdout
local function print(...)
  io.stdout:write(table.concat(vim.tbl_map(tostring, { ... }), "\t") .. "\n")
  io.stdout:flush()
end
local function c(code, s)
  return tty and ("\27[" .. code .. "m" .. s .. "\27[0m") or s
end

local function ask(question, default)
  io.write(question .. " ")
  io.flush()
  local answer = io.read("*l")
  if answer == nil or answer == "" then
    return default
  end
  return answer:lower():sub(1, 1)
end

local function print_status(status, pm)
  local ok_count, total = 0, 0
  for _, g in ipairs(status) do
    print(c("1;34", "\n" .. g.name))
    for _, it in ipairs(g.items) do
      total = total + 1
      if it.found then
        ok_count = ok_count + 1
        print(("  %s %-13s %s"):format(c("32", "✓"), it.found, c("2", it.tool.why)))
      else
        local pkg = M.pkg_for(it.tool, pm)
        local how = pkg and ("pacote: " .. pkg) or (it.tool.script and "instalador em ~/.local/bin" or "manual")
        print(("  %s %-13s %s %s"):format(c("31", "✗"), label(it.tool), it.tool.why, c("33", "(" .. how .. ")")))
      end
    end
  end
  print(("\n%d de %d instaladas · sistema: %s"):format(ok_count, total, pm and pm.name or "gerenciador desconhecido"))
end

local function run_script(script)
  local file = os.tmpname() .. "-devcheck.sh"
  local f = assert(io.open(file, "w"))
  f:write(script)
  f:close()
  local ok = os.execute("bash " .. vim.fn.shellescape(file))
  os.remove(file)
  return ok == 0 or ok == true
end

function M.cli(args)
  local flags = {}
  for _, a in ipairs(args or {}) do
    flags[a] = true
  end
  local pm = M.manager()
  print(c("1", "DevCheck — dependências da config do Neovim"))
  local status = M.status()
  print_status(status, pm)
  if flags["--list"] then
    return
  end

  -- escolher o que instalar
  local chosen = {}
  local any = false
  for _, g in ipairs(status) do
    any = any or #g.missing > 0
  end
  if any then
    local mode = flags["--yes"] and "t" or ask("\nInstalar o que falta? [t]udo / [g]rupo a grupo / [n]ão (padrão n):", "n")
    for _, g in ipairs(status) do
      if #g.missing > 0 then
        local names = table.concat(vim.tbl_map(label, g.missing), ", ")
        if mode == "t" or (mode == "g" and ask(("  %s: %s? [s/N]"):format(g.name, names), "n") == "s") then
          vim.list_extend(chosen, g.missing)
        end
      end
    end
  else
    print(c("32", "\nTudo instalado!"))
  end

  if #chosen > 0 then
    local script, manual = M.install_script(chosen)
    if #manual > 0 then
      print(c("33", "\nSem instalador automático (instale manualmente): " .. table.concat(manual, ", ")))
    end
    print(c("2", "\nVai executar (pacotes pedem a senha do sudo):"))
    print(c("2", (script:gsub(vim.pesc(M.prelude), "[prelúdio]\n"))))
    if flags["--yes"] or ask("Executar? [S/n]", "s") == "s" then
      run_script(script)
      print(c("1", "\nDepois da instalação:"))
      print_status(M.status(), pm)
    end
  end

  -- plugins nas versões do lazy-lock.json
  local config = vim.fn.stdpath("config")
  if vim.uv.fs_stat(config .. "/lazy-lock.json") and not flags["--no-plugins"] then
    local answer = flags["--yes"] and "s" or ask("\nRestaurar os plugins nas versões do lazy-lock.json (Lazy restore)? [s/N]", "n")
    if answer == "s" then
      os.execute(vim.fn.shellescape(vim.v.progpath) .. ' --headless "+Lazy! restore" +qa')
      print(c("32", "Plugins restaurados. LSPs, formatters e parsers do tree-sitter são instalados na primeira abertura do nvim."))
    end
  end
end

-- executado via `nvim -l .../devcheck.lua`
if _G.arg and _G.arg[0] and _G.arg[0]:match("devcheck%.lua$") then
  M.cli(_G.arg)
end

return M
