------------------------------------------------------------------
-- RED TEAM · ferramentas de teste de intrusão (TUIs e consoles). Reúne
-- utilitários conhecidos e de código aberto, agrupados por objetivo, mostrando
-- quais já estão neste PC e instalando os que faltam SEMPRE de fonte oficial:
-- o gerenciador de pacotes do sistema, o `go`/`cargo`/`pipx` ou o instalador do
-- próprio projeto. Cada ferramenta tem o endereço do repositório no GitHub para
-- você conferir o código antes (tecla `g`). Nada é clonado às cegas.
--
--   :RedTeam            abre o painel   (<leader>H)
--   M.open()            o painel
--   M.status(t, O)      "installed" | "missing" | "unsupported" (neste sistema)
--   M.install_cmd(t, O) o comando oficial de instalação, ou nil se indisponível
--   M.run_cmd(t)        como abrir a ferramenta
--
-- Use só onde você tem autorização (seu lab, CTF, um pentest contratado).
--
-- Mexer na lista: edite M.tools (o que instala/abre) e M.sections (a ordem na
-- tela). O teste tests/red_team.lua cobra que tudo esteja coerente.
------------------------------------------------------------------
local M = {}
local O = require("custom.base.sistema_operacional") -- Linux / macOS / Windows
local Lista = require("custom.base.janela_de_lista")
local Exec = require("custom.servidores.executar_com_previa")
local notify = require("custom.base.avisos_e_perguntas").notifier("Red Team")

