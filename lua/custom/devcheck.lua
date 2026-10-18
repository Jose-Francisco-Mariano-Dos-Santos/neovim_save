------------------------------------------------------------------
-- DEVCHECK — tudo o que esta config precisa fora do Neovim
--
-- Verifica programas, pacotes do sistema, fonte e clipboard; lista o que
-- falta e instala pelo gerenciador do sistema:
--   Linux   apt, dnf, pacman, zypper (+ instaladores sem sudo em ~/.local/bin)
--   macOS   Homebrew (https://brew.sh)
--   Windows winget (já vem no Windows 10/11)
-- x86_64 e arm64. O que não tiver pacote aparece com a instrução manual.
--
-- Sistema novo (antes mesmo dos plugins existirem):
--     nvim -l ~/.config/nvim/lua/custom/devcheck.lua          interativo
--     nvim -l ~/.config/nvim/lua/custom/devcheck.lua --list   só lista
--     nvim -l ~/.config/nvim/lua/custom/devcheck.lua --yes    instala tudo
--     nvim -l ~/.config/nvim/lua/custom/devcheck.lua --opcionais   pergunta também os opcionais (○)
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

-- sistema (este arquivo roda também com `nvim -l`, sem nenhum módulo)
local IS_WIN = vim.fn.has("win32") == 1
local IS_MAC = not IS_WIN and vim.fn.has("mac") == 1
M.os = IS_WIN and "windows" or (IS_MAC and "mac" or "linux")
local OS_NAME = { windows = "Windows", mac = "macOS", linux = "Linux" }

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
  { name = "apt", os = "linux", bin = "apt-get", update = "sudo apt-get update", install = "sudo apt-get install -y" },
  { name = "dnf", os = "linux", bin = "dnf", install = "sudo dnf install -y" },
  {
    name = "pacman",
    os = "linux",
    bin = "pacman",
    update = "sudo pacman -Sy",
    install = "sudo pacman -S --needed --noconfirm",
  },
  { name = "zypper", os = "linux", bin = "zypper", update = "sudo zypper refresh", install = "sudo zypper install -y" },
  { name = "brew", os = "mac", bin = "brew", update = "brew update", install = "brew install" },
  {
    name = "winget",
    os = "windows",
    bin = "winget",
    install = "winget install -e --accept-source-agreements --accept-package-agreements --id",
  },
}

---@return DevManager?
function M.manager()
  for _, m in ipairs(M.managers) do
    if m.os == M.os and vim.fn.executable(m.bin) == 1 then
      return m
    end
  end
end

--- como conseguir o gerenciador quando ele falta
M.manager_hint = {
  mac = "instale o Homebrew: https://brew.sh",
  windows = "atualize o 'Instalador de Aplicativo' na Microsoft Store (traz o winget)",
  linux = "gerenciador de pacotes não reconhecido",
}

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

-- pasta desta config (este arquivo é lua/custom/devcheck.lua)
M.config_dir = vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(vim.fs.normalize(debug.getinfo(1, "S").source:sub(2)))))

