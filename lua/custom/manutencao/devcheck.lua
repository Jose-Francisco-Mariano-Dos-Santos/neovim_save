------------------------------------------------------------------
-- DEVCHECK — tudo o que esta config precisa fora do Neovim
--
-- Verifica programas, pacotes do sistema, fonte e clipboard; lista o que
-- falta e instala pelo gerenciador do sistema:
--   Linux   apt, dnf, pacman, zypper, apk, xbps (+ instaladores sem sudo em ~/.local/bin)
--   macOS   Homebrew (https://brew.sh) (+ instaladores na pasta bin do Homebrew)
--   Windows winget (já vem no Windows 10/11) (+ instaladores em %LOCALAPPDATA%\nvim-tools)
-- x86_64 e arm64. O que não tiver pacote nem instalador aparece com a instrução manual.
--
-- Tolerante a diferenças entre sistemas e a falhas:
--   * nome de pacote com alternativas: "openjdk-21-jdk|default-jdk" (a primeira
--     que existir neste sistema); no Linux confere antes e, se nenhuma existir,
--     mostra os nomes parecidos;
--   * um pacote que falha não derruba os outros (lote → um por vez) e no fim
--     sai a lista do que falhou;
--   * programa instalado fora do PATH (~/.local/bin, /usr/sbin...) é achado e
--     avisado (lua/custom/base/sistema_operacional.lua põe essas pastas no PATH do Neovim).
--
-- Sistema novo (antes mesmo dos plugins existirem):
--     nvim -l ~/.config/nvim/lua/custom/manutencao/devcheck.lua          interativo
--     nvim -l ~/.config/nvim/lua/custom/manutencao/devcheck.lua --list   só lista
--     nvim -l ~/.config/nvim/lua/custom/manutencao/devcheck.lua --yes    instala tudo
--     nvim -l ~/.config/nvim/lua/custom/manutencao/devcheck.lua --opcionais   pergunta também os opcionais (○)
--     nvim -l ~/.config/nvim/lua/custom/manutencao/devcheck.lua --so cfr,jadx   só estas (mesmo opcionais)
--   No fim, oferece restaurar os plugins nas versões do lazy-lock.json.
--
-- Dentro do Neovim:  :DevCheck
--     i = instalar o que falta (terminal)   y = copiar comando da linha
--     Y = copiar comando que instala tudo   q = fechar
--
-- Para acrescentar uma ferramenta: adicione em M.groups (bin, why e
-- pkg/brew/winget e/ou script/sh_mac/ps). Não depende de nenhum plugin nem de outro módulo.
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
  {
    name = "apt",
    os = "linux",
    bin = "apt-get",
    -- espera o apt do sistema (atualização automática) em vez de falhar na hora
    update = "sudo apt-get -o DPkg::Lock::Timeout=120 update",
    -- --no-remove: se instalar exigir tirar outro pacote, o apt para em vez de remover
    install = "sudo apt-get -o DPkg::Lock::Timeout=120 install -y --no-remove",
  },
  { name = "dnf", os = "linux", bin = "dnf", install = "sudo dnf install -y" },
  {
    name = "pacman",
    os = "linux",
    bin = "pacman",
    -- `-Sy` seguido de `-S` mistura versões e pode quebrar o sistema: a lista só é baixada se não houver
    -- nenhuma. Pacote que saiu do ar (404) só falha: aí é `sudo pacman -Syu`, por sua conta
    update = '[ -n "$(ls /var/lib/pacman/sync/*.db 2>/dev/null)" ] || sudo pacman -Sy',
    install = "sudo pacman -S --needed --noconfirm",
  },
  { name = "zypper", os = "linux", bin = "zypper", update = "sudo zypper refresh", install = "sudo zypper install -y" },
  { name = "apk", os = "linux", bin = "apk", update = "sudo apk update", install = "sudo apk add" },
  {
    name = "xbps",
    os = "linux",
    bin = "xbps-install",
    update = "sudo xbps-install -S",
    install = "sudo xbps-install -y",
  },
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
# última tag; sem a API do GitHub (limite de 60 pedidos/hora), pelo redirecionamento da página
latest() {
  local t
  t=$(curl -fsSL "https://api.github.com/repos/$1/releases/latest" 2>/dev/null | grep -o '"tag_name": *"[^"]*"' | cut -d'"' -f4) || true
  [ -n "$t" ] || t=$(curl -fsSLI -o /dev/null -w '%{url_effective}' "https://github.com/$1/releases/latest" | sed 's#.*/tag/##')
  case "$t" in ""|http*) echo "!! não achei a última versão de $1" >&2; return 1 ;; esac
  echo "$t"
}
# root (container, VPS nova) ou sistema sem sudo: roda direto
if [ "$(id -u)" = 0 ] || ! command -v sudo >/dev/null 2>&1; then sudo() { "$@"; }; fi
# troca uma pasta instalada só com a nova pronta: se algo falhar antes, a versão antiga continua
trocar() { # nova destino
  [ -e "$2" ] || [ ! -e "$2.antigo" ] || mv "$2.antigo" "$2"
  rm -rf "$2.novo" "$2.antigo"
  mv "$1" "$2.novo" || return 1
  [ ! -e "$2" ] || mv "$2" "$2.antigo" || return 1
  mv "$2.novo" "$2" || { mv "$2.antigo" "$2"; return 1; }
  rm -rf "$2.antigo"
}
# algum destes comandos existe? (também nas pastas que costumam ficar fora do PATH)
have() {
  for b in "$@"; do
    command -v "$b" >/dev/null 2>&1 && return 0
    for d in "$B" /usr/sbin /sbin /usr/local/bin /opt/homebrew/bin; do [ -x "$d/$b" ] && return 0; done
  done
  return 1
}
]]

--- Funções do gerenciador para o script (Linux): o pacote existe? já está instalado?
--- nomes parecidos (quando o pedido não existe nesta distro/versão)
M.pm_shell = {
  apt = {
    avail = [[apt-cache show "$1" >/dev/null 2>&1]],
    installed = [[dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -q 'install ok installed']],
    similar = [[apt-cache search --names-only "^${1%%[-.0-9]*}" 2>/dev/null | cut -d' ' -f1]],
  },
  dnf = {
    avail = [[dnf -q info "$1" >/dev/null 2>&1]],
    installed = [[rpm -q "$1" >/dev/null 2>&1]],
    similar = [[dnf -q repoquery --qf '%{name}\n' "${1%%[-.0-9]*}*" 2>/dev/null]],
  },
  pacman = {
    avail = [[pacman -Si "$1" >/dev/null 2>&1 || pacman -Sg "$1" >/dev/null 2>&1]],
    installed = [[pacman -Q "$1" >/dev/null 2>&1]],
    similar = [[pacman -Ssq "^${1%%[-.0-9]*}" 2>/dev/null]],
  },
  zypper = {
    avail = [[zypper -q info "$1" 2>/dev/null | grep -q '^Name']],
    installed = [[rpm -q "$1" >/dev/null 2>&1]],
    similar = [[zypper -q se "${1%%[-.0-9]*}" 2>/dev/null | awk -F'|' 'NR>2{gsub(/ /,"",$2); print $2}']],
  },
  apk = {
    avail = [[apk search -e "$1" 2>/dev/null | grep -q .]],
    installed = [[apk info -e "$1" >/dev/null 2>&1]],
    similar = [[apk search "${1%%[-.0-9]*}" 2>/dev/null | sed 's/-[0-9].*//']],
  },
  xbps = {
    avail = [[xbps-query -R "$1" >/dev/null 2>&1]],
    installed = [[xbps-query "$1" >/dev/null 2>&1]],
    similar = [[xbps-query -Rs "${1%%[-.0-9]*}" 2>/dev/null | awk '{print $2}' | sed 's/-[0-9].*//']],
  },
}