------------------------------------------------------------------
-- As ferramentas. Campos de instalação (o primeiro que servir no sistema é o
-- usado): apt/brew/choco = gerenciador de pacotes; go/cargo/pipx = do fonte
-- oficial; script = instalador oficial do projeto, por sistema.
--   bin   executável que diz se já está instalado
--   run   como abrir (console interativo quando tem; senão a ajuda)
--   repo  dono/repositório no GitHub (para ver o código)
------------------------------------------------------------------
M.tools = {
  -- Reconhecimento ------------------------------------------------
  nmap = {
    bin = "nmap",
    name = "Nmap",
    desc = "Varredura de portas e serviços",
    repo = "nmap/nmap",
    run = "nmap",
    apt = "nmap",
    brew = "nmap",
    choco = "nmap",
  },
  naabu = {
    bin = "naabu",
    name = "Naabu",
    desc = "Varredor de portas rápido (ProjectDiscovery)",
    repo = "projectdiscovery/naabu",
    run = "naabu -h",
    go = "github.com/projectdiscovery/naabu/v2/cmd/naabu",
  },
  subfinder = {
    bin = "subfinder",
    name = "Subfinder",
    desc = "Descoberta de subdomínios",
    repo = "projectdiscovery/subfinder",
    run = "subfinder -h",
    go = "github.com/projectdiscovery/subfinder/v2/cmd/subfinder",
  },
  httpx = {
    bin = "httpx",
    name = "httpx",
    desc = "Sonda servidores HTTP vivos",
    repo = "projectdiscovery/httpx",
    run = "httpx -h",
    go = "github.com/projectdiscovery/httpx/cmd/httpx",
  },
  amass = {
    bin = "amass",
    name = "Amass",
    desc = "Mapeamento de superfície / OSINT (OWASP)",
    repo = "owasp-amass/amass",
    run = "amass -h",
    apt = "amass",
    brew = "amass",
  },

  -- Web -----------------------------------------------------------
  nuclei = {
    bin = "nuclei",
    name = "Nuclei",
    desc = "Scanner de vulnerabilidades por templates",
    repo = "projectdiscovery/nuclei",
    run = "nuclei -h",
    go = "github.com/projectdiscovery/nuclei/v3/cmd/nuclei",
  },
  ffuf = {
    bin = "ffuf",
    name = "ffuf",
    desc = "Fuzzing de web (diretórios, parâmetros)",
    repo = "ffuf/ffuf",
    run = "ffuf -h",
    go = "github.com/ffuf/ffuf/v2",
  },
  feroxbuster = {
    bin = "feroxbuster",
    name = "feroxbuster",
    desc = "Descoberta de conteúdo (recursiva)",
    repo = "epi052/feroxbuster",
    run = "feroxbuster -h",
    cargo = "feroxbuster",
    brew = "feroxbuster",
  },
  gobuster = {
    bin = "gobuster",
    name = "Gobuster",
    desc = "Força bruta de diretórios/DNS/vhost",
    repo = "OJ/gobuster",
    run = "gobuster -h",
    go = "github.com/OJ/gobuster/v3",
  },
  sqlmap = {
    bin = "sqlmap",
    name = "sqlmap",
    desc = "Injeção SQL automatizada (assistente)",
    repo = "sqlmapproject/sqlmap",
    run = "sqlmap --wizard",
    apt = "sqlmap",
    brew = "sqlmap",
    pipx = "sqlmap",
  },
  wuzz = {
    bin = "wuzz",
    name = "wuzz",
    desc = "Inspeção interativa de HTTP (TUI)",
    repo = "asciimoo/wuzz",
    run = "wuzz",
    go = "github.com/asciimoo/wuzz",
  },

  -- Senhas --------------------------------------------------------
  hashcat = {
    bin = "hashcat",
    name = "hashcat",
    desc = "Quebra de hashes acelerada por GPU",
    repo = "hashcat/hashcat",
    run = "hashcat -h",
    apt = "hashcat",
    brew = "hashcat",
    choco = "hashcat",
  },
  john = {
    bin = "john",
    name = "John the Ripper",
    desc = "Quebra de senhas (hashes offline)",
    repo = "openwall/john",
    run = "john",
    apt = "john",
    brew = "john-jumbo",
  },
  hydra = {
    bin = "hydra",
    name = "Hydra",
    desc = "Força bruta de login em rede",
    repo = "vanhauser-thc/thc-hydra",
    run = "hydra -h",
    apt = "hydra",
    brew = "hydra",
  },

  -- Exploração ----------------------------------------------------
  metasploit = {
    bin = "msfconsole",
    name = "Metasploit",
    desc = "Framework de exploração (console)",
    repo = "rapid7/metasploit-framework",
    run = "msfconsole -q",
    note = "Instalador oficial da Rapid7. Em Kali/Parrot: sudo apt install metasploit-framework.",
    script = {
      linux = "curl -fsSL https://raw.githubusercontent.com/rapid7/metasploit-omnibus/master/config/templates/metasploit-framework-wrappers/msfupdate.erb -o /tmp/msfinstall && chmod 755 /tmp/msfinstall && /tmp/msfinstall",
      mac = "curl -fsSL https://raw.githubusercontent.com/rapid7/metasploit-omnibus/master/config/templates/metasploit-framework-wrappers/msfupdate.erb -o /tmp/msfinstall && chmod 755 /tmp/msfinstall && /tmp/msfinstall",
    },
  },
  sliver = {
    bin = "sliver-server",
    name = "Sliver",
    desc = "Framework C2 pós-exploração (Bishop Fox)",
    repo = "BishopFox/sliver",
    run = "sliver-server",
    note = "Binário oficial, das releases do GitHub. Precisa de autorização para usar C2.",
    script = {
      linux = 'mkdir -p "$HOME/.local/bin" && curl -L https://github.com/BishopFox/sliver/releases/latest/download/sliver-server_linux -o "$HOME/.local/bin/sliver-server" && chmod +x "$HOME/.local/bin/sliver-server"',
      mac = 'mkdir -p "$HOME/.local/bin" && curl -L https://github.com/BishopFox/sliver/releases/latest/download/sliver-server_macos -o "$HOME/.local/bin/sliver-server" && chmod +x "$HOME/.local/bin/sliver-server"',
    },
  },

  -- Rede e Wi-Fi --------------------------------------------------
  termshark = {
    bin = "termshark",
    name = "termshark",
    desc = "Análise de pacotes no terminal (TUI do Wireshark)",
    repo = "gcla/termshark",
    run = "termshark",
    apt = "termshark",
    brew = "termshark",
    go = "github.com/gcla/termshark/v2/cmd/termshark",
    note = "Usa o tshark (Wireshark) por baixo.",
  },
  bettercap = {
    bin = "bettercap",
    name = "bettercap",
    desc = "Ataques de rede / MITM (interativo)",
    repo = "bettercap/bettercap",
    run = "sudo bettercap",
    apt = "bettercap",
    brew = "bettercap",
    go = "github.com/bettercap/bettercap",
  },
  aircrack = {
    bin = "aircrack-ng",
    name = "Aircrack-ng",
    desc = "Auditoria de Wi-Fi (WEP/WPA)",
    repo = "aircrack-ng/aircrack-ng",
    run = "aircrack-ng --help",
    apt = "aircrack-ng",
    brew = "aircrack-ng",
  },
  wifite = {
    bin = "wifite",
    name = "Wifite2",
    desc = "Ataque de Wi-Fi automatizado (interativo)",
    repo = "kimocoder/wifite2",
    run = "sudo wifite",
    apt = "wifite",
    pipx = "wifite",
  },

  -- Reconhecimento (mais) -----------------------------------------
  dnsx = {
    bin = "dnsx",
    name = "dnsx",
    desc = "Consulta e brute de DNS em massa (ProjectDiscovery)",
    repo = "projectdiscovery/dnsx",
    run = "dnsx -h",
    go = "github.com/projectdiscovery/dnsx/cmd/dnsx",
  },
  dnsrecon = {
    bin = "dnsrecon",
    name = "dnsrecon",
    desc = "Enumeração de registros DNS (MX, NS, SPF, TXT)",
    repo = "darkoperator/dnsrecon",
    run = "dnsrecon -h",
    apt = "dnsrecon",
    pipx = "dnsrecon",
  },
  katana = {
    bin = "katana",
    name = "katana",
    desc = "Rastreador (crawler) de sites, ciente de JS",
    repo = "projectdiscovery/katana",
    run = "katana -h",
    go = "github.com/projectdiscovery/katana/cmd/katana",
  },
  hakrawler = {
    bin = "hakrawler",
    name = "hakrawler",
    desc = "Crawler rápido para mapear alvos (fetch de URLs)",
    repo = "hakluke/hakrawler",
    run = "hakrawler -h",
    go = "github.com/hakluke/hakrawler",
  },
  gau = {
    bin = "gau",
    name = "gau",
    desc = "URLs conhecidas de um domínio (Wayback, OTX, CommonCrawl)",
    repo = "lc/gau",
    run = "gau --help",
    go = "github.com/lc/gau/v2/cmd/gau",
  },
  waybackurls = {
    bin = "waybackurls",
    name = "waybackurls",
    desc = "URLs antigas de um domínio pelo Wayback Machine",
    repo = "tomnomnom/waybackurls",
    run = "waybackurls -h",
    go = "github.com/tomnomnom/waybackurls",
  },
  masscan = {
    bin = "masscan",
    name = "masscan",
    desc = "Varredura de portas em escala de internet",
    repo = "robertdavidgraham/masscan",
    run = "masscan --help",
    apt = "masscan",
    brew = "masscan",
  },

  -- Web (mais) ----------------------------------------------------
  zap = {
    bin = "zaproxy",
    name = "OWASP ZAP",
    desc = "Proxy e scanner de aplicações web (OWASP)",
    repo = "zaproxy/zaproxy",
    run = "zaproxy -cmd -help",
    apt = "zaproxy",
    brew = "zap",
    note = "Interface gráfica; `zaproxy -daemon` sobe a API para scripts.",
  },
  nikto = {
    bin = "nikto",
    name = "Nikto",
    desc = "Varredura de servidores web (configuração e arquivos)",
    repo = "sullo/nikto",
    run = "nikto -Help",
    apt = "nikto",
    brew = "nikto",
  },
  wpscan = {
    bin = "wpscan",
    name = "WPScan",
    desc = "Scanner de vulnerabilidades do WordPress",
    repo = "wpscanteam/wpscan",
    run = "wpscan --help",
    apt = "wpscan",
    brew = "wpscan",
  },
  dirsearch = {
    bin = "dirsearch",
    name = "dirsearch",
    desc = "Força bruta de caminhos e arquivos web",
    repo = "maurosoria/dirsearch",
    run = "dirsearch --help",
    apt = "dirsearch",
    pipx = "dirsearch",
  },
  mitmproxy = {
    bin = "mitmproxy",
    name = "mitmproxy",
    desc = "Proxy interativo HTTP/HTTPS (TUI, captura/edição)",
    repo = "mitmproxy/mitmproxy",
    run = "mitmproxy",
    apt = "mitmproxy",
    brew = "mitmproxy",
    pipx = "mitmproxy",
  },

  -- Interceptação de rede -----------------------------------------
  tshark = {
    bin = "tshark",
    name = "tshark (Wireshark)",
    desc = "Captura de pacotes na linha de comando",
    repo = "wireshark/wireshark",
    run = "tshark -h",
    apt = "tshark",
    brew = "wireshark",
    choco = "wireshark",
  },
  tcpdump = {
    bin = "tcpdump",
    name = "tcpdump",
    desc = "Captura e filtro de pacotes (clássico)",
    repo = "the-tcpdump-group/tcpdump",
    run = "tcpdump --help",
    apt = "tcpdump",
    brew = "tcpdump",
  },
  responder = {
    bin = "responder",
    name = "Responder",
    desc = "Envenenamento LLMNR/NBT-NS/mDNS (captura credenciais)",
    repo = "lgandx/Responder",
    run = "sudo responder -h",
    apt = "responder",
  },
  netexec = {
    bin = "nxc",
    name = "NetExec",
    desc = "Pós-exploração de rede/AD (SMB, WinRM, LDAP...)",
    repo = "Pennyw0rth/NetExec",
    run = "nxc --help",
    pipx = "git+https://github.com/Pennyw0rth/NetExec",
    note = "Sucessor do CrackMapExec; instala do repositório oficial via pipx.",
  },

  -- Senhas e cripto (mais) ----------------------------------------
  hashid = {
    bin = "hashid",
    name = "hashID",
    desc = "Identifica o tipo de um hash",
    repo = "psypanda/hashID",
    run = "hashid -h",
    apt = "hashid",
    pipx = "hashid",
  },
  hashcat_utils = {
    bin = "hcxdumptool",
    name = "hcxdumptool",
    desc = "Captura de handshakes Wi-Fi (PMKID/WPA)",
    repo = "ZerBea/hcxdumptool",
    run = "sudo hcxdumptool --help",
    apt = "hcxdumptool",
    brew = "hcxdumptool",
  },
  cyberchef = {
    bin = "cyberchef",
    name = "CyberChef (CLI)",
    desc = "Codificação/decodificação e cripto (canivete suíço)",
    repo = "gchq/CyberChef",
    run = "cyberchef --help",
    note = "O gchq/CyberChef é web; este é o cliente de terminal.",
    npm = "cyberchef",
  },

  -- Alvos e listas ------------------------------------------------
  seclists = {
    bin = "false", -- é um conjunto de arquivos, não um executável
    name = "SecLists",
    desc = "Coleção de wordlists (senhas, diretórios, payloads)",
    repo = "danielmiessler/SecLists",
    run = "ls /usr/share/seclists 2>/dev/null || ls ~/SecLists",
    apt = "seclists",
    data = true,
    paths = { "/usr/share/seclists", "/usr/share/wordlists/seclists", vim.fn.expand("~/SecLists") },
    note = "Pacote de dados: em Kali fica em /usr/share/seclists.",
  },

  -- OSINT e vazamentos --------------------------------------------
  trufflehog = {
    bin = "trufflehog",
    name = "TruffleHog",
    desc = "Caça segredos (chaves, tokens) em repos e arquivos, com verificação",
    repo = "trufflesecurity/trufflehog",
    run = "trufflehog --help",
    go = "github.com/trufflesecurity/trufflehog/v3",
    brew = "trufflehog",
  },
  gitleaks = {
    bin = "gitleaks",
    name = "gitleaks",
    desc = "Procura segredos no histórico do git",
    repo = "gitleaks/gitleaks",
    run = "gitleaks --help",
    go = "github.com/gitleaks/gitleaks/v8",
    brew = "gitleaks",
  },
  whatweb = {
    bin = "whatweb",
    name = "WhatWeb",
    desc = "Identifica tecnologias de um site (CMS, server, libs)",
    repo = "urbanadventurer/WhatWeb",
    run = "whatweb --help",
    apt = "whatweb",
    brew = "whatweb",
  },
  wafw00f = {
    bin = "wafw00f",
    name = "wafw00f",
    desc = "Detecta e identifica WAF protegendo um site",
    repo = "EnableSecurity/wafw00f",
    run = "wafw00f -h",
    apt = "wafw00f",
    pipx = "wafw00f",
  },
  cloudenum = {
    bin = "cloud_enum",
    name = "cloud_enum",
    desc = "Enumera recursos públicos em AWS/Azure/GCP",
    repo = "initstring/cloud_enum",
    run = "cloud_enum -h",
    pipx = "git+https://github.com/initstring/cloud_enum",
  },
  s3scanner = {
    bin = "s3scanner",
    name = "S3Scanner",
    desc = "Acha buckets S3 abertos e lista o conteúdo",
    repo = "sa7mon/S3Scanner",
    run = "s3scanner --help",
    go = "github.com/sa7mon/s3scanner",
    pipx = "s3scanner",
  },

  -- Active Directory / Windows ------------------------------------
  bloodhound = {
    bin = "bloodhound-ce-python",
    name = "BloodHound (coletor)",
    desc = "Mapeia caminhos de ataque no AD (coletor Python)",
    repo = "dirkjanm/BloodHound.py",
    run = "bloodhound-ce-python --help",
    pipx = "bloodhound-ce",
    note = "Coletor; a interface BloodHound CE roda em Docker (ver repositório).",
  },
  impacket = {
    bin = "impacket-secretsdump",
    name = "Impacket",
    desc = "Scripts de AD: Kerberoast, secretsdump, ntlmrelayx, psexec",
    repo = "fortra/impacket",
    run = "impacket-secretsdump -h",
    apt = "impacket-scripts",
    pipx = "impacket",
  },
  smbmap = {
    bin = "smbmap",
    name = "smbmap",
    desc = "Enumera compartilhamentos SMB e permissões",
    repo = "ShawnDEvans/smbmap",
    run = "smbmap -h",
    apt = "smbmap",
    pipx = "smbmap",
  },
  enum4linux = {
    bin = "enum4linux-ng",
    name = "enum4linux-ng",
    desc = "Enumeração de Windows/Samba (usuários, grupos, shares)",
    repo = "cddmp/enum4linux-ng",
    run = "enum4linux-ng -h",
    pipx = "enum4linux-ng",
  },
  kerbrute = {
    bin = "kerbrute",
    name = "kerbrute",
    desc = "Força bruta e spray de usuários/senhas via Kerberos",
    repo = "ropnop/kerbrute",
    run = "kerbrute -h",
    go = "github.com/ropnop/kerbrute",
  },
  evilwinrm = {
    bin = "evil-winrm",
    name = "Evil-WinRM",
    desc = "Shell WinRM para pós-exploração em Windows",
    repo = "Hackplayers/evil-winrm",
    run = "evil-winrm --help",
    apt = "evil-winrm",
    note = "Também via RubyGems: gem install evil-winrm.",
  },
  certipy = {
    bin = "certipy",
    name = "Certipy",
    desc = "Abusos de AD CS (certificados do Active Directory)",
    repo = "ly4k/Certipy",
    run = "certipy --help",
    pipx = "certipy-ad",
  },

  -- Payloads e fuzzing web ----------------------------------------
  dalfox = {
    bin = "dalfox",
    name = "dalfox",
    desc = "Scanner de XSS rápido e com verificação",
    repo = "hahwul/dalfox",
    run = "dalfox --help",
    go = "github.com/hahwul/dalfox/v2",
    brew = "dalfox",
  },
  httprobe = {
    bin = "httprobe",
    name = "httprobe",
    desc = "Testa quais hosts respondem em HTTP/HTTPS",
    repo = "tomnomnom/httprobe",
    run = "httprobe -h",
    go = "github.com/tomnomnom/httprobe",
  },
  proxychains = {
    bin = "proxychains4",
    name = "proxychains-ng",
    desc = "Encaminha qualquer ferramenta por um proxy (SOCKS/Tor)",
    repo = "rofl0r/proxychains-ng",
    run = "proxychains4 -h",
    apt = "proxychains4",
    brew = "proxychains-ng",
  },
}