local scripts = {
  -- num ambiente próprio: não mexe no Python do sistema nem pede sudo
  platformio = [[python3 -m venv "$HOME/.local/platformio"
"$HOME/.local/platformio/bin/pip" install -q -U platformio
for b in pio platformio; do ln -sf "$HOME/.local/platformio/bin/$b" "$B/$b"; done]],
  esp = ('ln -sf "%s/bin/esp" "$B/esp"'):format(M.config_dir),
  -- a porta serial (/dev/ttyUSB0) é do grupo dialout (uucp no Arch)
  serial = [[g=""; for n in dialout uucp; do getent group "$n" >/dev/null && { g=$n; break; }; done
if [ -z "$g" ]; then
  echo "!! este sistema não tem o grupo dialout nem uucp (no openSUSE: sudo zypper install system-group-hardware)"
  echo "   com a placa ligada, veja de que grupo é a porta: ls -l /dev/ttyUSB0"
  exit 1
fi
sudo usermod -aG "$g" "$USER"
echo ">> Entrou no grupo $g: saia da sessão e entre de novo para valer"]],
  lazygit = [[v=$(latest jesseduffield/lazygit)
curl -fsSL "https://github.com/jesseduffield/lazygit/releases/download/$v/lazygit_${v#v}_Linux_$X.tar.gz" | tar xz lazygit
install -m755 lazygit "$B/"]],
  nerdfont = [[v=$(latest ryanoasis/nerd-fonts)
D="$HOME/.local/share/fonts/JetBrainsMonoNerd"; mkdir -p "$D"
curl -fsSLo font.tar.xz "https://github.com/ryanoasis/nerd-fonts/releases/download/$v/JetBrainsMono.tar.xz"
tar xJf font.tar.xz -C "$D"
fc-cache -f "$D"
echo ">> Escolha 'JetBrainsMono Nerd Font' nas preferências do seu terminal"]],
  -- clientes de banco que as distros não empacotam (para o <leader>D)
  mongosh = [[v=$(latest mongodb-js/mongosh)
curl -fsSL "https://github.com/mongodb-js/mongosh/releases/download/$v/mongosh-${v#v}-linux-$([ "$A" = amd64 ] && echo x64 || echo arm64).tgz" | tar xz
install -m755 mongosh-*/bin/mongosh "$B/"
cp mongosh-*/bin/mongosh_crypt_v1.so "$B/" 2>/dev/null || true]],
  sqlcmd = [[v=$(latest microsoft/go-sqlcmd)
curl -fsSLo sqlcmd.tar.bz2 "https://github.com/microsoft/go-sqlcmd/releases/download/$v/sqlcmd-linux-$A.tar.bz2"
tar xjf sqlcmd.tar.bz2 sqlcmd
install -m755 sqlcmd "$B/"]],
  cqlsh = [[python3 -m venv "$HOME/.local/cqlsh"
"$HOME/.local/cqlsh/bin/pip" install -q -U cqlsh
ln -sf "$HOME/.local/cqlsh/bin/cqlsh" "$B/cqlsh"]],
  -- juliaup: instalador oficial, guarda as versões em ~/.juliaup (sem sudo)
  julia = [[curl -fsSL https://install.julialang.org | sh -s -- --yes
ln -sf "$HOME/.juliaup/bin/julia" "$B/julia"]],
  -- rustup: instalador oficial, tudo em ~/.cargo e ~/.rustup (sem sudo)
  rust = [[curl --proto '=https' --tlsv1.2 -fsSL https://sh.rustup.rs | sh -s -- -y
for b in cargo rustc rustup; do ln -sf "$HOME/.cargo/bin/$b" "$B/$b"; done]],
  -- última versão estável de ziglang.org (os pacotes das distribuições costumam estar atrasados)
  zig = [[arq=$(uname -m)
url=$(curl -fsSL https://ziglang.org/download/index.json | grep -o "https://ziglang.org/download/[0-9.]*/zig-$arq-linux-[0-9.]*\.tar\.xz" | sort -V | tail -1)
[ -n "$url" ] || { echo "!! não achei o Zig para $arq em https://ziglang.org/download"; exit 1; }
curl -fsSL "$url" | tar -xJ
rm -rf "$HOME/.local/zig"; mv zig-*-linux-* "$HOME/.local/zig"
ln -sf "$HOME/.local/zig/zig" "$B/zig"]],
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
  -- engenharia reversa (<leader>B)
  -- CFR: um .jar só; o comando `cfr` é um atalho para `java -jar`
  cfr = [[v=$(latest leibnitz27/cfr)
D="$HOME/.local/share/cfr"; mkdir -p "$D"
curl -fsSLo "$D/cfr.jar" "https://github.com/leibnitz27/cfr/releases/download/$v/cfr-$v.jar"
printf '#!/bin/sh\nexec java -jar "%s/cfr.jar" "$@"\n' "$D" > "$B/cfr"
chmod +x "$B/cfr"]],
  -- GEF: um arquivo só; o gdb carrega pelo ~/.gdbinit (a linha só é acrescentada se faltar)
  gef = [[curl -fsSLo "$HOME/.gef.py" https://raw.githubusercontent.com/hugsy/gef/main/gef.py
touch "$HOME/.gdbinit"
grep -q 'gef.py' "$HOME/.gdbinit" || echo 'source ~/.gef.py' >> "$HOME/.gdbinit"
echo ">> GEF ligado no gdb. Para desligar: apague a linha 'source ~/.gef.py' do ~/.gdbinit"]],
  -- Ghidra: ~400 MB de download, ~1 GB instalado; precisa do JDK 21 (grupo Java)
  ghidra = [[url=$(curl -fsSL https://api.github.com/repos/NationalSecurityAgency/ghidra/releases/latest | grep -o '"browser_download_url": *"[^"]*\.zip"' | cut -d'"' -f4 | head -1)
[ -n "$url" ] || { echo "!! não achei o download do Ghidra em github.com/NationalSecurityAgency/ghidra/releases"; exit 1; }
curl -fSLo ghidra.zip "$url"
unzip -q ghidra.zip -d g
rm -rf "$HOME/.local/ghidra"; mv g/ghidra_* "$HOME/.local/ghidra"
ln -sf "$HOME/.local/ghidra/support/analyzeHeadless" "$B/analyzeHeadless"
ln -sf "$HOME/.local/ghidra/ghidraRun" "$B/ghidra"]],
  jadx = [[v=$(latest skylot/jadx)
curl -fsSLo jadx.zip "https://github.com/skylot/jadx/releases/download/$v/jadx-${v#v}.zip"
rm -rf "$HOME/.local/jadx"; mkdir -p "$HOME/.local/jadx"
unzip -q jadx.zip -d "$HOME/.local/jadx"
for b in jadx jadx-gui; do ln -sf "$HOME/.local/jadx/bin/$b" "$B/$b"; done]],
  frida = [[python3 -m venv "$HOME/.local/frida"
"$HOME/.local/frida/bin/pip" install -q -U frida-tools
for b in frida frida-ps frida-trace; do ln -sf "$HOME/.local/frida/bin/$b" "$B/$b"; done]],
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
  if IS_WIN or IS_MAC then
    local dirs = IS_WIN
        and { (vim.env.LOCALAPPDATA or "") .. "/Microsoft/Windows/Fonts", (vim.env.WINDIR or "C:/Windows") .. "/Fonts" }
      or { vim.fn.expand("~/Library/Fonts"), "/Library/Fonts" }
    for _, d in ipairs(dirs) do
      if #vim.fn.glob(d .. "/*Nerd*", false, true) > 0 then
        return "Nerd Font"
      end
    end
    return nil
  end
  if vim.fn.executable("fc-list") == 0 then
    return nil
  end
  local out = vim.fn.system({ "fc-list", ":", "family" })
  return out:find("Nerd Font") and "Nerd Font" or nil
end

--- conexão TCP com timeout, sem shell (igual nos três sistemas)
local function tcp_ok(host, port, ms)
  local done, ok = false, false
  vim.uv.getaddrinfo(host, nil, { family = "inet", socktype = "stream" }, function(err, res)
    if err or not res or not res[1] then
      done = true
      return
    end
    local sock = vim.uv.new_tcp()
    sock:connect(res[1].addr, port, function(cerr)
      ok = not cerr
      done = true
      if not sock:is_closing() then
        sock:close()
      end
    end)
  end)
  vim.wait(ms, function()
    return done
  end, 20)
  return ok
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
  return tcp_ok("github.com", 22, 3000) and "porta 22 ok" or nil
end

local function python()
  for _, p in ipairs({ "python3", "python", "py" }) do
    if vim.fn.executable(p) == 1 then
      return p
    end
  end
end

local function has_venv()
  local py = python()
  if not py then
    return nil
  end
  vim.fn.system({ py, "-c", "import ensurepip, venv" })
  return vim.v.shell_error == 0 and "venv" or nil
end

--- Cairo com os arquivos de desenvolvimento: o pip compila o pycairo (do Manim) com eles
local function has_cairo()
  if vim.fn.executable("pkg-config") == 0 then
    return nil
  end
  vim.fn.system({ "pkg-config", "--exists", "cairo" })
  return vim.v.shell_error == 0 and "cairo" or nil
end

--- cabeçalhos de biblioteca C/C++ instalados (todos os pedidos)? Os templates
--- gráficos compilam com eles; o nome do pacote muda em cada distribuição
local function has_headers(...)
  local dirs = { "/usr/include", "/usr/local/include", "/opt/homebrew/include" }
  if vim.env.VULKAN_SDK then
    dirs[#dirs + 1] = vim.fs.normalize(vim.env.VULKAN_SDK) .. "/include"
  end
  for _, rel in ipairs({ ... }) do
    local here = false
    for _, d in ipairs(dirs) do
      here = here or vim.uv.fs_stat(d .. "/" .. rel) ~= nil
    end
    if not here then
      return nil
    end
  end
  return (select(1, ...)):match("[^/]+$")
end

--- camada de validação do Vulkan (o template vulkan-triangulo liga em Debug)
local function has_vk_validation()
  local sdk = vim.env.VULKAN_SDK and vim.fs.normalize(vim.env.VULKAN_SDK)
  local dirs = {
    "/usr/share/vulkan/explicit_layer.d",
    "/usr/local/share/vulkan/explicit_layer.d",
    "/etc/vulkan/explicit_layer.d",
    "/opt/homebrew/share/vulkan/explicit_layer.d",
    vim.fn.expand("~/.local/share/vulkan/explicit_layer.d"),
    sdk and (sdk .. "/Bin"),
    sdk and (sdk .. "/share/vulkan/explicit_layer.d"),
  }
  for _, d in pairs(dirs) do
    if d and vim.uv.fs_stat(d .. "/VkLayer_khronos_validation.json") then
      return "validation"
    end
  end
end

--- GEF: o gdb carrega pelo ~/.gdbinit
local function has_gef()
  local f = io.open(vim.fn.expand("~/.gdbinit"), "r")
  if not f then
    return nil
  end
  local text = f:read("*a")
  f:close()
  return text:lower():find("gef", 1, true) and "gef" or nil
end

--- Ghidra: analyzeHeadless no PATH, em $GHIDRA_INSTALL_DIR ou nas pastas de costume
--- (a mesma busca de lua/custom/reverso/descompilar.lua, M.ghidra)
local function has_ghidra()
  if vim.fn.executable("analyzeHeadless") == 1 or vim.fn.executable("ghidra-analyzeHeadless") == 1 then
    return "ghidra"
  end
  local name = "analyzeHeadless" .. (IS_WIN and ".bat" or "")
  for _, dir in ipairs({ vim.env.GHIDRA_INSTALL_DIR or "", "~/.local/ghidra", "/opt/ghidra", "/usr/share/ghidra" }) do
    if dir ~= "" and vim.uv.fs_stat(vim.fs.normalize(dir) .. "/support/" .. name) then
      return "ghidra"
    end
  end
end

--- grupo que pode abrir a porta serial da placa (Linux)
local function serial_group()
  local groups = " " .. vim.trim(vim.fn.system({ "id", "-nG" })) .. " "
  for _, g in ipairs({ "dialout", "uucp" }) do
    if groups:find(" " .. g .. " ", 1, true) then
      return g
    end
  end
end

--- Windows: o bash que vem com o Git (o script bin/esp é bash). O bash.exe do
--- System32 é o WSL e não serve. A mesma busca de lua/custom/codigo/esp.lua (M.bash).
local function git_bash()
  local found = {}
  local git = vim.fn.exepath("git")
  if git ~= "" then
    local dir = vim.fs.dirname(vim.fs.normalize(git))
    for _ = 1, 3 do
      found[#found + 1] = dir .. "/bin/bash.exe"
      dir = vim.fs.dirname(dir)
    end
  end
  for _, var in ipairs({ "ProgramFiles", "ProgramFiles(x86)", "LocalAppData" }) do
    local base = vim.env[var]
    if base then
      found[#found + 1] = vim.fs.normalize(base) .. (var == "LocalAppData" and "/Programs" or "") .. "/Git/bin/bash.exe"
    end
  end
  for _, c in ipairs(found) do
    if vim.fn.executable(c) == 1 then
      return c
    end
  end
end

--- navegador: no macOS/Windows os apps não ficam no PATH
local function browser(kind)
  return function()
    local bins = kind == "chrome"
        and {
          "chromium",
          "chromium-browser",
          "google-chrome",
          "google-chrome-stable",
          "brave-browser",
          "microsoft-edge",
        }
      or { "firefox" }
    for _, b in ipairs(bins) do
      if vim.fn.executable(b) == 1 then
        return b
      end
    end
    local apps = kind == "chrome"
        and (IS_MAC and {
          "/Applications/Google Chrome.app",
          "/Applications/Chromium.app",
          "/Applications/Brave Browser.app",
          "/Applications/Microsoft Edge.app",
        } or {
          (vim.env.ProgramFiles or "") .. "/Google/Chrome/Application/chrome.exe",
          (vim.env["ProgramFiles(x86)"] or "") .. "/Microsoft/Edge/Application/msedge.exe",
        })
      or (
        IS_MAC and { "/Applications/Firefox.app" } or { (vim.env.ProgramFiles or "") .. "/Mozilla Firefox/firefox.exe" }
      )
    for _, a in ipairs(apps) do
      if vim.uv.fs_stat(a) then
        return vim.fs.basename(a):gsub("%.app$", ""):gsub("%.exe$", "")
      end
    end
  end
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
---@field script? string              instalador sem sudo (usa M.prelude) — só Linux
---@field post? string                comando depois de instalar o pacote — só Linux
---@field brew? string                fórmula do Homebrew ("cask:nome" para apps)
---@field winget? string              ID do winget
---@field manual? table<string,string> instrução por sistema quando não há pacote
---@field only? string[]              só aparece nestes sistemas ("linux","mac","windows")
---@field optional? boolean           pesado ou de uso raro: não conta como faltando; instala só com --opcionais

local build = { apt = "build-essential", dnf = "gcc gcc-c++ make", pacman = "base-devel", zypper = "gcc gcc-c++ make" }

---@type {name:string, tools:DevTool[]}[]
M.groups = {
  {
    name = "Essencial (Neovim / LazyVim)",
    tools = {
      { bin = "git", why = "lazy.nvim baixa os plugins", pkg = "git", brew = "git", winget = "Git.Git" },
      {
        bin = "curl",
        why = "downloads do Mason e destes instaladores",
        pkg = "curl",
        brew = "curl",
        winget = "cURL.cURL",
      },
      { bin = "unzip", why = "Mason extrai pacotes", pkg = "unzip", only = { "linux", "mac" } },
      { bin = "tar", why = "Mason extrai pacotes (no Windows já vem)", pkg = "tar", brew = "gnu-tar" },
      { bin = "gzip", why = "Mason extrai pacotes", pkg = "gzip", only = { "linux", "mac" } },
      {
        bin = { "cc", "gcc", "clang" },
        label = "gcc/make",
        why = "compilar parsers do tree-sitter",
        pkg = build,
        winget = "BrechtSanders.WinLibs.POSIX.UCRT",
        manual = { mac = "xcode-select --install" },
      },
      {
        bin = "node",
        why = "LSPs (TS, HTML, CSS, JSON...), prettier, eslint",
        pkg = "nodejs",
        brew = "node",
        winget = "OpenJS.NodeJS.LTS",
      },
      { bin = "npm", why = "Mason instala LSPs de Node", pkg = "npm", brew = "node", winget = "OpenJS.NodeJS.LTS" },
      {
        bin = { "python3", "python", "py" },
        label = "python3",
        why = "Mason (pacotes pip)",
        pkg = { apt = "python3", dnf = "python3", pacman = "python", zypper = "python3" },
        brew = "python@3.12",
        winget = "Python.Python.3.12",
      },
      {
        check = has_venv,
        label = "python3-venv",
        why = "Mason cria ambientes para pacotes pip (sqlfluff...)",
        pkg = { apt = "python3-venv", dnf = "python3", pacman = "python", zypper = "python3" },
        brew = "python@3.12",
        winget = "Python.Python.3.12",
      },
      {
        bin = { "xclip", "xsel", "wl-copy", "pbcopy", "win32yank" },
        label = "clipboard",
        why = "copiar/colar com o sistema (clipboard=unnamedplus)",
        pkg = function()
          return wayland() and "wl-clipboard" or "xclip"
        end,
        winget = "equalsraf.win32yank",
      },
      {
        bin = "rg",
        why = "busca de texto (<leader>/, <leader>sg, <leader>sr)",
        pkg = "ripgrep",
        brew = "ripgrep",
        winget = "BurntSushi.ripgrep.MSVC",
      },
      {
        bin = { "fd", "fdfind" },
        label = "fd",
        why = "busca de arquivos (<leader><space>)",
        pkg = { apt = "fd-find", dnf = "fd-find", pacman = "fd", zypper = "fd" },
        brew = "fd",
        winget = "sharkdp.fd",
      },
      {
        bin = "lazygit",
        why = "git em tela cheia (<leader>gg)",
        script = scripts.lazygit,
        brew = "lazygit",
        winget = "JesseDuffield.lazygit",
      },
      {
        check = has_nerd_font,
        label = "Nerd Font",
        why = "ícones da interface",
        script = scripts.nerdfont,
        brew = "cask:font-jetbrains-mono-nerd-font",
        winget = "DEVCOM.JetBrainsMonoNerdFont",
      },
    },
  },
  {
    name = "C++",
    tools = {
      {
        bin = { "g++", "clang++" },
        label = "g++",
        why = "compilar (<leader>rf, <leader>rx, <leader>rd)",
        pkg = build,
        winget = "BrechtSanders.WinLibs.POSIX.UCRT",
        manual = { mac = "xcode-select --install (traz o clang++)" },
      },
      { bin = "cmake", why = "projetos CMake (<leader>m)", pkg = "cmake", brew = "cmake", winget = "Kitware.CMake" },
      {
        bin = "ninja",
        why = "build rápido do CMake",
        pkg = { apt = "ninja-build", dnf = "ninja-build", pacman = "ninja", zypper = "ninja" },
        brew = "ninja",
        winget = "Ninja-build.Ninja",
      },
      {
        bin = { "gdb", "lldb" },
        label = "gdb",
        why = "debugger alternativo",
        pkg = "gdb",
        manual = {
          mac = "o lldb já vem com o Xcode Command Line Tools",
          windows = "o gdb vem junto com o WinLibs (gcc/make)",
        },
      },
      { bin = "valgrind", why = "vazamentos de memória (além dos sanitizers)", pkg = "valgrind", only = { "linux" } },
    },
  },
  {
    -- o compilador de cada placa (xtensa, avr, arm...) o PlatformIO baixa sozinho no 1º uso
    name = "Placas: ESP32, Arduino… (<leader>E)",
    tools = {
      {
        bin = { "pio", "platformio" },
        label = "platformio",
        why = "compilar e gravar na placa (precisa do python3-venv)",
        script = scripts.platformio,
        brew = "platformio",
        manual = { windows = "python -m pip install --user platformio (e a pasta Scripts do Python no PATH)" },
      },
      {
        -- nome curto na lista (o caminho inteiro desalinha as colunas)
        check = function()
          return git_bash() and "bash (Git)" or nil
        end,
        label = "bash (Git)",
        why = "o script bin/esp é bash: no Windows roda pelo bash do Git",
        winget = "Git.Git",
        only = { "windows" },
      },
      {
        check = serial_group,
        label = "grupo dialout",
        why = "permissão para abrir a porta serial da placa",
        script = scripts.serial,
        only = { "linux" },
      },
      {
        bin = "esp",
        why = "usar o esp também no terminal (o Neovim já acha o bin/esp)",
        script = scripts.esp,
        -- pasta do Homebrew: já está no PATH e não pede sudo (Intel e Apple Silicon)
        manual = { mac = 'ln -sf "' .. M.config_dir .. '/bin/esp" "$(brew --prefix)/bin/esp"' },
        only = { "linux", "mac" },
      },
    },
  },
  {
    -- raylib, raygui, glad e glm o CMake dos templates baixa sozinho. Do sistema
    -- vêm os cabeçalhos abaixo (tests/graficos.sh compila só com eles). No macOS e
    -- no Windows o CMake compila o GLFW baixado sem precisar de mais nada.
    name = "Gráficos (raylib, OpenGL, Vulkan)",
    tools = {
      {
        check = function()
          return has_headers("GLFW/glfw3.h", "GL/gl.h")
        end,
        label = "glfw (dev)",
        why = "janela e OpenGL dos templates raylib, opengl-glfw e vulkan",
        pkg = {
          apt = "libglfw3-dev libgl1-mesa-dev",
          dnf = "glfw-devel mesa-libGL-devel",
          pacman = "glfw mesa",
          zypper = "libglfw-devel Mesa-libGL-devel",
        },
        only = { "linux" },
      },
      {
        check = function()
          return has_headers("X11/Xlib.h", "X11/extensions/Xrandr.h")
        end,
        label = "X11 (dev)",
        why = "a raylib inclui o X11 (e o GLFW baixado compila com eles)",
        pkg = {
          apt = "libx11-dev libxrandr-dev libxinerama-dev libxcursor-dev libxi-dev",
          dnf = "libX11-devel libXrandr-devel libXinerama-devel libXcursor-devel libXi-devel",
          pacman = "libx11 libxrandr libxinerama libxcursor libxi",
          zypper = "libX11-devel libXrandr-devel libXinerama-devel libXcursor-devel libXi-devel",
        },
        only = { "linux" },
      },
      {
        check = function()
          return has_headers("vulkan/vulkan.h")
        end,
        label = "vulkan (dev)",
        why = "cabeçalhos e loader do Vulkan (template vulkan-triangulo)",
        pkg = {
          apt = "libvulkan-dev",
          dnf = "vulkan-loader-devel",
          pacman = "vulkan-headers vulkan-icd-loader",
          zypper = "vulkan-devel",
        },
        brew = "vulkan-headers vulkan-loader molten-vk",
        winget = "KhronosGroup.VulkanSDK",
      },
      {
        check = has_vk_validation,
        label = "validation",
        why = "camada de validação do Vulkan: erros de uso no terminal (Debug)",
        pkg = {
          apt = "vulkan-validationlayers",
          dnf = "vulkan-validation-layers",
          pacman = "vulkan-validation-layers",
          zypper = "vulkan-validationlayers",
        },
        brew = "vulkan-validationlayers",
        winget = "KhronosGroup.VulkanSDK",
      },
      {
        bin = "glslc",
        why = "compilar shaders do Vulkan (template vulkan-triangulo)",
        pkg = { apt = "glslc", dnf = "glslc", pacman = "shaderc", zypper = "shaderc" },
        brew = "shaderc",
        winget = "KhronosGroup.VulkanSDK",
      },
      {
        bin = "vulkaninfo",
        why = "ver se a GPU tem Vulkan 1.3 (vulkaninfo --summary)",
        pkg = "vulkan-tools",
        brew = "vulkan-tools",
        manual = { windows = "vem com o Vulkan SDK (winget KhronosGroup.VulkanSDK)" },
      },
    },
  },
  {
    name = "Java / Spring Boot",
    tools = {
      {
        bin = "java",
        why = "liga jdtls, debug, testes e Spring Boot tools",
        pkg = {
          apt = "openjdk-21-jdk",
          dnf = "java-21-openjdk-devel",
          pacman = "jdk21-openjdk",
          zypper = "java-21-openjdk-devel",
        },
        brew = "openjdk@21",
        winget = "EclipseAdoptium.Temurin.21.JDK",
      },
      {
        bin = "mvn",
        why = "projetos Maven",
        pkg = "maven",
        brew = "maven",
        manual = { windows = "use o mvnw.cmd do projeto, ou: scoop install maven" },
      },
      {
        bin = "gradle",
        why = "projetos Gradle (ou o gradlew do projeto)",
        script = scripts.gradle,
        brew = "gradle",
        manual = { windows = "use o gradlew.bat do projeto, ou: scoop install gradle" },
      },
    },
  },
  {
    name = "Web (front-end)",
    tools = {
      {
        check = browser("chrome"),
        label = "chromium",
        why = "debug no Chrome (<leader>dc)",
        pkg = "chromium",
        brew = "cask:google-chrome",
        winget = "Google.Chrome",
      },
      {
        check = browser("firefox"),
        label = "firefox",
        why = "debug no Firefox",
        pkg = "firefox",
        brew = "cask:firefox",
        winget = "Mozilla.Firefox",
      },
    },
  },
  {
    name = "Back-end",
    tools = {
      {
        bin = "php",
        why = "liga PHP/Laravel (intelephense, Blade, artisan)",
        pkg = {
          apt = "php-cli php-xml php-mbstring php-curl php-sqlite3",
          dnf = "php-cli php-xml php-mbstring php-pdo",
          pacman = "php php-sqlite",
          zypper = "php8 php8-mbstring php8-sqlite",
        },
        brew = "php",
        winget = "PHP.PHP.8.3",
      },
      {
        bin = "composer",
        why = "pacotes PHP / criar projeto Laravel",
        pkg = "composer",
        brew = "composer",
        manual = { windows = "instalador oficial: https://getcomposer.org/Composer-Setup.exe" },
      },
      {
        bin = "go",
        why = "liga Go (gopls, delve, testes)",
        pkg = { apt = "golang-go", dnf = "golang", pacman = "go", zypper = "go" },
        brew = "go",
        winget = "GoLang.Go",
      },
      {
        bin = "psql",
        why = "cliente PostgreSQL (<leader>D)",
        pkg = { apt = "postgresql-client", dnf = "postgresql", pacman = "postgresql", zypper = "postgresql" },
        brew = "libpq",
        winget = "PostgreSQL.PostgreSQL.16",
      },
      {
        bin = { "mysql", "mariadb" },
        label = "mysql",
        why = "cliente MySQL/MariaDB (<leader>D)",
        pkg = { apt = "mariadb-client", dnf = "mariadb", pacman = "mariadb-clients", zypper = "mariadb-client" },
        brew = "mysql-client",
        winget = "Oracle.MySQL",
      },
      {
        bin = "sqlite3",
        why = "cliente SQLite (<leader>D)",
        pkg = { apt = "sqlite3", dnf = "sqlite", pacman = "sqlite", zypper = "sqlite3" },
        brew = "sqlite",
        winget = "SQLite.SQLite",
      },
      {
        bin = { "redis-cli", "valkey-cli" },
        label = "redis-cli",
        why = "cliente Redis (<leader>D)",
        pkg = { apt = "redis-tools", dnf = "valkey", pacman = "valkey", zypper = "redis" },
        brew = "redis",
        manual = { windows = "use o do container: docker compose exec cache redis-cli" },
      },
      {
        bin = "mongosh",
        why = "cliente MongoDB (<leader>D)",
        script = scripts.mongosh,
        brew = "mongosh",
        winget = "MongoDB.Shell",
      },
      {
        bin = "sqlcmd",
        why = "cliente SQL Server (<leader>D)",
        script = scripts.sqlcmd,
        brew = "sqlcmd",
        winget = "Microsoft.Sqlcmd",
      },
      {
        bin = "cqlsh",
        why = "cliente Cassandra (stack: abrir no editor)",
        script = scripts.cqlsh,
        manual = { mac = "pipx install cqlsh", windows = "pipx install cqlsh" },
      },
      {
        bin = { "sqlplus", "sql" },
        label = "sqlplus",
        why = "cliente Oracle (<leader>D)",
        manual = {
          linux = "Oracle Instant Client (Basic + SQL*Plus): oracle.com/database/technologies/instant-client",
          mac = "brew tap InstantClientTap/instantclient && brew install instantclient-sqlplus",
          windows = "Oracle Instant Client (Basic + SQL*Plus): oracle.com/database/technologies/instant-client",
        },
      },
    },
  },
  {
    -- bibliotecas Python (scikit-learn, PyTorch, Manim...) cada template instala no próprio .venv
    name = "Ciência e linguagens novas",
    tools = {
      {
        bin = "make",
        why = "templates ia/, dados/ e simulacao/ (make run)",
        pkg = build,
        winget = "ezwinports.make",
        manual = { mac = "xcode-select --install" },
      },
      {
        check = has_cairo,
        label = "cairo (dev)",
        why = "o pip compila o pycairo do Manim (simulacao/manim-*)",
        pkg = {
          apt = "pkg-config libcairo2-dev libpango1.0-dev python3-dev",
          dnf = "pkgconf-pkg-config cairo-devel pango-devel python3-devel",
          pacman = "pkgconf cairo pango",
          zypper = "pkg-config cairo-devel pango-devel python3-devel",
        },
        brew = "cairo pango pkgconf",
        only = { "linux", "mac" },
      },
      {
        bin = "julia",
        why = "liga Julia (templates julia/)",
        script = scripts.julia,
        brew = "juliaup",
        winget = "Julialang.Juliaup",
      },
      {
        bin = "Rscript",
        why = "liga R (template r/analise-estatistica)",
        pkg = { apt = "r-base-core", dnf = "R-core", pacman = "r", zypper = "R-base" },
        brew = "r",
        winget = "RProject.R",
      },
      {
        bin = "cargo",
        why = "liga Rust (templates rust/ e servidor Rust)",
        script = scripts.rust,
        brew = "rustup",
        winget = "Rustlang.Rustup",
      },
      {
        bin = "zig",
        why = "liga Zig (template zig/projeto-zig)",
        script = scripts.zig,
        brew = "zig",
        winget = "zig.zig",
      },
      {
        bin = "nasm",
        why = "assembly x86-64 (templates asm/)",
        pkg = "nasm",
        brew = "nasm",
        winget = "NASM.NASM",
      },
    },
  },
  {
    -- painel <leader>B (lua/custom/reverso/). gdb e valgrind estão no grupo C++.
    -- optional = não entra no "instalar tudo": só com --opcionais
    name = "Engenharia reversa (<leader>B)",
    tools = {
      {
        bin = "objdump",
        label = "binutils",
        why = "desmontar, símbolos e proteções (objdump, readelf, nm, strings)",
        pkg = "binutils",
        brew = "binutils",
        manual = { windows = "vem junto com o WinLibs (gcc/make)" },
      },
      { bin = "file", why = "identificar o tipo do arquivo", pkg = "file", only = { "linux", "mac" } },
      {
        bin = "xxd",
        why = "editor hexadecimal (tecla x do painel)",
        pkg = { apt = "xxd", dnf = "vim-common", pacman = "tinyxxd", zypper = "xxd" },
        manual = { mac = "já vem com o macOS (vim)", windows = "vem com o Vim e com o Git for Windows (usr/bin/xxd.exe)" },
      },
      { bin = "strace", why = "chamadas ao sistema de um programa rodando", pkg = "strace", only = { "linux" } },
      { bin = "ltrace", why = "chamadas a bibliotecas de um programa rodando", pkg = "ltrace", only = { "linux" } },
      {
        bin = { "r2", "radare2" },
        label = "radare2",
        why = "descompilar uma função na hora (leve)",
        pkg = "radare2",
        brew = "radare2",
        winget = "radareorg.radare2",
      },
      {
        bin = "patchelf",
        why = "trocar interpretador e rpath de um ELF",
        pkg = "patchelf",
        brew = "patchelf",
        only = { "linux", "mac" },
      },
      {
        bin = { "cfr", "cfr-decompiler" },
        label = "cfr",
        why = "descompilar Java (.class/.jar); precisa do java",
        script = scripts.cfr,
        brew = "cfr-decompiler",
        manual = { windows = "baixe o cfr.jar em github.com/leibnitz27/cfr/releases e crie um cfr.cmd: java -jar cfr.jar %*" },
      },
      {
        check = has_gef,
        label = "gef",
        why = "gdb com registradores, pilha e código a cada passo",
        script = scripts.gef,
        only = { "linux" },
      },
      {
        check = has_ghidra,
        label = "ghidra",
        why = "descompilar o programa inteiro em C (~1 GB, JDK 21, lento)",
        script = scripts.ghidra,
        brew = "cask:ghidra",
        manual = { windows = "baixe o zip em github.com/NationalSecurityAgency/ghidra/releases e aponte GHIDRA_INSTALL_DIR" },
        optional = true,
      },
      {
        bin = "jadx",
        why = "descompilar apps Android (.apk/.dex); precisa do java",
        script = scripts.jadx,
        brew = "jadx",
        manual = { windows = "baixe o zip em github.com/skylot/jadx/releases" },
        optional = true,
      },
      {
        bin = { "wasm-decompile", "wasm2wat" },
        label = "wabt",
        why = "descompilar WebAssembly (.wasm)",
        pkg = "wabt",
        brew = "wabt",
        optional = true,
      },
      {
        bin = "frida",
        why = "interceptar funções de um programa rodando (uso no terminal)",
        script = scripts.frida,
        manual = { mac = "pipx install frida-tools", windows = "pipx install frida-tools" },
        optional = true,
      },
    },
  },
  {
    name = "Cloud native",
    tools = {
      {
        bin = { "docker", "podman" },
        label = "docker",
        why = "liga Docker (Dockerfile/compose, <leader>k)",
        pkg = {
          apt = "docker.io docker-compose-v2",
          dnf = "moby-engine docker-compose",
          pacman = "docker docker-compose",
          zypper = "docker docker-compose",
        },
        post = 'sudo usermod -aG docker "$USER" && echo ">> Docker sem sudo: saia e entre de novo na sessão"',
        brew = "cask:docker-desktop",
        winget = "Docker.DockerDesktop",
      },
      {
        bin = "kubectl",
        why = "Kubernetes (<leader>ka/kd/kc)",
        script = scripts.kubectl,
        brew = "kubernetes-cli",
        winget = "Kubernetes.kubectl",
      },
      {
        bin = "k9s",
        why = "painel do cluster (<leader>kk)",
        script = scripts.k9s,
        brew = "k9s",
        winget = "Derailed.k9s",
      },
      { bin = "helm", why = "liga Helm", script = scripts.helm, brew = "helm", winget = "Helm.Helm" },
      {
        bin = { "tofu", "terraform" },
        label = "tofu",
        why = "liga Terraform/OpenTofu (AWS/GCP)",
        script = scripts.tofu,
        brew = "opentofu",
        winget = "OpenTofu.Tofu",
      },
      {
        bin = "lazydocker",
        why = "painel do Docker (<leader>kD)",
        script = scripts.lazydocker,
        brew = "lazydocker",
        winget = "JesseDuffield.Lazydocker",
      },
      { bin = "aws", why = "AWS CLI", script = scripts.aws, brew = "awscli", winget = "Amazon.AWSCLI" },
      {
        bin = "gcloud",
        why = "Google Cloud CLI",
        script = scripts.gcloud,
        brew = "cask:gcloud-cli",
        winget = "Google.CloudSDK",
      },
    },
  },
  {
    name = "Servidores e rede",
    tools = {
      -- portas e IP: Linux usa ss/ip; macOS (lsof) e Windows (netstat) já trazem o que é preciso
      {
        bin = "ss",
        why = "portas escutando (:Servers portas)",
        pkg = { apt = "iproute2", dnf = "iproute", pacman = "iproute2", zypper = "iproute2" },
        only = { "linux" },
      },
      {
        bin = "ip",
        why = "rotas (:Servers rede)",
        pkg = { apt = "iproute2", dnf = "iproute", pacman = "iproute2", zypper = "iproute2" },
        only = { "linux" },
      },
      {
        bin = "ssh",
        why = "servidores remotos e túneis (<leader>kr/kt)",
        pkg = { apt = "openssh-client", dnf = "openssh-clients", pacman = "openssh", zypper = "openssh-clients" },
        brew = "openssh",
        winget = "Microsoft.OpenSSH.Preview",
      },
      { bin = "ufw", why = "firewall local (<leader>kf)", pkg = "ufw", only = { "linux" } },
      {
        bin = "rsync",
        why = "deploy mais rápido (sem ele o deploy usa tar | ssh)",
        pkg = "rsync",
        brew = "rsync",
        only = { "linux", "mac" },
      },
      {
        bin = "oci",
        why = "Oracle Cloud: criar VPS e abrir portas pelo Neovim (<leader>kv)",
        script = scripts.oci,
        brew = "oci-cli",
        winget = "Oracle.OCI-CLI",
      },
      {
        bin = "cloudflared",
        why = "link temporário na internet para pasta/app (<leader>ke)",
        script = scripts.cloudflared,
        brew = "cloudflared",
        winget = "Cloudflare.cloudflared",
      },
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
  if pm and pm.name == "brew" then
    return tool.brew or (type(tool.pkg) == "string" and not tool.manual and tool.pkg or nil)
  elseif pm and pm.name == "winget" then
    return tool.winget
  elseif M.os ~= "linux" then
    return nil
  end
  local p = tool.pkg
  if type(p) == "function" then
    return p(pm and pm.name or "")
  elseif type(p) == "table" then
    return pm and p[pm.name] or nil
  end
  return p
end

---@return {name:string, items:{tool:DevTool, found:string?}[], missing:DevTool[], optional:DevTool[]}[]
function M.status()
  local result = {}
  for _, group in ipairs(M.groups) do
    local g = { name = group.name, items = {}, missing = {}, optional = {} }
    for _, tool in ipairs(group.tools) do
      if tool.only and not vim.tbl_contains(tool.only, M.os) then
        goto continue
      end
      local found = M.found(tool)
      g.items[#g.items + 1] = { tool = tool, found = found }
      if not found then
        local list = tool.optional and g.optional or g.missing
        list[#list + 1] = tool
      end
      ::continue::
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
  if M.os ~= "linux" then
    return M.install_script_other(tools, pm)
  end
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
      parts[#parts + 1] = ("echo; echo '==> %s'\n(\n%s\n) || echo '!! falhou: %s'"):format(
        label(tool),
        tool.script,
        label(tool)
      )
    else
      manual[#manual + 1] = label(tool)
    end
  end
  if #pkgs > 0 then
    -- Tudo num comando só é rápido, mas se UM pacote não existir nesta distro
    -- (nome diferente no Mint/Debian/Ubuntu antigo...) o gerenciador recusa a
    -- lista inteira e, com o `set -e` do prelúdio, o script morria ali sem
    -- instalar nada. Agora: tenta em lote; se falhar, um por vez, e segue.
    local list = table.concat(pkgs, " ")
    local block = { "echo '==> pacotes do sistema (" .. pm.name .. ")'" }
    if pm.update then
      block[#block + 1] = pm.update .. " || echo '!! não atualizou a lista de pacotes (continuando)'"
    end
    block[#block + 1] = ("if ! %s %s; then"):format(pm.install, list)
    block[#block + 1] = "  echo; echo '!! a instalação em lote falhou: tentando um pacote por vez'"
    block[#block + 1] = ("  for p in %s; do %s \"$p\" || echo \"!! falhou: pacote $p\"; done"):format(list, pm.install)
    block[#block + 1] = "fi"
    table.insert(parts, 3, table.concat(block, "\n"))
  end
  vim.list_extend(parts, posts)
  parts[#parts + 1] = "echo; echo '==> pronto'"
  return table.concat(parts, "\n\n") .. "\n", manual
end

--- como instalar um opcional que só tem instalador próprio (Linux)
M.optional_hint = "opcional · no terminal: nvim -l ~/.config/nvim/lua/custom/devcheck.lua --opcionais"

--- como instalar à mão (texto) quando não há pacote neste sistema
function M.manual_for(tool)
  return tool.manual and tool.manual[M.os] or nil
end

--- macOS (Homebrew, script bash) e Windows (winget, script PowerShell)
function M.install_script_other(tools, pm)
  local manual, formulas, casks, ids, seen = {}, {}, {}, {}, {}
  for _, tool in ipairs(tools) do
    local pkg = M.pkg_for(tool, pm)
    if pkg and not seen[pkg] then
      seen[pkg] = true
      if pm.name == "winget" then
        ids[#ids + 1] = pkg
      elseif pkg:match("^cask:") then
        casks[#casks + 1] = pkg:sub(6)
      else
        formulas[#formulas + 1] = pkg
      end
    elseif not pkg then
      manual[#manual + 1] = label(tool) .. (M.manual_for(tool) and (" — " .. M.manual_for(tool)) or "")
    end
  end
  if not pm then
    return "", vim.list_extend({ "gerenciador de pacotes: " .. M.manager_hint[M.os] }, manual)
  end
  if pm.name == "winget" then
    local lines = { "# DevCheck — instalação pelo winget" }
    for _, id in ipairs(ids) do
      lines[#lines + 1] = ("Write-Host '==> %s'; winget install -e --accept-source-agreements --accept-package-agreements --id %s"):format(
        id,
        id
      )
    end
    lines[#lines + 1] = "Write-Host ''; Write-Host '==> pronto (abra um terminal novo para o PATH atualizar)'"
    return table.concat(lines, "\r\n") .. "\r\n", manual
  end
  local lines = { "#!/usr/bin/env bash", "set -e", "brew update" }
  if #formulas > 0 then
    lines[#lines + 1] = "brew install " .. table.concat(formulas, " ")
  end
  if #casks > 0 then
    lines[#lines + 1] = "brew install --cask " .. table.concat(casks, " ")
  end
  lines[#lines + 1] = "echo; echo '==> pronto'"
  return table.concat(lines, "\n") .. "\n", manual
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
      local optional = it.tool.optional and not it.found
      total = total + (optional and 0 or 1)
      if it.found then
        ok_count = ok_count + 1
        lines[#lines + 1] = ("  ✓ %-12s %s"):format(it.found, it.tool.why)
      else
        if not optional then
          all_missing[#all_missing + 1] = it.tool
        end
        local pkg = M.pkg_for(it.tool, pm)
        local how = pkg and pm and (pm.install .. " " .. pkg:gsub("^cask:", "--cask "))
          or M.manual_for(it.tool)
          or (it.tool.script and M.os == "linux" and (optional and M.optional_hint or "instalador em ~/.local/bin (tecla i)"))
          or (not pm and M.manager_hint[M.os])
          or "instale manualmente"
        lines[#lines + 1] = ("  %s %-12s %s"):format(optional and "○" or "✗", label(it.tool), it.tool.why)
        lines[#lines + 1] = "      $ " .. how
        cmds[#lines] = pkg and pm and how or nil
      end
    end
    lines[#lines + 1] = ""
  end
  local header = {
    ("# Ferramentas: %d de %d instaladas · %s · %s"):format(
      ok_count,
      total,
      OS_NAME[M.os],
      pm and pm.name or ("sem gerenciador: " .. M.manager_hint[M.os])
    ),
    "  i = instalar o que falta · y = copiar comando da linha · Y = copiar tudo · q = fechar",
    "  ○ = opcional (pesado ou de uso raro): não entra no “instalar o que falta”",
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
      local optional = it.tool.optional and not it.found
      total = total + (optional and 0 or 1)
      if it.found then
        ok_count = ok_count + 1
        print(("  %s %-13s %s"):format(c("32", "✓"), it.found, c("2", it.tool.why)))
      elseif optional then
        print(("  %s %-13s %s %s"):format(c("2", "○"), label(it.tool), it.tool.why, c("2", "(opcional)")))
      else
        local pkg = M.pkg_for(it.tool, pm)
        local how = pkg and ("pacote: " .. pkg:gsub("^cask:", ""))
          or M.manual_for(it.tool)
          or (it.tool.script and M.os == "linux" and "instalador em ~/.local/bin")
          or (not pm and M.manager_hint[M.os])
          or "manual"
        print(("  %s %-13s %s %s"):format(c("31", "✗"), label(it.tool), it.tool.why, c("33", "(" .. how .. ")")))
      end
    end
  end
  print(("\n%d de %d instaladas · sistema: %s"):format(ok_count, total, pm and pm.name or "gerenciador desconhecido"))
end

local function run_script(script)
  local file = vim.fn.tempname() .. (IS_WIN and "-devcheck.ps1" or "-devcheck.sh")
  local f = assert(io.open(file, "wb"))
  f:write(IS_WIN and ("\239\187\191" .. script) or script)
  f:close()
  local cmd = IS_WIN and ('powershell.exe -NoProfile -ExecutionPolicy Bypass -File "' .. file .. '"')
    or ("bash " .. vim.fn.shellescape(file))
  local ok = os.execute(cmd)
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
    local mode = flags["--yes"] and "t"
      or ask("\nInstalar o que falta? [t]udo / [g]rupo a grupo / [n]ão (padrão n):", "n")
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

  -- opcionais (○): só com --opcionais, e um grupo por vez (com --yes, todos)
  local optional = {}
  for _, g in ipairs(status) do
    if #g.optional > 0 then
      optional[#optional + 1] = g
    end
  end
  if #optional > 0 and not flags["--opcionais"] then
    print(c("2", "\nOpcionais (○) ficam de fora. Para escolher entre eles: acrescente --opcionais"))
  end
  for _, g in ipairs(flags["--opcionais"] and optional or {}) do
    local names = table.concat(vim.tbl_map(label, g.optional), ", ")
    if flags["--yes"] or ask(("\nOpcionais de %s: %s? [s/N]"):format(g.name, names), "n") == "s" then
      vim.list_extend(chosen, g.optional)
    end
  end

  if #chosen > 0 then
    local script, manual = M.install_script(chosen)
    if #manual > 0 then
      print(c("33", "\nSem instalador automático (instale manualmente): " .. table.concat(manual, ", ")))
    end
    print(
      c(
        "2",
        IS_WIN and "\nVai executar (o winget pode pedir confirmação do administrador):"
          or (IS_MAC and "\nVai executar (Homebrew):" or "\nVai executar (pacotes pedem a senha do sudo):")
      )
    )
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
    local answer = flags["--yes"] and "s"
      or ask("\nRestaurar os plugins nas versões do lazy-lock.json (Lazy restore)? [s/N]", "n")
    if answer == "s" then
      local nvim = IS_WIN and ('"' .. vim.v.progpath .. '"') or vim.fn.shellescape(vim.v.progpath)
      os.execute(nvim .. ' --headless "+Lazy! restore" +qa')
      print(
        c(
          "32",
          "Plugins restaurados. LSPs, formatters e parsers do tree-sitter são instalados na primeira abertura do nvim."
        )
      )
    end
  end
end

-- executado via `nvim -l .../devcheck.lua`
if _G.arg and _G.arg[0] and _G.arg[0]:match("devcheck%.lua$") then
  M.cli(_G.arg)
end

return M
