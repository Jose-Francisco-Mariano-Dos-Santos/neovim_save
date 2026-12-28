------------------------------------------------------------------
-- PUBLICAR · ORACLE CLOUD (Free Tier): criar VPS e abrir portas na
-- Security List — pelo oci CLI quando configurado; senão, passo a passo.
------------------------------------------------------------------
local M = {}
local O = require("custom.base.sistema_operacional") -- Linux / macOS / Windows
local ui = require("custom.base.avisos_e_perguntas")
local ask_yes, input, select = ui.ask_yes, ui.input, ui.select
local Dados = require("custom.servidores.dados_salvos")
local Exec = require("custom.servidores.executar_com_previa")
local Comum = require("custom.servidores.publicar.dados_de_publicacao")
local notify = require("custom.base.avisos_e_perguntas").notifier("Deploy")

-- 4) ORACLE CLOUD (oci CLI quando configurado; senão, passo a passo no painel)
---------------------------------------------------------------
local function oci_config_file()
  return vim.env.OCI_CLI_CONFIG_FILE or vim.fn.expand("~/.oci/config")
end

local function oci_tenancy()
  local f = io.open(oci_config_file(), "r")
  if not f then
    return nil
  end
  local profile, tenancy = nil, nil
  for line in f:lines() do
    local p = line:match("^%[(.-)%]")
    if p then
      profile = p
    elseif profile == "DEFAULT" then
      tenancy = tenancy or line:match("^%s*tenancy%s*=%s*(%S+)")
    end
  end
  f:close()
  return tenancy
end

local explain_cli = {
  "# Oracle Cloud pelo terminal (opcional)",
  "",
  "Com o **oci CLI** configurado, o Neovim cria a VPS e abre portas sozinho",
  "(sempre mostrando o comando antes). Sem ele, siga o passo a passo do painel.",
  "",
  "## Instalar",
  "- `:DevCheck` → *Servidores e rede* → **oci** (instala pelo gerenciador do seu sistema), ou:",
  '  - Linux: `bash -c "$(curl -L https://raw.githubusercontent.com/oracle/oci-cli/master/scripts/install/install.sh)" -- --accept-all-defaults`',
  "  - macOS: `brew install oci-cli`",
  "  - Windows: `winget install -e --id Oracle.OCI-CLI`",
  "",
  "## Configurar (uma vez)",
  "1. Rode `oci setup config` num terminal.",
  "2. Ele pede o **OCID do usuário** e o **OCID da tenancy**:",
  "   painel → ícone de perfil (canto superior direito) → *My profile* (usuário)",
  "   e *Tenancy: <nome>* (tenancy). Copie os OCIDs.",
  "3. Região: a da sua conta (ex: `sa-saopaulo-1`, `sa-vinhedo-1`).",
  "4. Deixe ele gerar a chave de API. No fim ele mostra o caminho do `.pem` público.",
  "5. Painel → *My profile* → **API keys → Add API key → Paste public key**",
  "   e cole o conteúdo de `~/.oci/oci_api_key_public.pem`.",
  "6. Teste: `oci iam region list`.",
}

local explain_panel_vm = {
  "# Criar a VPS pelo painel da Oracle (Always Free)",
  "",
  "1. https://cloud.oracle.com → menu ☰ → **Compute → Instances → Create instance**.",
  "2. **Image**: *Canonical Ubuntu 24.04* (usuário padrão: `ubuntu`).",
  "3. **Shape**: *Ampere* → **VM.Standard.A1.Flex** (ARM; grátis até 4 OCPUs e 24 GB",
  "   no total) — ou *AMD* → **VM.Standard.E2.1.Micro** (1 GB).",
  "4. **Networking**: *Create new virtual cloud network* + *public subnet*,",
  "   e marque **Assign a public IPv4 address**.",
  "5. **Add SSH keys** → *Paste public keys* → cole a sua chave pública:",
  "   `%s`",
  "6. **Create**. Quando ficar *Running*, copie o **Public IP address**.",
  "7. No Neovim: `<leader>kr` → **+ Adicionar servidor** (host = IP, usuário `ubuntu`,",
  "   chave = a privada correspondente) → menu do servidor → **Preparar servidor**.",
  "",
  "> *Out of capacity* no A1: tente outro Availability Domain, menos OCPUs, ou mais tarde.",
}