--- Ordem na tela: cada seção é { título, { ids... } }. Todo id tem de existir
--- em M.tools (o teste cobra) e aparecer em exatamente uma seção.
M.sections = {
  {
    "Reconhecimento",
    { "nmap", "masscan", "naabu", "subfinder", "amass", "dnsx", "dnsrecon", "httpx" },
  },
  {
    "Web (varredura e crawling)",
    {
      "nuclei",
      "zap",
      "nikto",
      "wpscan",
      "sqlmap",
      "ffuf",
      "feroxbuster",
      "gobuster",
      "dirsearch",
      "katana",
      "hakrawler",
      "gau",
      "waybackurls",
      "wuzz",
    },
  },
  {
    "OSINT e vazamentos",
    { "trufflehog", "gitleaks", "whatweb", "wafw00f", "cloudenum", "s3scanner" },
  },
  {
    "Interceptação (proxy e pacotes)",
    { "mitmproxy", "termshark", "tshark", "tcpdump", "bettercap", "responder", "proxychains" },
  },
  { "Payloads e fuzzing", { "dalfox", "httprobe" } },
  { "Senhas e cripto", { "hashcat", "john", "hydra", "hashid", "cyberchef" } },
  { "Wi-Fi", { "aircrack", "wifite", "hashcat_utils" } },
  {
    "Exploração e Active Directory",
    {
      "metasploit",
      "sliver",
      "netexec",
      "impacket",
      "bloodhound",
      "smbmap",
      "enum4linux",
      "kerbrute",
      "evilwinrm",
      "certipy",
    },
  },
  { "Alvos e listas", { "seclists" } },
}