--- Parte do script que escolhe, entre as alternativas, o pacote que existe (Linux)
---@param pm DevManager
function M.pm_functions(pm)
  local f = M.pm_shell[pm.name]
  return table.concat({
    ("avail() { %s; }"):format(f.avail),
    ("installed() { %s; }"):format(f.installed),
    ("similar() { { %s; } | sort -u | head -6 | tr '\\n' ' '; }"):format(f.similar),
    [[PKGS=""; FALHAS=""
# want <ferramenta> <pacote[,alternativa...]>... — guarda em PKGS o 1º nome que existe neste sistema
want() {
  local t=$1 spec p got s alt; shift
  for spec in "$@"; do
    got=""
    for p in ${spec//,/ }; do
      if installed "$p" || avail "$p"; then got=$p; break; fi
    done
    if [ -n "$got" ]; then
      PKGS="$PKGS $got"
    else
      s=$(similar "${spec%%,*}")
      alt=${spec//,/ / }
      echo "!! $t: não existe o pacote $alt neste sistema${s:+ — parecidos: $s}"
      FALHAS="$FALHAS $t"
    fi
  done
}]],
  }, "\n")
end

-- pasta desta config (este arquivo é lua/custom/manutencao/devcheck.lua)
M.config_dir =
  vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(vim.fs.normalize(debug.getinfo(1, "S").source:sub(2))))))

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
  -- telas de banco do <leader>D (binário único do GitHub; iredis em Python)
  lazysql = [[curl -fsSL "https://github.com/jorgerojas26/lazysql/releases/latest/download/lazysql_Linux_$X.tar.gz" | tar xz lazysql
install -m755 lazysql "$B/"]],
  dblab = [[v=$(latest danvergara/dblab)
curl -fsSL "https://github.com/danvergara/dblab/releases/download/$v/dblab_${v#v}_linux_$A.tar.gz" | tar xz dblab
install -m755 dblab "$B/"]],
  vimongo = [[curl -fsSL "https://github.com/kopecmaciej/vi-mongo/releases/latest/download/vi-mongo_Linux_$X.tar.gz" | tar xz vi-mongo
install -m755 vi-mongo "$B/"]],
  iredis = [[python3 -m venv "$HOME/.local/iredis"
"$HOME/.local/iredis/bin/pip" install -q -U iredis
ln -sf "$HOME/.local/iredis/bin/iredis" "$B/iredis"]],
  -- instalador oficial: baixa e só então roda. Com `curl | sh`, sem internet o sh recebe um
  -- texto vazio, "dá certo", e o DevCheck diria "pronto" sem ter instalado nada
  -- juliaup: guarda as versões em ~/.juliaup (sem sudo)
  julia = [[curl -fsSLo juliaup.sh https://install.julialang.org
sh juliaup.sh --yes
ln -sf "$HOME/.juliaup/bin/julia" "$B/julia"]],
  -- rustup: instalador oficial, tudo em ~/.cargo e ~/.rustup (sem sudo)
  rust = [[curl --proto '=https' --tlsv1.2 -fsSLo rustup.sh https://sh.rustup.rs
sh rustup.sh -y
for b in cargo rustc rustup; do ln -sf "$HOME/.cargo/bin/$b" "$B/$b"; done]],
  -- última versão estável de ziglang.org (os pacotes das distribuições costumam estar atrasados)
  zig = [[arq=$(uname -m)
url=$(curl -fsSL https://ziglang.org/download/index.json | grep -o "https://ziglang.org/download/[0-9.]*/zig-$arq-linux-[0-9.]*\.tar\.xz" | sort -V | tail -1)
[ -n "$url" ] || { echo "!! não achei o Zig para $arq em https://ziglang.org/download"; exit 1; }
curl -fsSL "$url" | tar -xJ
trocar "$(ls -d zig-*-linux-*)" "$HOME/.local/zig"
ln -sf "$HOME/.local/zig/zig" "$B/zig"]],
  gradle = [[url=$(curl -fsSL https://services.gradle.org/versions/current | grep -o '"downloadUrl" *: *"[^"]*"' | cut -d'"' -f4)
curl -fsSLo gradle.zip "$url"
unzip -q gradle.zip -d gradle-novo
trocar gradle-novo "$HOME/.local/gradle"
ln -sf "$(ls -d "$HOME"/.local/gradle/gradle-*)/bin/gradle" "$B/gradle"]],
  oci = [[curl -fsSLo oci.sh https://raw.githubusercontent.com/oracle/oci-cli/master/scripts/install/install.sh
bash oci.sh --accept-all-defaults --exec-dir "$B"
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
  -- radare2: o Debian 13 tirou o pacote do apt; o .deb oficial do GitHub serve em Debian e Ubuntu
  radare2 = [[v=$(latest radareorg/radare2)
curl -fsSLo "radare2_${v}_$A.deb" "https://github.com/radareorg/radare2/releases/download/$v/radare2_${v}_$A.deb"
sudo apt-get install -y --no-remove "./radare2_${v}_$A.deb"]],
  -- CFR:um .jar só; o comando `cfr` é um atalho para `java -jar`
  cfr = [[v=$(latest leibnitz27/cfr)
D="$HOME/.local/share/cfr"; mkdir -p "$D"
curl -fsSLo cfr.jar "https://github.com/leibnitz27/cfr/releases/download/$v/cfr-$v.jar"
mv cfr.jar "$D/cfr.jar"
printf '#!/bin/sh\nexec java -jar "%s/cfr.jar" "$@"\n' "$D" > "$B/cfr"
chmod +x "$B/cfr"]],
  -- GEF: um arquivo só; o gdb carrega pelo ~/.gdbinit (a linha só é acrescentada se faltar)
  gef = [[curl -fsSLo gef.py https://raw.githubusercontent.com/hugsy/gef/main/gef.py
mv gef.py "$HOME/.gef.py"
touch "$HOME/.gdbinit"
[ -z "$(tail -c 1 "$HOME/.gdbinit")" ] || echo >> "$HOME/.gdbinit"
grep -q 'gef.py' "$HOME/.gdbinit" || echo 'source ~/.gef.py' >> "$HOME/.gdbinit"
echo ">> GEF ligado no gdb. Para desligar: apague a linha 'source ~/.gef.py' do ~/.gdbinit"]],
  -- Ghidra: ~400 MB de download, ~1 GB instalado; precisa do JDK 21 (grupo Java)
  ghidra = [[url=$(curl -fsSL https://api.github.com/repos/NationalSecurityAgency/ghidra/releases/latest | grep -o '"browser_download_url": *"[^"]*\.zip"' | cut -d'"' -f4 | head -1)
[ -n "$url" ] || { echo "!! não achei o download do Ghidra em github.com/NationalSecurityAgency/ghidra/releases"; exit 1; }
curl -fSLo ghidra.zip "$url"
unzip -q ghidra.zip -d g
trocar "$(ls -d g/ghidra_*)" "$HOME/.local/ghidra"
ln -sf "$HOME/.local/ghidra/support/analyzeHeadless" "$B/analyzeHeadless"
ln -sf "$HOME/.local/ghidra/ghidraRun" "$B/ghidra"]],
  jadx = [[v=$(latest skylot/jadx)
curl -fsSLo jadx.zip "https://github.com/skylot/jadx/releases/download/$v/jadx-${v#v}.zip"
unzip -q jadx.zip -d jadx-novo
trocar jadx-novo "$HOME/.local/jadx"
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
  -- Oracle Instant Client (zip público, sem login); o sqlplus precisa achar as .so
  -- da pasta dele, por isso o atalho é um script que liga o LD_LIBRARY_PATH
  sqlplus = [[S=$([ "$A" = amd64 ] && echo linuxx64 || echo linux-arm64)
D="$HOME/.local/oracle"
for p in basiclite sqlplus; do
  curl -fsSLo "$p.zip" "https://download.oracle.com/otn_software/linux/instantclient/instantclient-$p-$S.zip"
  unzip -oq "$p.zip" -d oracle-novo
done
trocar oracle-novo "$D"
IC=$(ls -d "$D"/instantclient_* | head -1)
# Debian 13 / Ubuntu 24.04 renomearam a libaio.so.1 para libaio.so.1t64: um link na pasta do sqlplus resolve
if ! ldconfig -p 2>/dev/null | grep -q 'libaio\.so\.1 '; then
  t64=$(ldconfig -p 2>/dev/null | grep -o '/[^ ]*libaio\.so\.1t64[^ ]*' | head -1)
  [ -n "$t64" ] && ln -sf "$t64" "$IC/libaio.so.1"
fi
printf '#!/bin/sh\nLD_LIBRARY_PATH="%s${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" exec "%s/sqlplus" "$@"\n' "$IC" "$IC" > "$B/sqlplus"
chmod +x "$B/sqlplus"]],
}

---------------------------------------------------------------
-- Instaladores do macOS (bash; vão para a pasta bin do Homebrew, que já está no PATH)
---------------------------------------------------------------
M.prelude_mac = [[
set -e
B="$(brew --prefix 2>/dev/null)/bin"; [ -d "$B" ] || { B="$HOME/.local/bin"; mkdir -p "$B"; }
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT; cd "$W"
]]

-- Xcode Command Line Tools: clang, clang++, make, lldb, git (abre a janela da Apple)
local xcode = [[if xcode-select -p >/dev/null 2>&1; then echo "já instaladas"; else
xcode-select --install || true
echo ">> Conclua a instalação na janela da Apple e rode o DevCheck de novo"; fi]]

local mac_scripts = {
  xcode = xcode,
  esp = ('ln -sf "%s/bin/esp" "$B/esp"'):format(M.config_dir),
  cqlsh = scripts.cqlsh,
  -- o Homebrew não liga o JDK no sistema; na pasta do usuário não precisa de sudo
  java = [[jdk="$(brew --prefix openjdk@21)/libexec/openjdk.jdk"
[ -d "$jdk" ] || { echo "!! o openjdk@21 do Homebrew não está em $jdk"; exit 1; }
mkdir -p "$HOME/Library/Java/JavaVirtualMachines"
ln -sfn "$jdk" "$HOME/Library/Java/JavaVirtualMachines/openjdk-21.jdk"]],
  rust = [["$(brew --prefix rustup)/bin/rustup" default stable]],
  vimongo = [[X=$(uname -m); [ "$X" = arm64 ] || X=x86_64
curl -fsSL "https://github.com/kopecmaciej/vi-mongo/releases/latest/download/vi-mongo_Darwin_$X.tar.gz" | tar xz vi-mongo
install -m755 vi-mongo "$B/"]],
  frida = scripts.frida,
  sqlplus = [[brew tap InstantClientTap/instantclient
brew install instantclient-basiclite instantclient-sqlplus]],
}

---------------------------------------------------------------
-- Instaladores do Windows (PowerShell 5.1, sem administrador): cada ferramenta
-- fica em %LOCALAPPDATA%\nvim-tools\<nome>, com um atalho .cmd em ...\nvim-tools\bin,
-- pasta que entra no PATH do usuário uma vez só.
-- Cuidado: o PowerShell não diferencia maiúsculas nos nomes de variável: um
-- `$b` num laço apaga o `$B` (pasta dos atalhos). Laços usam `$n`.
---------------------------------------------------------------
M.prelude_win = [[
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$T = Join-Path $env:LOCALAPPDATA 'nvim-tools'
$B = Join-Path $T 'bin'
New-Item -ItemType Directory -Force -Path $B | Out-Null
$Falhas = @()
function Update-Path {
  $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
}
function Add-UserPath($d) {
  $u = [Environment]::GetEnvironmentVariable('Path', 'User'); if (-not $u) { $u = '' }
  if (($u -split ';') -notcontains $d) { [Environment]::SetEnvironmentVariable('Path', ($u.TrimEnd(';') + ';' + $d).TrimStart(';'), 'User') }
  if (($env:Path -split ';') -notcontains $d) { $env:Path = $env:Path + ';' + $d }
}
Add-UserPath $B
function Get-File($url, $out) { Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $out }
# última tag; sem a API (limite de 60/hora) vai pelo redirecionamento da página
function Get-Latest($repo) {
  try { return (Invoke-RestMethod -UseBasicParsing "https://api.github.com/repos/$repo/releases/latest").tag_name } catch {}
  $loc = (curl.exe -sI "https://github.com/$repo/releases/latest" | Select-String -Pattern '^location:\s*(\S+)').Matches.Groups[1].Value
  if (-not $loc) { throw "não achei a última versão de $repo" }
  return ($loc -split '/tag/')[-1]
}
function Get-Asset($repo, $pattern) {
  $rel = Invoke-RestMethod -UseBasicParsing "https://api.github.com/repos/$repo/releases/latest"
  $a = $rel.assets | Where-Object { $_.name -match $pattern } | Select-Object -First 1
  if (-not $a) { throw "nenhum arquivo '$pattern' na última versão de $repo" }
  return $a.browser_download_url
}
# extrai um .zip sem o Expand-Archive: no Windows PowerShell 5.1 com o módulo Archive novo
# (o do PowerShell 7) ele quebra com "Cannot find an overload for ExtractToDirectory".
# Entrada por entrada, sobrescrevendo, e recusando caminhos que saiam da pasta (zip slip).
function Expand-Zip($file, $dir) {
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  $src = (Resolve-Path -LiteralPath $file).Path
  if (-not [System.IO.Path]::IsPathRooted($dir)) { $dir = Join-Path (Get-Location).Path $dir }
  $dst = [System.IO.Path]::GetFullPath($dir).TrimEnd('\', '/')
  New-Item -ItemType Directory -Force -Path $dst | Out-Null
  $zip = [System.IO.Compression.ZipFile]::OpenRead($src)
  try {
    foreach ($e in $zip.Entries) {
      $out = [System.IO.Path]::GetFullPath((Join-Path $dst $e.FullName))
      if (-not $out.StartsWith($dst + [System.IO.Path]::DirectorySeparatorChar, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "entrada do zip fora da pasta de destino: $($e.FullName)"
      }
      if ($e.Name -eq '') { New-Item -ItemType Directory -Force -Path $out | Out-Null; continue }
      New-Item -ItemType Directory -Force -Path (Split-Path -Parent $out) | Out-Null
      [System.IO.Compression.ZipFileExtensions]::ExtractToFile($e, $out, $true)
    }
  } finally { $zip.Dispose() }
}
function Expand-Fresh($file, $dir) {
  if (Test-Path $dir) { Remove-Item -Recurse -Force $dir }
  New-Item -ItemType Directory -Force -Path $dir | Out-Null
  if ($file -match '\.zip$') { Expand-Zip $file $dir } else { tar -xzf $file -C $dir; if ($LASTEXITCODE) { throw 'tar falhou' } }
}
function Find-One($dir, $name) {
  $f = Get-ChildItem -Path $dir -Recurse -Filter $name -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName
  if (-not $f) { throw "não achei $name em $dir" }
  return $f
}
function New-Shim($name, $cmdline) { Set-Content -Encoding ASCII -Path (Join-Path $B "$name.cmd") -Value "@echo off`r`n$cmdline %*" }
function Get-Python {
  foreach ($p in 'py', 'python', 'python3') {
    $c = Get-Command $p -ErrorAction SilentlyContinue
    if ($c -and $c.Source -notmatch 'WindowsApps') { return $c.Source }
  }
  throw 'Python não encontrado: instale o python3 pelo DevCheck antes'
}
# ambiente Python próprio (não mexe no Python do sistema) e atalhos para os comandos dele
function New-Venv($name, $pkgs, $bins) {
  $py = Get-Python; $d = Join-Path $T $name
  if ((Split-Path $py -Leaf) -eq 'py.exe') { & $py -3 -m venv $d } else { & $py -m venv $d }
  if ($LASTEXITCODE) { throw 'python -m venv falhou' }
  $vpy = Join-Path $d 'Scripts\python.exe'
  & $vpy -m pip install -q -U @pkgs; if ($LASTEXITCODE) { throw 'pip install falhou' }
  foreach ($n in $bins) {
    $exe = Join-Path $d "Scripts\$n.exe"
    if (Test-Path $exe) { New-Shim $n ('"' + $exe + '"') } else { New-Shim $n ('"' + $vpy + '" "' + (Join-Path $d "Scripts\$n") + '"') }
  }
}
# atalho para um programa que vem com o Git for Windows (usr\bin), fora do PATH
function New-GitShim($name) {
  $git = (Get-Command git -ErrorAction SilentlyContinue).Source
  if (-not $git) { throw 'Git não encontrado: instale o git pelo DevCheck antes' }
  $root = Split-Path (Split-Path $git)
  $exe = @("$root\usr\bin\$name.exe", "$(Split-Path $root)\usr\bin\$name.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
  if (-not $exe) { throw "o Git deste PC não tem usr\bin\$name.exe" }
  New-Shim $name ('"' + $exe + '"')
}
# um passo isolado: se falhar, avisa e segue para o próximo
function Step($label, [scriptblock]$sb) {
  Write-Host ''; Write-Host "==> $label"
  $W = Join-Path $env:TEMP ('devcheck-' + [guid]::NewGuid()); New-Item -ItemType Directory -Force -Path $W | Out-Null
  Push-Location $W; $old = $ErrorActionPreference; $ErrorActionPreference = 'Stop'
  try { & $sb } catch { Write-Host "!! falhou: $label - $($_.Exception.Message)" -ForegroundColor Red; $script:Falhas += $label }
  finally { $ErrorActionPreference = $old; Pop-Location; Remove-Item -Recurse -Force $W -ErrorAction SilentlyContinue }
}
# 0 = instalou · 0x8A15002B = nada para atualizar · 0x8A150061 = já instalado
$WingetOk = @(0, -1978335189, -1978335135)
# tenta os IDs na ordem (nome muda entre versões: PHP.PHP.8.3 / PHP.PHP.8.4)
function Install-Winget($label, $ids) {
  foreach ($id in $ids) {
    Write-Host ''; Write-Host "==> $label ($id)"
    winget install -e --accept-source-agreements --accept-package-agreements --id $id
    if ($WingetOk -contains $LASTEXITCODE) { return }
    Write-Host "!! winget não instalou $id (código $LASTEXITCODE)" -ForegroundColor Yellow
  }
  $script:Falhas += $label
}
]]

local ps_scripts = {
  mvn = [[$meta = [xml](Invoke-WebRequest -UseBasicParsing 'https://repo.maven.apache.org/maven2/org/apache/maven/apache-maven/maven-metadata.xml').Content
$v = $meta.metadata.versioning.versions.version | Where-Object { $_ -match '^3\.\d+\.\d+$' } | Sort-Object { [version]$_ } | Select-Object -Last 1
Get-File "https://repo.maven.apache.org/maven2/org/apache/maven/apache-maven/$v/apache-maven-$v-bin.zip" mvn.zip
Expand-Fresh mvn.zip (Join-Path $T 'maven')
New-Shim mvn ('call "' + (Find-One (Join-Path $T 'maven') 'mvn.cmd') + '"')]],
  gradle = [[Get-File (Invoke-RestMethod -UseBasicParsing 'https://services.gradle.org/versions/current').downloadUrl gradle.zip
Expand-Fresh gradle.zip (Join-Path $T 'gradle')
New-Shim gradle ('call "' + (Find-One (Join-Path $T 'gradle') 'gradle.bat') + '"')]],
  composer = [[$d = Join-Path $T 'composer'; New-Item -ItemType Directory -Force -Path $d | Out-Null
Get-File 'https://getcomposer.org/download/latest-stable/composer.phar' (Join-Path $d 'composer.phar')
New-Shim composer ('php "' + (Join-Path $d 'composer.phar') + '"')]],
  -- só o cliente: o zip do port para Windows (o servidor fica no container do projeto)
  redis = [[Get-File (Get-Asset 'tporadowski/redis' '^Redis-x64-.*\.zip$') redis.zip
Expand-Fresh redis.zip (Join-Path $T 'redis')
New-Shim redis-cli ('"' + (Find-One (Join-Path $T 'redis') 'redis-cli.exe') + '"')]],
  cfr = [[$v = Get-Latest 'leibnitz27/cfr'; $d = Join-Path $T 'cfr'; New-Item -ItemType Directory -Force -Path $d | Out-Null
Get-File "https://github.com/leibnitz27/cfr/releases/download/$v/cfr-$v.jar" (Join-Path $d 'cfr.jar')
New-Shim cfr ('java -jar "' + (Join-Path $d 'cfr.jar') + '"')]],
  jadx = [[$v = Get-Latest 'skylot/jadx'
Get-File "https://github.com/skylot/jadx/releases/download/$v/jadx-$($v.TrimStart('v')).zip" jadx.zip
Expand-Fresh jadx.zip (Join-Path $T 'jadx')
foreach ($n in 'jadx', 'jadx-gui') { New-Shim $n ('call "' + (Join-Path $T "jadx\bin\$n.bat") + '"') }]],
  ghidra = [[Get-File (Get-Asset 'NationalSecurityAgency/ghidra' '\.zip$') ghidra.zip
Expand-Fresh ghidra.zip (Join-Path $T 'ghidra')
$g = Split-Path (Find-One (Join-Path $T 'ghidra') 'ghidraRun.bat')
[Environment]::SetEnvironmentVariable('GHIDRA_INSTALL_DIR', $g, 'User'); $env:GHIDRA_INSTALL_DIR = $g
New-Shim analyzeHeadless ('call "' + (Join-Path $g 'support\analyzeHeadless.bat') + '"')
New-Shim ghidra ('call "' + (Join-Path $g 'ghidraRun.bat') + '"')]],
  wabt = [[Get-File (Get-Asset 'WebAssembly/wabt' 'windows.*\.tar\.gz$') wabt.tar.gz
Expand-Fresh wabt.tar.gz (Join-Path $T 'wabt')
# a versão do Windows às vezes não traz o wasm-decompile: atalho para o que vier
$feitos = 0
foreach ($n in 'wasm-decompile', 'wasm2wat') {
  $exe = Get-ChildItem -Path (Join-Path $T 'wabt') -Recurse -Filter "$n.exe" -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName
  if ($exe) { New-Shim $n ('"' + $exe + '"'); $feitos++ }
}
if (-not $feitos) { throw 'o pacote do wabt veio sem wasm-decompile e sem wasm2wat' }]],
  platformio = [[New-Venv 'platformio' @('platformio') @('pio', 'platformio')]],
  cqlsh = [[New-Venv 'cqlsh' @('cqlsh') @('cqlsh')]],
  iredis = [[New-Venv 'iredis' @('iredis') @('iredis')]],
  lazysql = [[Get-File (Get-Asset 'jorgerojas26/lazysql' '_Windows_x86_64\.zip$') lazysql.zip
Expand-Fresh lazysql.zip (Join-Path $T 'lazysql')
New-Shim lazysql ('"' + (Find-One (Join-Path $T 'lazysql') 'lazysql.exe') + '"')]],
  dblab = [[Get-File (Get-Asset 'danvergara/dblab' '_windows_amd64\.tar\.gz$') dblab.tar.gz
Expand-Fresh dblab.tar.gz (Join-Path $T 'dblab')
New-Shim dblab ('"' + (Find-One (Join-Path $T 'dblab') 'dblab.exe') + '"')]],
  vimongo = [[Get-File (Get-Asset 'kopecmaciej/vi-mongo' '_Windows_x86_64\.zip$') vi-mongo.zip
Expand-Fresh vi-mongo.zip (Join-Path $T 'vi-mongo')
New-Shim vi-mongo ('"' + (Find-One (Join-Path $T 'vi-mongo') 'vi-mongo.exe') + '"')]],
  frida = [[New-Venv 'frida' @('frida-tools') @('frida', 'frida-ps', 'frida-trace')]],
  sqlplus = [[$d = Join-Path $T 'oracle'; if (Test-Path $d) { Remove-Item -Recurse -Force $d }
foreach ($p in 'basiclite', 'sqlplus') {
  Get-File "https://download.oracle.com/otn_software/nt/instantclient/instantclient-$p-windows.zip" "$p.zip"
  Expand-Zip "$p.zip" $d
}
New-Shim sqlplus ('"' + (Find-One $d 'sqlplus.exe') + '"')]],
  xxd = [[New-GitShim 'xxd']],
  file = [[New-GitShim 'file']],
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

--- conexão TCP com timeout, sem shell (igual nos três sistemas) → cb(ok), uma vez só
local function tcp_try(host, port, ms, cb)
  local timer, sock, done = vim.uv.new_timer(), nil, false
  local function finish(ok)
    if done then
      return
    end
    done = true
    timer:close()
    if sock and not sock:is_closing() then
      sock:close()
    end
    cb(ok)
  end
  timer:start(ms, 0, function()
    finish(false)
  end)
  vim.uv.getaddrinfo(host, nil, { family = "inet", socktype = "stream" }, function(err, res)
    if done then
      return
    elseif err or not res or not res[1] then
      return finish(false)
    end
    sock = vim.uv.new_tcp()
    sock:connect(res[1].addr, port, function(cerr)
      finish(not cerr)
    end)
  end)
end

--- GitHub por SSH: a porta 22 costuma ser bloqueada em redes de empresa,
--- faculdade e alguns provedores. Só verifica; a correção (porta 443) fica
--- explicada em docs/guias/15-instalacao-e-manutencao.md — nada é alterado sozinho.
--- → cb(achado?). Porta bloqueada leva 3 s para responder: a janela mostra o resto antes.
local function github_ssh_later(cb)
  local cfg = io.open(vim.fn.expand("~/.ssh/config"), "r")
  if cfg then
    local text = cfg:read("*a")
    cfg:close()
    if text:find("ssh%.github%.com") then
      return cb("via porta 443")
    end
  end
  tcp_try("github.com", 22, 3000, function(ok)
    cb(ok and "porta 22 ok" or nil)
  end)
end

--- a mesma conferência, esperando a resposta (modo terminal)
local function github_ssh()
  local done, found = false, nil
  github_ssh_later(function(f)
    done, found = true, f
  end)
  vim.wait(4000, function()
    return done
  end, 20)
  return found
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
--- nome no pkg-config de cada cabeçalho: acha a biblioteca mesmo quando a
--- distribuição põe os arquivos em outra pasta (/usr/include/<arquitetura>, Nix, Linuxbrew)
local pc_name = {
  ["GLFW/glfw3.h"] = "glfw3",
  ["GL/gl.h"] = "gl",
  ["X11/Xlib.h"] = "x11",
  ["X11/extensions/Xrandr.h"] = "xrandr",
  ["vulkan/vulkan.h"] = "vulkan",
}

local function has_headers(...)
  local dirs = {
    "/usr/include",
    "/usr/local/include",
    "/opt/homebrew/include",
    "/home/linuxbrew/.linuxbrew/include",
    "/usr/X11R6/include",
  }
  if vim.env.VULKAN_SDK then
    dirs[#dirs + 1] = vim.fs.normalize(vim.env.VULKAN_SDK) .. "/include"
  end
  local pkgconfig = vim.fn.executable("pkg-config") == 1
  for _, rel in ipairs({ ... }) do
    local here = false
    for _, d in ipairs(dirs) do
      here = here or vim.uv.fs_stat(d .. "/" .. rel) ~= nil
    end
    if not here and pkgconfig and pc_name[rel] then
      vim.fn.system({ "pkg-config", "--exists", pc_name[rel] })
      here = vim.v.shell_error == 0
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

--- Java: no macOS o /usr/bin/java existe sempre, mesmo sem JDK (é um atalho da Apple que só
--- abre um aviso). Quem sabe se há um JDK é o java_home
local function has_java()
  local path = M.where("java")
  if IS_MAC and path == "/usr/bin/java" then
    vim.fn.system({ "/usr/libexec/java_home" })
    return vim.v.shell_error == 0 and "java" or nil
  end
  return path and "java" or nil
end

--- já entrou no grupo (usermod), mas esta sessão ainda não vê: falta sair e entrar
local function serial_pending()
  local groups = " " .. vim.trim(vim.fn.system({ "id", "-nG", vim.uv.os_get_passwd().username })) .. " "
  for _, g in ipairs({ "dialout", "uucp" }) do
    if groups:find(" " .. g .. " ", 1, true) then
      return ("já está no grupo %s: saia da sessão e entre de novo"):format(g)
    end
  end
end

--- Windows: o bash que vem com o Git (o script bin/esp é bash). O bash.exe do
--- System32 é o WSL e não serve. A mesma busca de lua/custom/codigo/placas.lua (M.bash).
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
---@field check_later? fun(cb:fun(found:string?))  a mesma checagem sem esperar (a que pode demorar)
---@field notice? string              é só um aviso, não há o que instalar: o texto diz o que fazer
---@field label? string               nome exibido (padrão: primeiro bin)
---@field why string
---@field pkg? string|table<string,string>|fun(pm:string):string  pacote(s); tabela por gerenciador
---@field script? string              instalador sem sudo (usa M.prelude) — só Linux
---@field needs? string|table<string,string> pacotes do sistema que o `script` precisa (Linux)
---@field sh_mac? string              instalador bash do macOS (usa M.prelude_mac)
---@field ps? string                  instalador PowerShell do Windows (usa M.prelude_win)
---@field post? string                comando depois de instalar o pacote — só Linux
---@field brew? string|false          fórmula do Homebrew ("cask:nome" para apps); false = não tem
---@field winget? string              ID do winget
---@field lab? boolean                só existe no Linux: no macOS/Windows roda no laboratório (container)
--- Em pkg, brew e winget, "a|b" = alternativas (a primeira que existir neste sistema).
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
        sh_mac = xcode,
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
        brew = "python@3.13|python@3.12|python",
        winget = "Python.Python.3.13|Python.Python.3.12",
      },
      {
        check = has_venv,
        label = "python3-venv",
        why = "Mason cria ambientes para pacotes pip (sqlfluff...)",
        pkg = { apt = "python3-venv", dnf = "python3", pacman = "python", zypper = "python3" },
        brew = "python@3.13|python@3.12|python",
        winget = "Python.Python.3.13|Python.Python.3.12",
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
        sh_mac = xcode, -- traz o clang++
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
        brew = false, -- o gdb do Homebrew não roda no Apple Silicon
        sh_mac = xcode, -- o lldb vem com o Xcode Command Line Tools
        winget = "BrechtSanders.WinLibs.POSIX.UCRT", -- o gdb vem junto com o WinLibs
      },
      -- lab: no macOS/Windows roda no laboratório Linux (container, <leader>B)
      {
        bin = "valgrind",
        why = "vazamentos de memória (além dos sanitizers)",
        pkg = "valgrind",
        only = { "linux" },
        lab = true,
      },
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
        ps = ps_scripts.platformio, -- ambiente Python próprio em %LOCALAPPDATA%\nvim-tools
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
        pending = serial_pending,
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
        sh_mac = mac_scripts.esp,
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
          apt = "libglfw3-dev libgl1-mesa-dev|libgl-dev",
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
        pkg = { apt = "glslc|shaderc", dnf = "glslc|shaderc", pacman = "shaderc", zypper = "shaderc" },
        brew = "shaderc",
        winget = "KhronosGroup.VulkanSDK",
      },
      {
        bin = "vulkaninfo",
        why = "ver se a GPU tem Vulkan 1.3 (vulkaninfo --summary)",
        pkg = "vulkan-tools",
        brew = "vulkan-tools",
        winget = "KhronosGroup.VulkanSDK",
      },
    },
  },
  {
    name = "Java / Spring Boot",
    tools = {
      {
        check = has_java,
        label = "java",
        why = "liga jdtls, debug, testes e Spring Boot tools",
        pkg = {
          -- o 21 é o pedido (LTS); distros mais novas/antigas trazem outro
          apt = "openjdk-21-jdk|openjdk-25-jdk|openjdk-17-jdk|default-jdk",
          dnf = "java-21-openjdk-devel|java-25-openjdk-devel|java-latest-openjdk-devel",
          pacman = "jdk21-openjdk|jdk-openjdk",
          zypper = "java-21-openjdk-devel|java-25-openjdk-devel|java-17-openjdk-devel",
        },
        brew = "openjdk@21",
        sh_mac = mac_scripts.java, -- roda depois do brew: sem o link o macOS não vê este JDK
        winget = "EclipseAdoptium.Temurin.21.JDK",
      },
      {
        bin = "mvn",
        why = "projetos Maven",
        pkg = "maven",
        brew = "maven",
        ps = ps_scripts.mvn,
      },
      {
        bin = "gradle",
        why = "projetos Gradle (ou o gradlew do projeto)",
        script = scripts.gradle,
        brew = "gradle",
        ps = ps_scripts.gradle,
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
        winget = "PHP.PHP.8.4|PHP.PHP.8.3",
      },
      {
        bin = "composer",
        why = "pacotes PHP / criar projeto Laravel",
        pkg = "composer",
        brew = "composer",
        ps = ps_scripts.composer, -- precisa do php (vem antes, pelo winget)
      },
      {
        bin = "go",
        why = "liga Go (gopls, delve, testes)",
        pkg = { apt = "golang-go|golang", dnf = "golang", pacman = "go", zypper = "go" },
        brew = "go",
        winget = "GoLang.Go",
      },
      {
        bin = "psql",
        why = "cliente PostgreSQL (<leader>D)",
        pkg = { apt = "postgresql-client", dnf = "postgresql", pacman = "postgresql", zypper = "postgresql" },
        brew = "libpq",
        winget = "PostgreSQL.PostgreSQL.17|PostgreSQL.PostgreSQL.16",
      },
      {
        bin = { "mysql", "mariadb" },
        label = "mysql",
        why = "cliente MySQL/MariaDB (<leader>D)",
        pkg = {
          apt = "mariadb-client|default-mysql-client",
          dnf = "mariadb|mysql",
          pacman = "mariadb-clients",
          zypper = "mariadb-client",
        },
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
        pkg = {
          apt = "redis-tools|valkey-tools",
          dnf = "valkey|redis",
          pacman = "valkey|redis",
          zypper = "redis|valkey",
        },
        brew = "redis",
        ps = ps_scripts.redis,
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
        sh_mac = mac_scripts.cqlsh,
        ps = ps_scripts.cqlsh,
      },
      {
        bin = { "sqlplus", "sql" },
        label = "sqlplus",
        why = "cliente Oracle (<leader>D)",
        -- Oracle Instant Client (Basic Light + SQL*Plus), zip público
        script = scripts.sqlplus,
        needs = {
          apt = "unzip libaio1t64|libaio1",
          dnf = "unzip libaio",
          pacman = "unzip libaio",
          zypper = "unzip libaio1",
        },
        sh_mac = mac_scripts.sqlplus,
        ps = ps_scripts.sqlplus,
      },
      {
        bin = "lazysql",
        why = "tela de banco SQL: tabelas, editar dados (<leader>D)",
        script = scripts.lazysql,
        brew = "lazysql",
        ps = ps_scripts.lazysql,
      },
      {
        bin = "dblab",
        why = "tela de banco do Oracle (<leader>D)",
        script = scripts.dblab,
        brew = "dblab",
        ps = ps_scripts.dblab,
      },
      {
        bin = "vi-mongo",
        why = "tela do MongoDB: coleções, editar documentos (<leader>D)",
        script = scripts.vimongo,
        sh_mac = mac_scripts.vimongo,
        ps = ps_scripts.vimongo,
      },
      {
        bin = "iredis",
        why = "tela do Redis com autocompletar (<leader>D)",
        script = scripts.iredis,
        brew = "iredis",
        ps = ps_scripts.iredis,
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
        sh_mac = xcode,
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
        sh_mac = mac_scripts.rust, -- o rustup do Homebrew vem sem nenhum Rust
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
        winget = "BrechtSanders.WinLibs.POSIX.UCRT", -- objdump, nm, strings vêm com o WinLibs
      },
      -- no Windows, o file e o xxd vêm com o Git (usr\bin, fora do PATH): o instalador cria o atalho
      {
        bin = "file",
        why = "identificar o tipo do arquivo",
        pkg = "file",
        brew = "file-formula",
        winget = "Git.Git",
        ps = ps_scripts.file,
      },
      {
        bin = "xxd",
        why = "editor hexadecimal (tecla x do painel)",
        pkg = { apt = "xxd|vim-common", dnf = "vim-common", pacman = "tinyxxd|xxd|vim", zypper = "xxd|vim" },
        brew = "vim", -- já vem no macOS; se faltar, o do vim do Homebrew
        winget = "Git.Git",
        ps = ps_scripts.xxd,
      },
      {
        bin = "strace",
        why = "chamadas ao sistema de um programa rodando",
        pkg = "strace",
        only = { "linux" },
        lab = true,
      },
      {
        bin = "ltrace",
        why = "chamadas a bibliotecas de um programa rodando",
        pkg = "ltrace",
        only = { "linux" },
        lab = true,
      },
      {
        bin = { "r2", "radare2" },
        label = "radare2",
        why = "descompilar uma função na hora (leve)",
        pkg = { dnf = "radare2", pacman = "radare2", zypper = "radare2" },
        script = scripts.radare2,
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
        ps = ps_scripts.cfr,
      },
      {
        check = has_gef,
        label = "gef",
        why = "gdb com registradores, pilha e código a cada passo",
        script = scripts.gef,
        only = { "linux" },
        lab = true,
      },
      {
        check = has_ghidra,
        label = "ghidra",
        why = "descompilar o programa inteiro em C (~1 GB, JDK 21, lento)",
        script = scripts.ghidra,
        brew = "cask:ghidra",
        ps = ps_scripts.ghidra,
        optional = true,
      },
      {
        bin = "jadx",
        why = "descompilar apps Android (.apk/.dex); precisa do java",
        script = scripts.jadx,
        brew = "jadx",
        ps = ps_scripts.jadx,
        optional = true,
      },
      {
        bin = { "wasm-decompile", "wasm2wat" },
        label = "wabt",
        why = "descompilar WebAssembly (.wasm)",
        pkg = "wabt",
        brew = "wabt",
        ps = ps_scripts.wabt,
        optional = true,
      },
      {
        bin = "frida",
        why = "interceptar funções de um programa rodando (uso no terminal)",
        script = scripts.frida,
        sh_mac = mac_scripts.frida,
        ps = ps_scripts.frida,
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
          apt = "docker.io docker-compose-v2|docker-compose-plugin|docker-compose",
          dnf = "moby-engine|docker docker-compose|docker-compose-plugin",
          pacman = "docker docker-compose",
          zypper = "docker docker-compose",
        },
        post = 'sudo usermod -aG docker "$USER" && echo ">> Docker sem sudo: saia e entre de novo na sessão"',
        brew = "cask:docker-desktop",
        winget = "Docker.DockerDesktop",
      },
      {
        bin = "kubectl",
        why = "Kubernetes (<leader>kka/kkd/kkx)",
        script = scripts.kubectl,
        brew = "kubernetes-cli",
        winget = "Kubernetes.kubectl",
      },
      {
        bin = "k9s",
        why = "painel do cluster (<leader>kk9)",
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
        why = "painel do Docker (<leader>kdl)",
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
        why = "servidores remotos e túneis (<leader>kr, <leader>kit)",
        pkg = { apt = "openssh-client", dnf = "openssh-clients", pacman = "openssh", zypper = "openssh-clients" },
        brew = "openssh",
        winget = "Microsoft.OpenSSH.Preview",
      },
      { bin = "ufw", why = "firewall local (<leader>kif)", pkg = "ufw", only = { "linux" } },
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
        why = "link temporário na internet para pasta/app (<leader>kie)",
        script = scripts.cloudflared,
        brew = "cloudflared",
        winget = "Cloudflare.cloudflared",
      },
      -- Independência de rede (<leader>ki*): tudo opcional, instala só quem vai usar
      {
        bin = { "wg-quick", "wg" },
        label = "wireguard-tools",
        why = "VPN WireGuard (<leader>kiv)",
        pkg = {
          apt = "wireguard-tools",
          dnf = "wireguard-tools",
          pacman = "wireguard-tools",
          zypper = "wireguard-tools",
        },
        brew = "wireguard-tools",
        only = { "linux", "mac" },
        optional = true,
      },
      {
        bin = "openvpn",
        why = "VPN OpenVPN (<leader>kiv)",
        pkg = "openvpn",
        brew = "openvpn",
        winget = "OpenVPNTechnologies.OpenVPN",
        optional = true,
      },
      {
        bin = "tailscale",
        why = "VPN de malha Tailscale (<leader>kiv)",
        script = "curl -fsSLo tailscale.sh https://tailscale.com/install.sh\nsh tailscale.sh",
        brew = "tailscale",
        winget = "tailscale.tailscale",
        optional = true,
      },
      {
        bin = "tor",
        why = "Tor: saída anônima por SOCKS 9050 (<leader>kio)",
        pkg = "tor",
        brew = "tor",
        only = { "linux", "mac" },
        optional = true,
      },
      {
        bin = "torsocks",
        why = "embrulhar comandos pelo Tor (<leader>kio → w)",
        pkg = "torsocks",
        brew = "torsocks",
        only = { "linux", "mac" },
        optional = true,
      },
      {
        bin = { "proxychains4", "proxychains" },
        label = "proxychains-ng",
        why = "forçar um comando por um proxy (<leader>kip → p)",
        pkg = { apt = "proxychains4", dnf = "proxychains-ng", pacman = "proxychains-ng", zypper = "proxychains-ng" },
        brew = "proxychains-ng",
        only = { "linux", "mac" },
        optional = true,
      },
      {
        bin = "chisel",
        why = "túnel TCP sobre HTTP/S quando SSH é bloqueado (<leader>kic instala sozinho)",
        -- fonte única: o <leader>kic (rede/chisel.lua) roda este mesmo script. O binário só é
        -- trocado com o novo inteiro e funcionando: download que falha não estraga o que já havia
        script = 'set -e; case "$(uname -m)" in x86_64) A=amd64;; aarch64|arm64) A=arm64;; '
          .. '*) echo "arquitetura não suportada"; exit 1;; esac; '
          .. 'V=$(curl -fsSL https://api.github.com/repos/jpillora/chisel/releases/latest | grep -o \'"tag_name": *"[^"]*"\' | head -1 | cut -d\'"\' -f4); V=${V#v}; '
          .. "mkdir -p ~/.local/bin; "
          .. 'N=~/.local/bin/chisel.novo; rm -f "$N" "$N.gz"; '
          .. 'curl -fLo "$N.gz" "https://github.com/jpillora/chisel/releases/download/v${V}/chisel_${V}_linux_${A}.gz"; '
          .. 'gunzip "$N.gz"; chmod +x "$N"; "$N" --version; mv -f "$N" ~/.local/bin/chisel',
        brew = "chisel",
        only = { "linux", "mac" }, -- o módulo (<leader>kic) só instala em Linux/macOS
        optional = true,
      },
      {
        bin = "nmcli",
        label = "NetworkManager",
        why = "hotspot / internet do celular / MAC aleatório (<leader>kih, <leader>kis)",
        pkg = { apt = "network-manager", dnf = "NetworkManager", pacman = "networkmanager", zypper = "NetworkManager" },
        only = { "linux" },
        optional = true,
      },
      {
        check = github_ssh,
        check_later = github_ssh_later,
        label = "GitHub SSH",
        why = "git push por SSH (porta 22)",
        notice = "porta 22 bloqueada nesta rede: use a 443 (:Guias 15-instalacao-e-manutencao)",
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

--- Pastas onde os instaladores (deste arquivo, do sistema ou de outros) põem
--- programas e que muitas vezes NÃO estão no PATH: ~/.local/bin só entra no
--- PATH no próximo login, /usr/sbin não está no PATH de usuário comum no Debian
--- (ufw, ss), o winget põe atalhos em WinGet\Links, o Git traz xxd/file em usr\bin.
--- A mesma lista de lua/custom/base/sistema_operacional.lua (M.extra_bin_dirs), que põe as
--- pastas que existem no PATH do Neovim.
function M.extra_dirs()
  local home = vim.fs.normalize(vim.uv.os_homedir() or "~")
  if IS_WIN then
    local la = vim.fs.normalize(vim.env.LOCALAPPDATA or (home .. "/AppData/Local"))
    local pf = vim.fs.normalize(vim.env.ProgramFiles or "C:/Program Files")
    return {
      la .. "/nvim-tools/bin",
      la .. "/Microsoft/WinGet/Links",
      home .. "/.cargo/bin",
      pf .. "/Git/usr/bin",
      la .. "/Programs/Git/usr/bin",
    }
  end
  return {
    home .. "/.local/bin",
    home .. "/.cargo/bin",
    home .. "/.juliaup/bin",
    home .. "/go/bin",
    "/usr/local/bin",
    "/usr/local/sbin",
    "/usr/sbin",
    "/sbin",
    "/opt/homebrew/bin",
    "/home/linuxbrew/.linuxbrew/bin",
    "/snap/bin",
    -- macOS: fórmulas que o Homebrew instala mas não liga em bin ("keg-only")
    "/opt/homebrew/opt/libpq/bin",
    "/opt/homebrew/opt/mysql-client/bin",
    "/opt/homebrew/opt/rustup/bin",
    "/usr/local/opt/libpq/bin", -- Mac Intel
    "/usr/local/opt/mysql-client/bin",
    "/usr/local/opt/rustup/bin",
  }
end

local function in_dir(dir, bin)
  for _, ext in ipairs(IS_WIN and { ".exe", ".cmd", ".bat", "" } or { "" }) do
    local p = dir .. "/" .. bin .. ext
    if vim.fn.executable(p) == 1 then
      return p
    end
  end
end

--- Onde está `bin`: no PATH, ou numa das pastas de M.extra_dirs()
---@return string? path, boolean? offpath
function M.where(bin)
  if vim.fn.executable(bin) == 1 then
    return vim.fn.exepath(bin), false
  end
  for _, d in ipairs(M.extra_dirs()) do
    local p = in_dir(d, bin)
    if p then
      return p, true
    end
  end
end

--- docker ou podman (o laboratório Linux usa qualquer um)
function M.container_engine()
  for _, b in ipairs({ "docker", "podman" }) do
    if M.where(b) then
      return b
    end
  end
end

---@return string? found o que foi encontrado (nil = falta), string? offpath pasta fora do PATH
function M.found(tool)
  if tool.lab and M.os ~= "linux" then
    local engine = M.container_engine()
    return engine and ("lab:" .. engine) or nil
  end
  if tool.check then
    -- só o 1º valor: uma checagem que termina em gsub devolve também a contagem,
    -- que viraria a "pasta fora do PATH" ("achado em 1")
    return (tool.check())
  end
  local off
  for _, bin in ipairs(type(tool.bin) == "table" and tool.bin or { tool.bin }) do
    local p, offpath = M.where(bin)
    if p and not offpath then
      return bin
    end
    off = off or (p and { bin, vim.fs.dirname(p) })
  end
  if off then
    return off[1], off[2]
  end
end

--- "a|b c" → "a c": a primeira alternativa de cada pacote (para mostrar/copiar)
function M.first(pkg)
  return (pkg:gsub("([^%s|]+)[^%s]*", "%1"))
end

---@param pm? DevManager
---@return string?
function M.pkg_for(tool, pm)
  -- ferramenta só do Linux: no macOS/Windows roda no laboratório (container)
  if tool.lab and M.os ~= "linux" then
    return pm and (pm.name == "brew" and "cask:docker-desktop" or pm.name == "winget" and "Docker.DockerDesktop") or nil
  end
  if pm and pm.name == "brew" then
    if tool.brew == false then
      return nil
    end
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
    -- gerenciador sem nome próprio na tabela (apk, xbps...): tenta o nome do
    -- Debian; o script confere se existe antes e mostra os parecidos se não
    return pm and (p[pm.name] or (pm.name ~= "apt" and not M.pm_known[pm.name] and p.apt)) or nil
  end
  return p
end

-- gerenciadores que as tabelas de pacote cobrem (sem entrada = não tem pacote)
M.pm_known = { apt = true, dnf = true, pacman = true, zypper = true }

--- instalador próprio deste sistema (script bash no Linux/mac, PowerShell no Windows)
function M.script_for(tool)
  if tool.lab and M.os ~= "linux" then
    return nil
  end
  return (M.os == "linux" and tool.script) or (M.os == "mac" and tool.sh_mac) or (M.os == "windows" and tool.ps) or nil
end

--- a ferramenta aparece neste sistema? (as do laboratório aparecem em todos)
function M.visible(tool)
  return not tool.only or vim.tbl_contains(tool.only, M.os) or (tool.lab and true or false)
end

--- `later`: não espera as checagens demoradas (check_later): elas vêm com checking = true
---@param later? boolean
---@return {name:string, items:{tool:DevTool, found:string?, offpath:string?, checking:boolean?}[], missing:DevTool[], optional:DevTool[]}[]
function M.status(later)
  local result = {}
  for _, group in ipairs(M.groups) do
    local g = { name = group.name, items = {}, missing = {}, optional = {} }
    for _, tool in ipairs(group.tools) do
      if not M.visible(tool) then
        goto continue
      end
      local checking = later and tool.check_later ~= nil
      local found, offpath
      if not checking then
        found, offpath = M.found(tool)
      end
      g.items[#g.items + 1] = { tool = tool, found = found, offpath = offpath, checking = checking or nil }
      -- aviso (notice) não entra na lista do que instalar
      if not found and not tool.notice then
        local list = tool.optional and g.optional or g.missing
        list[#list + 1] = tool
      end
      ::continue::
    end
    result[#result + 1] = g
  end
  return result
end

--- passo isolado no bash: se falhar, avisa, anota em FALHAS e o script segue.
--- `( ... ) || echo` desligaria o `set -e` dentro do subshell (o bash ignora
--- o -e em qualquer comando à esquerda de ||): um curl que falha seguia
--- adiante, criava links quebrados em ~/.local/bin e nunca mostrava o erro
local function sh_step(name, body)
  return ("echo; echo '==> %s'\nset +e\n(\nset -e\n%s\n)\n[ $? -eq 0 ] || { echo '!! falhou: %s'; FALHAS=\"$FALHAS %s\"; }\nset -e"):format(
    name,
    body,
    name,
    name
  )
end

--- fim de todo script bash: o que falhou (o resto foi instalado mesmo assim)
local sh_summary = [[echo
if [ -n "$FALHAS" ]; then
  echo "==> terminou, mas falhou:$FALHAS"
  echo "    o resto foi instalado; rode o DevCheck de novo para ver o que ainda falta"
else
  echo '==> pronto'
fi]]

--- "a|b c" → { "a,b", "c" } (alternativas viram vírgula no script)
local function specs(pkg)
  local out = {}
  for token in pkg:gmatch("%S+") do
    out[#out + 1] = (token:gsub("|", ","))
  end
  return out
end

--- Script bash que instala as ferramentas pedidas
---@param tools DevTool[]
---@return string script, string[] manual o que não dá para instalar automaticamente
function M.install_script(tools)
  local pm = M.manager()
  if M.os ~= "linux" then
    return M.install_script_other(tools, pm)
  end
  local wants, seen, posts, steps, manual = {}, {}, {}, {}, {}
  local function want(tool, pkg)
    local list = vim.tbl_filter(function(s)
      local new = not seen[s]
      seen[s] = true
      return new
    end, specs(pkg))
    if #list > 0 then
      wants[#wants + 1] = ("want '%s' %s"):format(label(tool), table.concat(list, " "))
    end
  end
  for _, tool in ipairs(tools) do
    local pkg = M.pkg_for(tool, pm)
    if pkg and pm then
      want(tool, pkg)
      if tool.post then
        posts[#posts + 1] = tool.post
      end
    elseif tool.script then
      steps[#steps + 1] = sh_step(label(tool), tool.script)
      -- bibliotecas do sistema que o instalador próprio precisa (ex.: libaio do sqlplus)
      local needs = tool.needs and pm and M.pkg_for({ pkg = tool.needs }, pm)
      if needs then
        want(tool, needs)
      end
    else
      manual[#manual + 1] = label(tool)
    end
  end
  if #wants == 0 and #steps == 0 then
    return "", manual
  end
  local parts = { "#!/usr/bin/env bash", M.prelude, 'FALHAS=""' }
  if #wants > 0 then
    -- Cada nome é conferido antes (want): o que não existe nesta distro/versão
    -- é avisado com os nomes parecidos e fica de fora, sem derrubar o resto.
    -- Depois tenta tudo num comando só (rápido); se o gerenciador recusar o
    -- lote, um pacote por vez, e segue.
    local block = { M.pm_functions(pm), "echo '==> pacotes do sistema (" .. pm.name .. ")'" }
    if pm.update then
      block[#block + 1] = pm.update .. " || echo '!! não atualizou a lista de pacotes (continuando)'"
    end
    vim.list_extend(block, wants)
    block[#block + 1] = 'if [ -n "$PKGS" ] && ! ' .. pm.install .. " $PKGS; then"
    block[#block + 1] = "  echo; echo '!! a instalação em lote falhou: tentando um pacote por vez'"
    if pm.name == "apt" then
      block[#block + 1] = "  echo '   (se o apt falar de dpkg interrompido: sudo dpkg --configure -a)'"
    end
    block[#block + 1] = ('  for p in $PKGS; do %s "$p" || { echo "!! falhou: pacote $p"; FALHAS="$FALHAS $p"; }; done'):format(
      pm.install
    )
    block[#block + 1] = "fi"
    parts[#parts + 1] = table.concat(block, "\n")
  end
  vim.list_extend(parts, steps)
  vim.list_extend(parts, posts)
  parts[#parts + 1] = sh_summary
  return table.concat(parts, "\n\n") .. "\n", manual
end

--- como instalar um opcional que só tem instalador próprio (Linux)
M.optional_hint = "opcional · no terminal: nvim -l ~/.config/nvim/lua/custom/manutencao/devcheck.lua --opcionais"

--- como instalar à mão (texto) quando não há pacote neste sistema
function M.manual_for(tool)
  return tool.manual and tool.manual[M.os] or nil
end

--- já instalado, mas ainda não vale (ex.: grupo novo antes de sair e entrar na sessão)
function M.pending_for(tool)
  return tool.pending and M.os == "linux" and tool.pending() or nil
end

--- macOS (Homebrew + instaladores bash) e Windows (winget + instaladores PowerShell).
--- Cada ferramenta é um passo isolado: o que falha é avisado no fim e não para o resto.
function M.install_script_other(tools, pm)
  local manual, formulas, casks, ids, steps, seen = {}, {}, {}, {}, {}, {}
  for _, tool in ipairs(tools) do
    local pkg = M.pkg_for(tool, pm)
    local script = M.script_for(tool)
    if pkg and pm and not seen[pkg] then
      seen[pkg] = true
      if pm.name == "winget" then
        ids[#ids + 1] = { label(tool), pkg }
      elseif pkg:match("^cask:") then
        casks[#casks + 1] = { label(tool), pkg:sub(6) }
      else
        formulas[#formulas + 1] = { label(tool), pkg }
      end
    end
    if script and not seen[script] then
      seen[script] = true
      steps[#steps + 1] = { label(tool), script }
    end
    if not (pkg and pm) and not script then
      manual[#manual + 1] = label(tool) .. (M.manual_for(tool) and (" — " .. M.manual_for(tool)) or "")
    end
  end
  if not pm and #steps == 0 then
    return "", vim.list_extend({ "gerenciador de pacotes: " .. M.manager_hint[M.os] }, manual)
  elseif not pm then
    table.insert(manual, 1, "gerenciador de pacotes: " .. M.manager_hint[M.os])
  elseif #ids + #formulas + #casks + #steps == 0 then
    return "", manual
  end

  if M.os == "windows" then
    local lines = { "# DevCheck — instalação no Windows", M.prelude_win }
    for _, it in ipairs(ids) do
      local alts = vim.tbl_map(function(id)
        return "'" .. id .. "'"
      end, vim.split(it[2], "|", { plain = true }))
      lines[#lines + 1] = ("Install-Winget '%s' @(%s)"):format(it[1], table.concat(alts, ", "))
    end
    -- o que o winget acabou de instalar (python, git, java, php) já vale nos instaladores
    lines[#lines + 1] = "Update-Path; Add-UserPath $B"
    for _, it in ipairs(steps) do
      lines[#lines + 1] = ("Step '%s' {\n%s\n}"):format(it[1], it[2])
    end
    lines[#lines + 1] = [[Write-Host ''
if ($Falhas.Count) { Write-Host "==> terminou, mas falhou: $($Falhas -join ', ')" -ForegroundColor Yellow; Write-Host '    o resto foi instalado; rode o DevCheck de novo para ver o que ainda falta' }
else { Write-Host '==> pronto' }
Write-Host '    (terminais abertos antes não veem o PATH novo: abra outro)']]
    return (table.concat(lines, "\n"):gsub("\r?\n", "\r\n")) .. "\r\n", manual
  end

  local function specs_of(list)
    return table.concat(
      vim.tbl_map(function(it)
        return (it[2]:gsub("|", ","))
      end, list),
      " "
    )
  end
  local lines = {
    "#!/usr/bin/env bash",
    M.prelude_mac,
    [[FALHAS=""; FORM=""; CASK=""; FSPECS=""; CSPECS=""
formula() { for s in "$@"; do FORM="$FORM ${s%%,*}"; FSPECS="$FSPECS $s"; done; }
cask() { for s in "$@"; do CASK="$CASK ${s%%,*}"; CSPECS="$CSPECS $s"; done; }
# um por vez, tentando os nomes alternativos (python@3.12,python@3.13...): um ruim não derruba os outros
one_by_one() {
  local kind=$1 s p ok; shift
  for s in "$@"; do
    ok=""
    for p in ${s//,/ }; do if brew install "$kind" "$p"; then ok=1; break; fi; done
    [ -n "$ok" ] || { echo "!! falhou: ${s//,/ / }"; FALHAS="$FALHAS ${s%%,*}"; }
  done
}]],
  }
  if pm then
    lines[#lines + 1] = "brew update || echo '!! brew update falhou (continuando)'"
    for _, it in ipairs(formulas) do
      lines[#lines + 1] = ("formula %s  # %s"):format(specs_of({ it }), it[1])
    end
    for _, it in ipairs(casks) do
      lines[#lines + 1] = ("cask %s  # %s"):format(specs_of({ it }), it[1])
    end
    lines[#lines + 1] = [[if [ -n "$FORM" ] && ! brew install --formula $FORM; then
  echo; echo '!! a instalação em lote falhou: um por vez (com os nomes alternativos)'
  one_by_one --formula $FSPECS
fi
if [ -n "$CASK" ] && ! brew install --cask $CASK; then
  echo; echo '!! a instalação em lote falhou: um por vez'
  one_by_one --cask $CSPECS
fi]]
  end
  for _, it in ipairs(steps) do
    lines[#lines + 1] = sh_step(it[1], it[2])
  end
  lines[#lines + 1] = sh_summary
  return table.concat(lines, "\n") .. "\n", manual
end

--- Como conseguir a ferramenta que falta (texto curto, igual na janela e no terminal)
---@param pm? DevManager
---@param short? boolean terminal: "pacote: x" em vez do comando inteiro
function M.how(tool, pm, short)
  local pkg = M.pkg_for(tool, pm)
  if tool.notice then
    return tool.notice
  elseif M.pending_for(tool) then
    return M.pending_for(tool)
  elseif tool.lab and M.os ~= "linux" then
    return "só existe no Linux: roda no laboratório Linux (<leader>B), que precisa do Docker"
  elseif pkg and pm then
    return short and ("pacote: " .. pkg:gsub("^cask:", ""))
      or (pm.install .. " " .. M.first(pkg):gsub("^cask:", "--cask "))
  elseif M.script_for(tool) then
    local where = M.os == "windows" and "%LOCALAPPDATA%\\nvim-tools"
      or (M.os == "mac" and "pasta do Homebrew" or "~/.local/bin")
    return tool.optional and M.optional_hint or ("instalador em " .. where .. (short and "" or " (tecla i)"))
  end
  return M.manual_for(tool) or (not pm and M.manager_hint[M.os]) or "instale manualmente"
end

--- aviso para o que foi achado numa pasta fora do PATH
function M.offpath_hint(dir)
  return ("achado em %s, que não está no PATH do terminal: acrescente-a ao PATH (o Neovim já acrescenta)"):format(
    vim.fn.fnamemodify(dir, ":~")
  )
end

--- Depois de instalar: o PATH desta sessão passa a ver o que acabou de entrar
--- (Windows: o PATH novo do registro; todos: as pastas de M.extra_dirs())
function M.refresh_path(registry)
  local sep = IS_WIN and ";" or ":"
  -- no Windows o PATH não diferencia maiúsculas
  local function key(d)
    d = vim.fs.normalize(d)
    return IS_WIN and d:lower() or d
  end
  local have = {}
  for d in (vim.env.PATH or ""):gmatch("[^" .. sep .. "]+") do
    have[key(d)] = true
  end
  local function add(d)
    if d ~= "" and not have[key(d)] then
      have[key(d)] = true
      vim.env.PATH = (vim.env.PATH or "") .. sep .. d
    end
  end
  if IS_WIN then
    -- SOMA o PATH do registro (onde o winget e os instaladores escrevem) ao desta
    -- sessão; trocar perderia o que a sessão já tinha (ex.: a pasta do win32yank)
    local out = registry
      or vim.fn.system({
        "powershell.exe",
        "-NoProfile",
        "-Command",
        "[Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')",
      })
    if registry or vim.v.shell_error == 0 then
      for d in vim.trim(out):gmatch("[^;]+") do
        add(d)
      end
    end
  end
  for _, d in ipairs(M.extra_dirs()) do
    if vim.uv.fs_stat(d) then
      add(d)
    end
  end
end

---------------------------------------------------------------
-- Janela dentro do Neovim (:DevCheck)
---------------------------------------------------------------
--- status → linhas da janela, comando de cada linha, o que falta instalar
---@return string[] lines, table<integer,string> line_cmd, DevTool[] all_missing
function M.window_lines(status, pm)
  local lines, cmds, all_missing = {}, {}, {}
  local ok_count, total = 0, 0
  for _, g in ipairs(status) do
    lines[#lines + 1] = "## " .. g.name
    for _, it in ipairs(g.items) do
      local optional = it.tool.optional and not it.found
      total = total + (optional and 0 or 1)
      if it.found then
        ok_count = ok_count + 1
        lines[#lines + 1] = ("  %s %-12s %s"):format(it.offpath and "!" or "✓", it.found, it.tool.why)
        if it.offpath then
          lines[#lines + 1] = "      " .. M.offpath_hint(it.offpath)
        end
      elseif it.checking then
        lines[#lines + 1] = ("  … %-12s %s"):format(label(it.tool), it.tool.why)
        lines[#lines + 1] = "      verificando"
      else
        if not optional and not it.tool.notice then
          all_missing[#all_missing + 1] = it.tool
        end
        local pkg = M.pkg_for(it.tool, pm)
        local how = M.how(it.tool, pm)
        lines[#lines + 1] = ("  %s %-12s %s"):format(optional and "○" or "✗", label(it.tool), it.tool.why)
        lines[#lines + 1] = (it.tool.notice and "      " or "      $ ") .. how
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
    "  ○ = opcional (pesado ou de uso raro): não entra no “instalar o que falta” · ! = instalado fora do PATH",
    "",
  }
  local offset = #header
  vim.list_extend(header, lines)
  local line_cmd = {}
  for l, c in pairs(cmds) do
    line_cmd[l + offset] = c
  end
  return header, line_cmd, all_missing
end

function M.open()
  local pm = M.manager()
  local status = M.status(true)
  local text, line_cmd, all_missing = M.window_lines(status, pm)

  local function copy(cmd)
    if cmd and cmd ~= "" then
      vim.fn.setreg("+", cmd)
      vim.notify("Copiado para o clipboard", vim.log.levels.INFO, { title = "DevCheck" })
    end
  end

  local win
  win = Snacks.win({
    text = text,
    title = " DevCheck ",
    title_pos = "center",
    border = "rounded",
    width = 0.8,
    height = math.min(#text + 1, math.floor(vim.o.lines * 0.85)),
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

  -- o que demora (porta bloqueada: 3 s) chega depois, sem travar o editor
  for _, g in ipairs(status) do
    for _, it in ipairs(g.items) do
      if it.checking then
        it.tool.check_later(vim.schedule_wrap(function(found)
          it.checking, it.found = nil, found
          local buf = win.buf
          if not (buf and vim.api.nvim_buf_is_valid(buf)) then
            return -- a janela já foi fechada
          end
          text, line_cmd, all_missing = M.window_lines(status, pm)
          vim.bo[buf].modifiable = true
          vim.api.nvim_buf_set_lines(buf, 0, -1, false, text)
          vim.bo[buf].modifiable = false
          vim.bo[buf].modified = false
        end))
      end
    end
  end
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
        print(("  %s %-13s %s"):format(it.offpath and c("33", "!") or c("32", "✓"), it.found, c("2", it.tool.why)))
        if it.offpath then
          print("      " .. c("33", M.offpath_hint(it.offpath)))
        end
      elseif optional then
        print(("  %s %-13s %s %s"):format(c("2", "○"), label(it.tool), it.tool.why, c("2", "(opcional)")))
      else
        print(
          ("  %s %-13s %s %s"):format(
            c("31", "✗"),
            label(it.tool),
            it.tool.why,
            c("33", "(" .. M.how(it.tool, pm, true) .. ")")
          )
        )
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

--- mostra o script, pergunta e roda; depois confere de novo
function M.run_install(chosen, pm, flags)
  if #chosen == 0 then
    return
  end
  local script, manual = M.install_script(chosen)
  if #manual > 0 then
    print(c("33", "\nSem instalador automático (instale manualmente): " .. table.concat(manual, ", ")))
  end
  if script == "" then
    return
  end
  print(
    c(
      "2",
      IS_WIN and "\nVai executar (o winget pode pedir confirmação do administrador):"
        or (IS_MAC and "\nVai executar (Homebrew):" or "\nVai executar (pacotes pedem a senha do sudo):")
    )
  )
  local shown = script
  for _, p in ipairs({ M.prelude, M.prelude_mac, (M.prelude_win:gsub("\r?\n", "\r\n")) }) do
    shown = shown:gsub(vim.pesc(p), "[prelúdio]\n")
  end
  print(c("2", shown))
  if flags["--yes"] or ask("Executar? [S/n]", "s") == "s" then
    run_script(script)
    M.refresh_path()
    print(c("1", "\nDepois da instalação:"))
    print_status(M.status(), pm)
  end
end

function M.cli(args)
  local flags, only = {}, nil
  for i, a in ipairs(args or {}) do
    flags[a] = true
    if a == "--so" and args[i + 1] then
      only = {}
      for name in args[i + 1]:gmatch("[^,%s]+") do
        only[name] = true
      end
    end
  end
  local pm = M.manager()
  print(c("1", "DevCheck — dependências da config do Neovim"))
  local status = M.status()
  print_status(status, pm)
  if flags["--list"] then
    return
  end

  -- --so a,b: só estas (pelo nome da lista), faltando ou não estando opcionais de fora
  if only then
    local chosen, unknown = {}, vim.deepcopy(only)
    for _, g in ipairs(status) do
      for _, it in ipairs(g.items) do
        if only[label(it.tool)] then
          unknown[label(it.tool)] = nil
          if not it.found then
            chosen[#chosen + 1] = it.tool
          end
        end
      end
    end
    if next(unknown) then
      print(c("33", "\nNão estão na lista deste sistema: " .. table.concat(vim.tbl_keys(unknown), ", ")))
    end
    return M.run_install(chosen, pm, flags)
  end

  -- escolher o que instalar
  local chosen = {}
  local any, notices = false, false
  for _, g in ipairs(status) do
    any = any or #g.missing > 0
    for _, it in ipairs(g.items) do
      notices = notices or (it.tool.notice ~= nil and not it.found)
    end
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
    print(c("32", "\nTudo instalado!" .. (notices and " (o ✗ acima é só um aviso)" or "")))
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

  M.run_install(chosen, pm, flags)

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