local explain_panel_ports = {
  "# Abrir portas na Oracle Cloud (Security List)",
  "",
  "A Oracle tem um firewall **fora** da VPS. Mesmo com o firewall do servidor",
  "liberado, as portas precisam ser abertas também aqui:",
  "",
  "1. Painel → ☰ → **Networking → Virtual cloud networks** → sua VCN.",
  "2. **Subnets** → a subnet pública da VPS → **Security Lists** → *Default Security List*.",
  "3. **Add Ingress Rules** — uma regra para cada porta (%s):",
  "   - Source CIDR: `0.0.0.0/0`",
  "   - IP Protocol: `TCP`",
  "   - Destination Port Range: a porta (ex: `80`)",
  "4. **Add Ingress Rules** para salvar e repita para as outras portas.",
}

--- Verifica o oci CLI → cb(ok, tenancy|motivo)
function M.oci_status(cb)
  if vim.fn.executable("oci") == 0 then
    return cb(false, "cli")
  end
  local tenancy = oci_tenancy()
  if not tenancy then
    return cb(false, "config")
  end
  vim.system(
    { "oci", "iam", "availability-domain", "list", "--compartment-id", tenancy, "--output", "json" },
    { text = true },
    vim.schedule_wrap(function(res)
      if res.code ~= 0 then
        return cb(false, "auth", res.stderr)
      end
      local ok, data = pcall(vim.json.decode, res.stdout)
      local ads = {}
      for _, ad in ipairs(ok and data.data or {}) do
        ads[#ads + 1] = ad.name
      end
      cb(true, tenancy, ads)
    end)
  )
end

local function oci_json(args, cb)
  local cmd = vim.list_extend({ "oci" }, args)
  vim.list_extend(cmd, { "--output", "json" })
  vim.system(
    cmd,
    { text = true },
    vim.schedule_wrap(function(res)
      if res.code ~= 0 then
        return cb(nil, res.stderr ~= "" and res.stderr or res.stdout)
      end
      local ok, data = pcall(vim.json.decode, res.stdout ~= "" and res.stdout or "{}")
      cb(ok and data or nil, not ok and "resposta inválida do oci" or nil)
    end)
  )
end

local function pubkeys()
  local keys = {}
  for _, f in ipairs(vim.fn.glob("~/.ssh/*.pub", false, true)) do
    keys[#keys + 1] = f
  end
  return keys
end

--- nome para uma VPS nova → ok, motivo
function M.check_vps_name(name)
  if vim.trim(name) == "" then
    return false, "Nome vazio: dê um apelido para a VPS (ex: vps-oracle)"
  elseif Dados.server_by_name(name) then
    return false, "Já existe um servidor chamado " .. name .. ": escolha outro nome"
  end
  return true
end

--- Assistente: criar VPS na Oracle (CLI) ou explicar o painel
function M.oci_create()
  M.oci_status(function(ok, tenancy, ads)
    local keys = pubkeys()
    if not ok then
      local lines = vim.deepcopy(explain_panel_vm)
      lines[#lines + 1] = ""
      lines[#lines + 1] = "---"
      lines[#lines + 1] = ""
      vim.list_extend(lines, explain_cli)
      if tenancy == "auth" then
        table.insert(
          lines,
          1,
          "> oci CLI encontrado, mas a autenticação falhou: " .. vim.split(tostring(ads or ""), "\n")[1]
        )
        table.insert(lines, 2, "")
      end
      for i, l in ipairs(lines) do
        lines[i] = l:gsub("%%s", keys[1] or "~/.ssh/id_ed25519.pub (crie com: ssh-keygen -t ed25519)")
      end
      return Exec.explain("Criar VPS na Oracle", lines)
    end
    if #keys == 0 then
      return ask_yes("Nenhuma chave SSH encontrada. Criar uma agora (ssh-keygen -t ed25519)?", function()
        Exec.terminal({ "ssh-keygen", "-t", "ed25519" }, "ssh-keygen", function(code)
          if code == 0 then
            M.oci_create()
          end
        end)
      end)
    end
    -- com dois servidores de mesmo nome, abrir portas e publicar iriam para o mais antigo
    local suggestion, n = "vps-oracle", 1
    while Dados.server_by_name(suggestion) do
      n = n + 1
      suggestion = "vps-oracle-" .. n
    end
    ui.input_valid("Nome da VPS: ", suggestion, M.check_vps_name, function(name)
      select(
        {
          { "VM.Standard.A1.Flex", "Ampere ARM — grátis até 4 núcleos / 24 GB (recomendado)", arm = true },
          { "VM.Standard.E2.1.Micro", "AMD x86 — 1 núcleo / 1 GB" },
        },
        "Shape (Always Free)",
        function(x)
          return x[2]
        end,
        function(shape)
          local function after_shape(ocpus, mem)
            select(
              {
                { "Canonical Ubuntu", "24.04", "Ubuntu 24.04 (usuário ubuntu)", "ubuntu" },
                { "Canonical Ubuntu", "22.04", "Ubuntu 22.04 (usuário ubuntu)", "ubuntu" },
                { "Oracle Linux", "9", "Oracle Linux 9 (usuário opc)", "opc" },
              },
              "Sistema",
              function(x)
                return x[3]
              end,
              function(os)
                notify("Buscando imagem e rede na Oracle...")
                oci_json({ "network", "subnet", "list", "--compartment-id", tenancy, "--all" }, function(subs, err)
                  if not subs then
                    return notify("oci: " .. tostring(err), vim.log.levels.ERROR)
                  end
                  local public = vim.tbl_filter(function(s)
                    return s["prohibit-public-ip-on-vnic"] == false and s["lifecycle-state"] == "AVAILABLE"
                  end, subs.data or {})
                  if #public == 0 then
                    return Exec.explain("Falta uma rede pública", {
                      "# Nenhuma subnet pública encontrada",
                      "",
                      "Crie a rede uma vez pelo painel (é grátis):",
                      "",
                      "1. ☰ → **Networking → Virtual cloud networks → Start VCN Wizard**.",
                      "2. **Create VCN with Internet Connectivity** → dê um nome → *Next* → *Create*.",
                      "3. Volte aqui e rode o assistente de novo.",
                    })
                  end
                  oci_json({
                    "compute",
                    "image",
                    "list",
                    "--compartment-id",
                    tenancy,
                    "--operating-system",
                    os[1],
                    "--operating-system-version",
                    os[2],
                    "--shape",
                    shape[1],
                    "--sort-by",
                    "TIMECREATED",
                    "--sort-order",
                    "DESC",
                    "--limit",
                    "1",
                  }, function(imgs, err2)
                    local image = imgs and imgs.data and imgs.data[1]
                    if not image then
                      return notify(
                        "Imagem não encontrada para " .. os[3] .. " / " .. shape[1] .. ": " .. tostring(err2),
                        vim.log.levels.ERROR
                      )
                    end
                    local function launch(subnet, ad, key)
                      local cmd = {
                        "oci compute instance launch",
                        "  --compartment-id " .. tenancy,
                        "  --availability-domain " .. O.quote(ad),
                        "  --display-name " .. O.quote(name),
                        "  --shape " .. shape[1],
                      }
                      if shape.arm then
                        cmd[#cmd + 1] = "  --shape-config "
                          .. O.quote(vim.json.encode({ ocpus = ocpus, memoryInGBs = mem }))
                      end
                      vim.list_extend(cmd, {
                        "  --image-id " .. image.id,
                        "  --subnet-id " .. subnet.id,
                        "  --assign-public-ip true",
                        "  --ssh-authorized-keys-file " .. O.quote(key),
                        "  --wait-for-state RUNNING --output json",
                      })
                      Exec.preview({
                        title = "Criar VPS " .. name,
                        script = O.join_lines(cmd),
                        note = {
                          ("%s · %s · %s"):format(shape[1], os[3], image["display-name"] or ""),
                          "Subnet: " .. (subnet["display-name"] or subnet.id) .. " · AD: " .. ad,
                          "Espera a VPS ficar RUNNING (1 a 3 minutos) e salva o servidor na lista.",
                        },
                        run = function(text)
                          notify("Criando " .. name .. " na Oracle (1 a 3 minutos)...")
                          vim.system(
                            O.shell(O.one_line(text)),
                            { text = true },
                            vim.schedule_wrap(function(res)
                              if res.code ~= 0 then
                                local msg = res.stderr or ""
                                if msg:find("Out of host capacity") or msg:find("OutOfCapacity") then
                                  msg = "Sem capacidade neste Availability Domain (comum no A1 grátis): tente outro AD, menos OCPUs, ou mais tarde.\n"
                                    .. msg
                                end
                                return notify(msg, vim.log.levels.ERROR)
                              end
                              local okj, out = pcall(vim.json.decode, res.stdout)
                              local id = okj and out.data and out.data.id
                              oci_json({ "compute", "instance", "list-vnics", "--instance-id", id }, function(vnics)
                                local ip = vnics and vnics.data and vnics.data[1] and vnics.data[1]["public-ip"]
                                if not ip then
                                  return notify(
                                    "VPS criada, mas sem IP público ainda: veja no painel",
                                    vim.log.levels.WARN
                                  )
                                end
                                local data = Dados.load()
                                data.servers[#data.servers + 1] = {
                                  name = name,
                                  host = ip,
                                  user = os[4],
                                  port = 22,
                                  key = key:gsub("%.pub$", ""),
                                  oci = { instance = id, subnet = subnet.id },
                                }
                                Dados.save(data)
                                notify(
                                  ("VPS %s pronta: %s (usuário %s). O SSH pode levar ~1 min para aceitar conexões."):format(
                                    name,
                                    ip,
                                    os[4]
                                  )
                                )
                                ask_yes("Abrir as portas 80/443 na Security List agora?", function()
                                  M.oci_ports(Dados.server_by_name(name), { 80, 443 })
                                end)
                              end)
                            end)
                          )
                        end,
                      })
                    end
                    local function pick_key(subnet, ad)
                      if #keys == 1 then
                        return launch(subnet, ad, keys[1])
                      end
                      select(keys, "Chave SSH pública", function(k)
                        return vim.fn.fnamemodify(k, ":~")
                      end, function(k)
                        launch(subnet, ad, k)
                      end)
                    end
                    local function pick_ad(subnet)
                      if #ads <= 1 then
                        return pick_key(subnet, ads[1])
                      end
                      select(ads, "Availability Domain (se der 'sem capacidade', tente outro)", nil, function(ad)
                        pick_key(subnet, ad)
                      end)
                    end
                    if #public == 1 then
                      return pick_ad(public[1])
                    end
                    select(public, "Subnet pública", function(s)
                      return (s["display-name"] or "?") .. " " .. (s["cidr-block"] or "")
                    end, pick_ad)
                  end)
                end)
              end
            )
          end
          if shape.arm then
            input("OCPUs (1 a 4): ", "4", function(o)
              input("Memória em GB (até 24): ", tostring(math.min(24, (tonumber(o) or 4) * 6)), function(m)
                after_shape(tonumber(o) or 4, tonumber(m) or 24)
              end)
            end)
          else
            after_shape()
          end
        end
      )
    end)
  end)
end

--- converte chaves kebab-case (saída do oci) em camelCase (entrada do oci)
local function camel(v)
  if type(v) ~= "table" then
    return v
  end
  local out = {}
  for k, x in pairs(v) do
    local key = type(k) == "string" and k:gsub("%-(%l)", string.upper) or k
    out[key] = camel(x)
  end
  return out
end

--- Abre portas TCP na Security List da subnet da VPS (CLI) ou explica o painel
function M.oci_ports(server, ports)
  Comum.with_server(server, function(srv)
    local function with_ports(cb)
      if ports then
        return cb(ports)
      end
      input("Portas TCP para abrir (ex: 80,443): ", "80,443", function(v)
        local list = {}
        for p in v:gmatch("%d+") do
          list[#list + 1] = tonumber(p)
        end
        cb(list)
      end)
    end
    with_ports(function(list)
      M.oci_status(function(ok, tenancy)
        if not ok then
          local lines = vim.tbl_map(function(l)
            return (l:gsub("%%s", table.concat(list, ", ")))
          end, explain_panel_ports)
          vim.list_extend(lines, { "", "---", "" })
          vim.list_extend(lines, explain_cli)
          return Exec.explain("Portas na Oracle", lines)
        end
        local function with_subnet(cb)
          if srv.oci and srv.oci.subnet then
            return cb(srv.oci.subnet)
          end
          oci_json({ "network", "subnet", "list", "--compartment-id", tenancy, "--all" }, function(subs, err)
            if not subs then
              return notify("oci: " .. tostring(err), vim.log.levels.ERROR)
            end
            select(subs.data or {}, "Subnet da VPS " .. srv.name, function(s)
              return (s["display-name"] or "?") .. " " .. (s["cidr-block"] or "")
            end, function(s)
              cb(s.id)
            end)
          end)
        end
        with_subnet(function(subnet_id)
          oci_json({ "network", "subnet", "get", "--subnet-id", subnet_id }, function(sub, err)
            local sl = sub and sub.data and sub.data["security-list-ids"] and sub.data["security-list-ids"][1]
            if not sl then
              return notify("Security List não encontrada: " .. tostring(err), vim.log.levels.ERROR)
            end
            oci_json({ "network", "security-list", "get", "--security-list-id", sl }, function(res, err2)
              if not res then
                return notify("oci: " .. tostring(err2), vim.log.levels.ERROR)
              end
              local rules = camel(res.data["ingress-security-rules"] or {})
              local added = {}
              for _, p in ipairs(list) do
                local exists = false
                for _, r in ipairs(rules) do
                  local range = r.tcpOptions and r.tcpOptions.destinationPortRange
                  if r.protocol == "6" and r.source == "0.0.0.0/0" and range and range.min <= p and range.max >= p then
                    exists = true
                  end
                end
                if not exists then
                  rules[#rules + 1] = {
                    source = "0.0.0.0/0",
                    protocol = "6",
                    isStateless = false,
                    description = "aberta pelo Neovim",
                    tcpOptions = { destinationPortRange = { min = p, max = p } },
                  }
                  added[#added + 1] = p
                end
              end
              if #added == 0 then
                return notify("Portas " .. table.concat(list, ", ") .. " já estão abertas na Security List")
              end
              local file = vim.fn.tempname() .. ".json"
              vim.fn.writefile({ vim.json.encode(rules) }, file)
              Exec.preview({
                title = "Security List · " .. srv.name,
                script = O.join_lines({
                  "oci network security-list update --security-list-id " .. sl,
                  "  --ingress-security-rules " .. O.quote("file://" .. file) .. " --force",
                }),
                note = {
                  "Adiciona TCP " .. table.concat(added, ", ") .. " de 0.0.0.0/0 (mantém as regras atuais).",
                  "Regras novas em: " .. file,
                },
                run = function(text)
                  vim.system(
                    O.shell(O.one_line(text)),
                    { text = true },
                    vim.schedule_wrap(function(r)
                      os.remove(file)
                      notify(
                        r.code == 0 and ("Security List: portas %s abertas"):format(table.concat(added, ", "))
                          or ("oci: " .. (r.stderr or "")),
                        r.code == 0 and vim.log.levels.INFO or vim.log.levels.ERROR
                      )
                    end)
                  )
                end,
              })
            end)
          end)
        end)
      end)
    end)
  end)
end

-- para testes

return M