-- Como cada método instala, na ordem de preferência por sistema. Cada entrada é
-- { campo em M.tools, "comando %s", ferramenta de que depende }.
local METHODS = {
  apt = { "sudo apt-get install -y %s", "apt-get" },
  brew = { "brew install %s", "brew" },
  choco = { "choco install -y %s", "choco" },
  go = { "go install %s@latest", "go" },
  cargo = { "cargo install %s", "cargo" },
  pipx = { "pipx install %s", "pipx" },
  npm = { "npm install -g %s", "npm" },
}
local ORDER = {
  win = { "choco", "cargo", "pipx", "npm" },
  mac = { "brew", "go", "cargo", "pipx", "npm" },
  linux_apt = { "apt", "go", "cargo", "pipx", "npm" }, -- com apt-get presente
  linux = { "go", "cargo", "pipx", "npm", "apt" }, -- sem apt-get: apt vira último recurso
}

--- Comando oficial para instalar `t` NESTE sistema (nil = não há caminho aqui).
--- Devolve também a ferramenta de que o comando depende (go, cargo, apt-get...),
--- para o painel avisar quando ela falta.
---@param t table ferramenta de M.tools
---@param sys? table sistema_operacional (injetável para teste)
---@return string? cmd, string? needs
function M.install_cmd(t, sys)
  sys = sys or O
  local order
  if sys.is_win then
    order = ORDER.win
  elseif sys.is_mac then
    order = ORDER.mac
  else
    order = (t.apt and sys.has("apt-get")) and ORDER.linux_apt or ORDER.linux
  end
  for _, field in ipairs(order) do
    if t[field] then
      local m = METHODS[field]
      return m[1]:format(t[field]), m[2]
    end
  end
  -- instalador do próprio projeto, quando não há pacote (Linux/macOS)
  if t.script and not sys.is_win then
    return (sys.is_mac and (t.script.mac or t.script.linux)) or t.script.linux, "curl"
  end
  return nil -- no Windows, o resto roda pela WSL (Linux)
