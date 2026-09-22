------------------------------------------------------------------
-- :DevCheck — quais ferramentas de cada stack estão instaladas e como
-- instalar as que faltam (comandos para Linux Mint / Ubuntu).
--
-- As stacks Java/Go/PHP/Docker/Helm/Terraform ligam sozinhas no nvim
-- quando a ferramenta aparece no PATH (lua/config/lazy.lua).
-- Na janela: y copia o comando da linha, Y copia o apt de tudo que falta.
------------------------------------------------------------------
local M = {}

---@class DevTool
---@field bin string|string[] executável (qualquer um da lista)
---@field why string
---@field apt? string pacote apt
---@field cmd? string comando de instalação (quando não é apt)

---@type {name:string, tools:DevTool[]}[]
M.groups = {
  {
    name = "Geral (LazyVim)",
    tools = {
      { bin = "rg", why = "busca de texto (<leader>/, <leader>sg, <leader>sr)", apt = "ripgrep" },
      { bin = { "fd", "fdfind" }, why = "busca de arquivos mais rápida", apt = "fd-find" },
      { bin = "lazygit", why = "git em tela cheia (<leader>gg)", cmd = "go install github.com/jesseduffield/lazygit@latest  (ou baixe em github.com/jesseduffield/lazygit/releases)" },
      { bin = "git", why = "controle de versão", apt = "git" },
    },
  },
  {
    name = "C++",
    tools = {
      { bin = "g++", why = "compilar (<leader>rf, <leader>rd)", apt = "build-essential" },
      { bin = "cmake", why = "projetos CMake (<leader>m)", apt = "cmake" },
      { bin = "ninja", why = "build rápido do CMake", apt = "ninja-build" },
      { bin = "gdb", why = "debugger alternativo", apt = "gdb" },
      { bin = "valgrind", why = "vazamentos de memória (além dos sanitizers)", apt = "valgrind" },
    },
  },
  {
    name = "Java / Spring Boot",
    tools = {
      { bin = "java", why = "liga jdtls, debug, testes e Spring Boot tools", apt = "openjdk-21-jdk" },
      { bin = "mvn", why = "projetos Maven", apt = "maven" },
      { bin = "gradle", why = "projetos Gradle (ou use o ./gradlew do projeto)", cmd = "curl -s https://get.sdkman.io | bash && sdk install gradle" },
    },
  },
  {
    name = "Web (front-end)",
    tools = {
      { bin = "node", why = "LSPs, prettier, eslint, projetos Node", apt = "nodejs" },
      { bin = "npm", why = "pacotes Node", apt = "npm" },
      { bin = { "chromium", "chromium-browser", "google-chrome", "google-chrome-stable", "brave-browser", "microsoft-edge" }, why = "debug no Chrome (F5 / <leader>dc)", apt = "chromium" },
      { bin = "firefox", why = "debug no Firefox", apt = "firefox" },
    },
  },
  {
    name = "Back-end",
    tools = {
      { bin = "php", why = "liga PHP/Laravel (intelephense, Blade, artisan)", apt = "php-cli php-xml php-mbstring php-curl php-sqlite3" },
      { bin = "composer", why = "pacotes PHP / criar projeto Laravel", apt = "composer" },
      { bin = "go", why = "liga Go (gopls, delve, testes)", apt = "golang-go" },
      { bin = "psql", why = "cliente PostgreSQL (<leader>D)", apt = "postgresql-client" },
      { bin = "mysql", why = "cliente MySQL/MariaDB (<leader>D)", apt = "mariadb-client" },
      { bin = "sqlite3", why = "cliente SQLite (<leader>D)", apt = "sqlite3" },
    },
  },
  {
    name = "Cloud native",
    tools = {
      { bin = { "docker", "podman" }, why = "liga Docker (LSP do Dockerfile/compose, <leader>k)", apt = "docker.io docker-compose-v2" },
      { bin = "kubectl", why = "Kubernetes (<leader>ka/kd/kc)", cmd = 'curl -LO "https://dl.k8s.io/release/$(curl -Ls https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl" && sudo install kubectl /usr/local/bin/' },
      { bin = "k9s", why = "painel do cluster (<leader>kk)", cmd = "curl -sS https://webi.sh/k9s | sh" },
      { bin = "helm", why = "liga Helm", cmd = "curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash" },
      { bin = { "terraform", "tofu" }, why = "liga Terraform (AWS/GCP)", cmd = "sudo apt install opentofu  (repo: opentofu.org/docs/intro/install/deb)" },
      { bin = "lazydocker", why = "painel do Docker (<leader>kD)", cmd = "curl https://raw.githubusercontent.com/jesseduffield/lazydocker/master/scripts/install_update_linux.sh | bash" },
      { bin = "aws", why = "AWS CLI", cmd = "curl https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip -o aws.zip && unzip aws.zip && sudo ./aws/install" },
      { bin = "gcloud", why = "Google Cloud CLI", cmd = "curl https://sdk.cloud.google.com | bash" },
    },
  },
}

local function installed(tool)
  for _, bin in ipairs(type(tool.bin) == "table" and tool.bin or { tool.bin }) do
    if vim.fn.executable(bin) == 1 then
      return bin
    end
  end
end

function M.open()
  local lines, cmds, missing_apt = {}, {}, {}
  local ok_count, total = 0, 0
  for _, group in ipairs(M.groups) do
    lines[#lines + 1] = "## " .. group.name
    for _, tool in ipairs(group.tools) do
      total = total + 1
      local bin = installed(tool)
      local label = type(tool.bin) == "table" and tool.bin[1] or tool.bin
      if bin then
        ok_count = ok_count + 1
        lines[#lines + 1] = ("  ✓ %-10s %s"):format(bin, tool.why)
      else
        local install = tool.apt and ("sudo apt install " .. tool.apt) or tool.cmd
        lines[#lines + 1] = ("  ✗ %-10s %s"):format(label, tool.why)
        lines[#lines + 1] = "      $ " .. install
        cmds[#lines] = install
        if tool.apt then
          missing_apt[#missing_apt + 1] = tool.apt
        end
      end
    end
    lines[#lines + 1] = ""
  end
  local all_apt = #missing_apt > 0 and ("sudo apt install " .. table.concat(missing_apt, " ")) or nil
  table.insert(lines, 1, ("# Ferramentas: %d de %d instaladas"):format(ok_count, total))
  table.insert(lines, 2, "  y = copiar comando da linha · Y = copiar apt de tudo que falta · q = fechar")
  table.insert(lines, 3, "")
  local shifted = {}
  for l, c in pairs(cmds) do
    shifted[l + 3] = c
  end

  local function copy(cmd)
    if cmd then
      vim.fn.setreg("+", cmd)
      vim.notify("Copiado: " .. cmd, vim.log.levels.INFO, { title = "DevCheck" })
    end
  end

  Snacks.win({
    text = lines,
    title = " DevCheck ",
    title_pos = "center",
    border = "rounded",
    width = 0.8,
    height = math.min(#lines + 1, math.floor(vim.o.lines * 0.85)),
    bo = { filetype = "markdown", modifiable = false },
    wo = { wrap = false, conceallevel = 2 },
    keys = {
      q = "close",
      y = function()
        copy(shifted[vim.fn.line(".")] or shifted[vim.fn.line(".") + 1])
      end,
      Y = function()
        copy(all_apt)
      end,
    },
  })
end

return M