end

--- um pacote de dados (sem executável) existe se alguma das pastas existir
local function data_present(t)
  for _, p in ipairs(t.paths or {}) do
    if vim.uv.fs_stat(p) then
      return true
    end
  end
  return false
end

---@return "installed"|"missing"|"unsupported"
function M.status(t, sys)
  sys = sys or O
  local there = t.data and data_present(t) or sys.has(t.bin)
  if there then
    return "installed"
  end
  return M.install_cmd(t, sys) and "missing" or "unsupported"
end

--- como abrir a ferramenta quando já está instalada
function M.run_cmd(t)
  return t.run
end

--- endereço do repositório oficial, para conferir o código
function M.repo_url(t)
  return "https://github.com/" .. t.repo
end

------------------------------------------------------------------
-- Painel
------------------------------------------------------------------
local SIGN = { installed = "✓", missing = "○", unsupported = "◌" }
local GROUP = { installed = "DiagnosticOk", missing = "DiagnosticWarn", unsupported = "Comment" }

--- abre `cmd` num terminal (shell, para aceitar pipe/sudo) e atualiza o painel
local function run_in_terminal(cmd, title, view)
  Exec.terminal(O.shell(cmd), title, function()
    if view and vim.api.nvim_buf_is_valid(view.buf) then
      view.refresh()
    end
  end)
end

local function do_install(t, view)
  local cmd, needs = M.install_cmd(t, O)
  if not cmd then
    local how = O.is_win and "Esta ferramenta não tem instalação direta no Windows: use pela WSL (Linux)."
      or ("Sem caminho de instalação conhecido aqui. Veja o repositório: " .. M.repo_url(t))
    return notify(how, vim.log.levels.WARN)
  end
  local note = {
    "Instalar " .. t.name .. " de fonte oficial (" .. M.repo_url(t) .. ").",
  }
  if needs and not O.has(needs) then
    note[#note + 1] = "Precisa de '" .. needs .. "' instalado antes (não encontrei no PATH)."
  end
  if t.note then
    note[#note + 1] = t.note
  end
  Exec.preview({
    title = "Instalar " .. t.name,
    script = cmd,
    note = note,
    run = function(script)
      run_in_terminal(script, "Instalar " .. t.name, view)
    end,
  })
end

local function do_launch(t, view)
  if M.status(t, O) ~= "installed" then
    return do_install(t, view)
  end
  view.close()
  Exec.terminal(O.shell(M.run_cmd(t)), t.name)
end

--- ação que pega a ferramenta sob o cursor
local function on(fn)
  return function(_, view)
    local t = view.item()
    if t then
      fn(t, view)
    end
  end
end

--- Percorre as seções na ordem da tela, chamando fn(section_title, tool, id).
--- É a fonte única de iteração: contagem, painel e relatório usam esta função.
function M.each(fn)
  for _, sec in ipairs(M.sections) do
    for _, id in ipairs(sec[2]) do
      fn(sec[1], M.tools[id], id)
    end
  end
end

--- quantas das ferramentas listadas já estão neste PC
function M.counts()
  local n, total = 0, 0
  M.each(function(_, t)
    total = total + 1
    n = n + (M.status(t, O) == "installed" and 1 or 0)
  end)
  return n, total
end

--- Relatório em texto (markdown) do que está pronto e do que falta, por seção.
--- Serve para o `:RedTeam report` e para quem quer ver tudo de uma vez.
---@return string[] linhas
function M.report()
  local out, atual = {}, nil
  M.each(function(section, t)
    if section ~= atual then
      atual = section
      out[#out + 1] = ""
      out[#out + 1] = "## " .. section
    end
    local st = M.status(t, O)
    out[#out + 1] = ("- [%s] %-14s %s"):format(st == "installed" and "x" or " ", t.bin, t.desc)
  end)
  local have, total = M.counts()
  table.insert(out, 1, ("# Red Team — %d de %d ferramentas instaladas"):format(have, total))
  return out
end

--- Mostra o relatório de M.report() numa janela de leitura (markdown).
function M.show_report()
  Exec.explain("Red Team · o que está instalado", M.report())
end

function M.open()
  local have, total = M.counts()
  return Lista.view({
    title = "Red Team · ferramentas",
    width = 76,
    fit = true,
    refresh_key = "r",
    keys = {
      { "<CR>", on(do_launch), "abrir (ou instalar se faltar)" },
      { "i", on(do_install), "instalar de fonte oficial" },
      {
        "y",
        on(function(t)
          local cmd = M.install_cmd(t, O)
          if cmd then
            vim.fn.setreg("+", cmd)
            notify("Comando copiado: " .. cmd, vim.log.levels.INFO)
          else
            notify("Sem instalação direta aqui (veja o repositório com g).", vim.log.levels.WARN)
          end
        end),
        "copiar o comando de instalação",
      },
      {
        "g",
        on(function(t)
          vim.ui.open(M.repo_url(t))
        end),
        "ver o código (repositório)",
      },
      {
        "R",
        function(_, view)
          view.close()
          M.show_report()
        end,
        "relatório do que está instalado",
      },
      {
        "t",
        function(_, view)
          view.close()
          Exec.terminal(nil, "Terminal · red team")
        end,
        "abrir um terminal",
      },
    },
    render = function(set)
      local lines, items, hl = {}, {}, {}
      local function add(line, item, group)
        lines[#lines + 1] = line
        if item then
          items[#lines] = item -- só as ferramentas são selecionáveis (cabeçalho/aviso não)
        end
        if group then
          hl[#hl + 1] = { #lines - 1, group }
        end
      end
      add("  Só onde você tem autorização (lab, CTF, pentest contratado).", false, "Comment")
      -- largura da coluna do executável = o mais longo (limitado, para sobrar descrição)
      local binw = 8
      M.each(function(_, t)
        binw = math.max(binw, #t.bin)
      end)
      binw = math.min(binw, 20)
      local atual
      M.each(function(section, t)
        if section ~= atual then
          atual = section
          add("", false)
          add("  " .. section, false, "Title")
        end
        local st = M.status(t, O)
        add(("  %s %-" .. binw .. "s %s"):format(SIGN[st], t.bin, t.desc), t, GROUP[st])
      end)
      set(lines, items, hl)
    end,
    footer = { ("%d de %d instaladas · ✓ pronta  ○ instalar (i)  ◌ via WSL"):format(have, total) },
  })
end

--- Confere o modelo de dados e devolve a lista de problemas (vazia = tudo certo).
--- O teste usa isto; na vida real roda uma vez ao abrir, avisando sem travar.
---@return string[]
function M.lint()
  local problems, seen = {}, {}
  M.each(function(_, t, id)
    if not t then
      problems[#problems + 1] = id .. ": na seção mas não existe em M.tools"
      return
    end
    if seen[id] then
      problems[#problems + 1] = id .. ": em duas seções"
    end
    seen[id] = true
    for _, campo in ipairs({ "bin", "name", "desc", "repo", "run" }) do
      if type(t[campo]) ~= "string" or t[campo] == "" then
        problems[#problems + 1] = id .. ": falta " .. campo
      end
    end
    if type(t.repo) == "string" and not t.repo:match("^[%w._-]+/[%w._-]+$") then
      problems[#problems + 1] = id .. ": repo fora do formato dono/projeto"
    end
  end)
  for id in pairs(M.tools) do
    if not seen[id] then
      problems[#problems + 1] = id .. ": existe em M.tools mas fora de toda seção"
    end
  end
  return problems
end

return M
