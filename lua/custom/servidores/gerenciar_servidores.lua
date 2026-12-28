------------------------------------------------------------------
-- SERVIDORES · REMOTOS: cadastrar, escolher e remover servidores, o menu de
-- cada servidor e "executar comando" com histórico.
------------------------------------------------------------------
local M = {}
local api, uv = vim.api, vim.uv
local O = require("custom.base.sistema_operacional") -- diferenças entre Linux, macOS e Windows
local Dados = require("custom.servidores.dados_salvos")
local Lista = require("custom.base.janela_de_lista")
local Monitor = require("custom.servidores.monitor")
local Rede = require("custom.servidores.portas_e_rede_local")
local Servicos = require("custom.servidores.servicos")
local Ssh = require("custom.servidores.ssh")
local Tuneis = require("custom.servidores.tuneis_ssh")
local ui = require("custom.base.avisos_e_perguntas")
local notify = ui.notifier("Servidores")
---------------------------------------------------------------
-- Servidores remotos
---------------------------------------------------------------
local function where(server)
  return server and (" · " .. server.name) or " · local"
end

-- Linux, macOS e BSD. Vai pelo `sh`: o shell de login de lá pode ser outro (fish, csh)
M.status_script = "sh -c '"
  .. table.concat({
    'echo "== $(hostname) · $(uptime -p 2>/dev/null || uptime)"',
    'echo; echo "== CARGA"; cat /proc/loadavg 2>/dev/null || sysctl -n vm.loadavg; echo "núcleos: $(nproc 2>/dev/null || sysctl -n hw.ncpu)"',
    'echo; echo "== MEMÓRIA"; free -h 2>/dev/null || free 2>/dev/null || { echo "total: $(( $(sysctl -n hw.memsize 2>/dev/null || sysctl -n hw.physmem) / 1048576 )) MB"; vm_stat 2>/dev/null; }',
    'echo; echo "== DISCO"; df -h -x tmpfs -x devtmpfs -x squashfs 2>/dev/null || df -h',
    'echo; echo "== REDE"; ip -br addr 2>/dev/null || ifconfig 2>/dev/null | grep -E "^[a-z]|inet "',
    'echo; echo "== MAIS CPU"; ps -eo pid,user,%cpu,%mem,comm --sort=-%cpu 2>/dev/null | head -6 | grep . || ps -Ao pid,user,%cpu,%mem,comm -r 2>/dev/null | head -6 | grep . || ps | head -6',
  }, "; ")
  .. "'"

-- servidor Windows com OpenSSH: não tem sh (o cmd e o PowerShell dizem isso em inglês ou português)
local function no_sh(err)
  return err:find("not recognized", 1, true) or err:find("reconhecid", 1, true)
end

local status_windows = 'powershell -NoProfile -Command "hostname; '
  .. "Get-CimInstance Win32_OperatingSystem | Format-List LastBootUpTime,TotalVisibleMemorySize,FreePhysicalMemory; "
  .. "Get-PSDrive -PSProvider FileSystem | Format-Table Name,Used,Free; "
  .. 'Get-Process | Sort-Object CPU -Descending | Select-Object -First 6 Id,ProcessName,CPU"'

function M.status(server)
  Servicos.output_view("Status", server, M.status_script, function(err)
    return no_sh(err) and status_windows or nil
  end)
end

--- Põe a chave recebida pela entrada no fim do authorized_keys. Sem quebra de linha no
--- fim do arquivo, ela grudaria na anterior e nenhuma das duas valeria.
M.copy_key_script = "mkdir -p ~/.ssh && chmod 700 ~/.ssh && F=~/.ssh/authorized_keys && touch $F"
  .. ' && { [ -z "$(tail -c 1 $F)" ] || echo >> $F; } && cat >> $F && chmod 600 $F && echo chave-copiada'

function M.add_server(cb)
  local function check_name(name)
    if name == "" then
      return false, "Nome vazio: dê um apelido para o servidor (ex: vps-producao)"
    elseif Dados.server_by_name(name) then
      return false, "Já existe um servidor chamado " .. name .. ": escolha outro nome"
    end
    return true
  end
  ui.input_valid("Nome (ex: vps-producao): ", "", check_name, function(name)
    ui.input_valid("Host/IP (ex: 192.168.0.10 ou usuario@vps.site.com): ", "", Dados.check_host, function(text)
      local host, typed_port, typed_user = Dados.parse_host(text)
      local notes = {}
      -- a porta digitada junto do IP costuma ser a da app (5500, 3000...), não a do SSH
      local ssh_like = { [22] = true, [2222] = true, [22222] = true }
      local default_port = "22"
      if typed_port then
        if ssh_like[typed_port] then
          default_port = tostring(typed_port)
          notes[#notes + 1] = ("Separei a porta %d do endereço (usada como porta SSH)."):format(typed_port)
        else
          notes[#notes + 1] = ("Separei :%d do endereço — parece a porta de uma app, não do SSH (que costuma ser 22)."):format(
            typed_port
          )
        end
      end
      if Dados.is_private(host) then
        notes[#notes + 1] = host .. " é um IP de rede local: só responde quando você estiver nessa mesma rede."
      end
      local function go()
        if #notes > 0 then
          notify(table.concat(notes, "\n"), vim.log.levels.WARN)
        end
        ui.input_valid("Usuário: ", typed_user or "root", function(user)
          if user:find("%s") then
            return false, "Usuário não pode ter espaço (ex: root, ubuntu, ana)"
          end
          return true
        end, function(user)
          ui.input_port("Porta SSH: ", default_port, function(port)
            ui.input_valid("Chave (vazio = padrão do ssh): ", "", function(key)
              if key ~= "" and vim.fn.filereadable(vim.fn.expand(key)) == 0 then
                return false, "Arquivo de chave não encontrado: " .. key .. " (vazio = usar a chave padrão do ssh)"
              end
              return true
            end, function(key)
              local data = Dados.load()
              data.servers[#data.servers + 1] = {
                name = name,
                host = host,
                user = user ~= "" and user or nil,
                port = port,
                key = key ~= "" and key or nil,
              }
              Dados.save(data)
              notify("Servidor salvo: " .. name .. " (" .. Dados.config.file .. ")")
              if cb then
                cb(Dados.server_by_name(name))
              end
            end, { completion = "file" })
          end, { why = "a porta do SSH costuma ser 22" })
        end)
      end
      if Dados.is_this_pc(host) then
        local msg = host
          .. " é este próprio PC.\nApps rodando aqui já aparecem no painel em ESTE PC NA REDE LOCAL, sem cadastro.\nCadastrar mesmo assim?"
        if vim.fn.confirm(msg, "&Não\n&Sim", 1) ~= 2 then
          return
        end
      end
      go()
    end)
  end)
end

--- Remove um servidor da lista (e as apps, túneis e o stack ligados a ele).
--- As checagens ficam: são alvos soltos (host:porta ou URL), sem servidor.
--- Nada é apagado no servidor. Hosts do ~/.ssh/config são só ocultados.
function M.remove_server(server, done)
  local data = Dados.load()
  if server.from_ssh_config then
    local msg = ("Ocultar %s do painel?\nO ~/.ssh/config não é alterado (volte a mostrar em :Servers ocultos)."):format(
      server.name
    )
    if vim.fn.confirm(msg, "&Sim\n&Não", 2) == 1 then
      table.insert(data.hidden, server.name)
      Dados.save(data)
      notify(server.name .. " ocultado do painel")
      if done then
        done()
      end
    end
    return
  end
  local function mine(x)
    return x.server == server.name
  end
  local apps = vim.tbl_filter(mine, data.deploys)
  local tunnels = vim.tbl_filter(mine, data.tunnels)
  local lines = { ("Remover %s da lista?"):format(server.name) }
  if #apps + #tunnels > 0 then
    lines[#lines + 1] = ("Junto: %d app(s)%s e %d túnel(is) salvos."):format(
      #apps,
      #apps > 0
          and (" (" .. table.concat(
            vim.tbl_map(function(d)
              return d.name
            end, apps),
            ", "
          ) .. ")")
        or "",
      #tunnels
    )
  end
  lines[#lines + 1] = "Nada é apagado no servidor. Para desligar uma app lá, use d nela antes."
  if vim.fn.confirm(table.concat(lines, "\n"), "&Sim\n&Não", 2) ~= 1 then
    return
  end
  for _, t in ipairs(tunnels) do
    if Tuneis.active[("%s:%d"):format(t.server, t["local"])] then
      Tuneis.tunnel_stop(t)
    end
  end
  data.servers = vim.tbl_filter(function(s)
    return s.name ~= server.name
  end, data.servers)
  data.deploys = vim.tbl_filter(function(x)
    return x.server ~= server.name
  end, data.deploys)
  data.tunnels = vim.tbl_filter(function(x)
    return x.server ~= server.name
  end, data.tunnels)
  data.stacks = vim.tbl_filter(function(x)
    return x.server ~= server.name
  end, data.stacks)
  Dados.save(data)
  notify(("%s removido (%d app(s), %d túnel(is))"):format(server.name, #apps, #tunnels))
  if done then
    done()
  end
end

--- Volta a mostrar hosts do ~/.ssh/config que foram ocultados
function M.hidden_menu()
  local data = Dados.load()
  if #data.hidden == 0 then
    return notify("Nenhum host do ~/.ssh/config está oculto")
  end
  vim.ui.select(data.hidden, { prompt = "Mostrar de novo no painel" }, function(name)
    if name then
      data.hidden = vim.tbl_filter(function(n)
        return n ~= name
      end, data.hidden)
      Dados.save(data)
      notify(name .. " volta a aparecer no painel")
    end
  end)
end

function M.pick_server(cb)
  local items = Dados.servers()
  table.insert(items, 1, { name = "+ Adicionar servidor", add = true })
  vim.ui.select(items, {
    prompt = "Servidores",
    format_item = function(s)
      if s.add then
        return s.name
      end
      return ("%-20s %s%s%s"):format(
        s.name,
        s.user and (s.user .. "@") or "",
        s.host or "",
        s.from_ssh_config and "  (~/.ssh/config)" or ""
      )
    end,
  }, function(s)
    if not s then
      return
    end
    if s.add then
      return M.add_server(cb)
    end
    cb(s)
  end)
end

--- <leader>ko: confere a conexão antes (o menu do servidor já faz isso)
function M.run_command_checked(server)
  Ssh.ensure_reachable(server, M.run_command)
end

--- Roda um comando no servidor e mostra a saída numa janela
--- (r repete, e edita o comando, y copia a saída). Histórico por servidor.
M.cmd_history = {} ---@type table<string, string[]>
function M.run_command(server)
  local hist = M.cmd_history[server.name] or {}
  M.cmd_history[server.name] = hist
  local function ask(default)
    vim.ui.input(
      { prompt = ("Comando em %s: "):format(server.name), default = default or hist[#hist] or "" },
      function(cmd)
        if not cmd or vim.trim(cmd) == "" then
          return
        end
        cmd = vim.trim(cmd)
        hist = vim.tbl_filter(function(c)
          return c ~= cmd
        end, hist)
        hist[#hist + 1] = cmd
        M.cmd_history[server.name] = hist
        local output = ""
        Lista.view({
          title = ("$ %s%s"):format(cmd:sub(1, 60), where(server)),
          fit = true,
          render = function(set)
            local t0 = uv.hrtime()
            set({ "  rodando…" })
            Ssh.run(server, cmd, function(ok, out, err)
              output = vim.trim(out .. (err ~= "" and ("\n" .. err) or ""))
              local ms = (uv.hrtime() - t0) / 1e6
              local lines = { ("  %s  %s · %d ms"):format(ok and "✔ ok" or "✖ erro", server.name, ms), "" }
              for _, l in ipairs(vim.split(output ~= "" and output or "(sem saída)", "\n")) do
                lines[#lines + 1] = "  " .. l
              end
              set(lines, {}, { { 0, ok and "DiagnosticOk" or "DiagnosticError" } })
            end)
          end,
          keys = {
            {
              "e",
              function(_, v)
                v.close()
                ask(cmd)
              end,
              "editar",
            },
            {
              "y",
              function()
                vim.fn.setreg("+", output)
                notify("Saída copiada")
              end,
              "copiar",
            },
            {
              "h",
              function(_, v)
                v.close()
                vim.ui.select(
                  vim.fn.reverse(vim.deepcopy(hist)),
                  { prompt = "Histórico · " .. server.name },
                  function(c)
                    if c then
                      ask(c)
                    end
                  end
                )
              end,
              "histórico",
            },
          },
        })
      end
    )
  end
  ask()
end

function M.server_menu(server)
  local actions = {
    {
      "Abrir SSH (terminal)",
      function()
        Ssh.term(server, nil, "ssh")
      end,
    },
    {
      "Executar comando (resultado numa janela)",
      function()
        M.run_command(server)
      end,
    },
    {
      "Status (carga, memória, disco, rede)",
      function()
        M.status(server)
      end,
    },
    {
      "Portas escutando",
      function()
        Rede.remote_ports(server)
      end,
    },
    {
      "Serviços (systemd)",
      function()
        Servicos.services(server)
      end,
    },
    {
      "Docker",
      function()
        Servicos.docker(server)
      end,
    },
    {
      "Firewall (ufw)",
      function()
        Servicos.firewall(server)
      end,
    },
    {
      "Preparar servidor (segurança + Docker)",
      function()
        require("custom.servidores.publicar.preparar_servidor").prepare(server)
      end,
    },
    {
      "Stack de containers (bancos de dados, proxy/HTTPS)",
      function()
        require("custom.servidores.publicar.containers_do_servidor").stack_menu(server)
      end,
    },
    {
      "Oracle Cloud: abrir portas (Security List)",
      function()
        require("custom.servidores.publicar.oracle_cloud").oci_ports(server)
      end,
    },
    {
      "Novo túnel (porta remota → local)",
      function()
        Tuneis.tunnel_new(server)
      end,
    },
    {
      "Testar uma porta daqui",
      function()
        ui.input_port("Porta a testar: ", nil, function(p)
          notify(("Testando %s:%d..."):format(server.host, p))
          Monitor.check(server.host .. ":" .. p, function(ok, detail)
            notify(("%s:%d → %s"):format(server.host, p, detail), ok and vim.log.levels.INFO or vim.log.levels.WARN)
          end)
        end)
      end,
    },
    {
      "Chaves SSH autorizadas (quem entra neste servidor)",
      function()
        require("custom.servidores.este_pc.chaves_ssh").open(server)
      end,
    },
    {
      "Copiar minha chave SSH (ssh-copy-id)",
      function()
        if O.has("ssh-copy-id") then
          local cmd = Ssh.ssh_base(server)
          cmd[1] = "ssh-copy-id"
          return Ssh.term(nil, cmd, "ssh-copy-id")
        end
        -- sem ssh-copy-id (Windows): manda a chave pública pelo próprio ssh
        local pub = vim.fn.glob("~/.ssh/id_ed25519.pub")
        pub = pub ~= "" and pub or vim.fn.glob("~/.ssh/id_rsa.pub")
        if pub == "" then
          return notify("Nenhuma chave em ~/.ssh (crie com: ssh-keygen -t ed25519)", vim.log.levels.WARN)
        end
        local argv = vim.tbl_map(O.quote, vim.list_extend(Ssh.ssh_base(server), { M.copy_key_script }))
        local reader = O.is_win and ("type " .. O.quote(pub)) or ("cat " .. O.quote(pub))
        Ssh.term(nil, reader .. " | " .. table.concat(argv, " "), "copiar chave")
      end,
    },
  }
  if not server.from_ssh_config then
    actions[#actions + 1] = {
      "Corrigir IP/porta/usuário",
      function()
        Ssh.edit_server(server)
      end,
    }
  end
  actions[#actions + 1] = {
    server.from_ssh_config and "Ocultar do painel (não altera o ~/.ssh/config)"
      or "Remover da lista (com as apps e túneis dele)",
    function()
      M.remove_server(server)
    end,
  }
  -- estas funcionam com o servidor fora do ar (não usam o SSH dele)
  local offline_ok = {
    ["Testar uma porta daqui"] = true,
    ["Oracle Cloud: abrir portas (Security List)"] = true,
    ["Corrigir IP/porta/usuário"] = true,
    [actions[#actions][1]] = true, -- remover/ocultar
  }
  vim.ui.select(actions, {
    prompt = server.name .. " (" .. (server.user and (server.user .. "@") or "") .. (server.host or "") .. ")",
    format_item = function(a)
      return a[1]
    end,
  }, function(a)
    if not a then
      return
    elseif offline_ok[a[1]] then
      return a[2]()
    end
    -- testa antes: fora do alcance, explica em vez de abrir uma tela vazia
    Ssh.ensure_reachable(server, function(s)
      if s ~= server then
        return M.server_menu(s) -- endereço corrigido: menu de novo com os dados novos
      end
      a[2]()
    end)
  end)
end

function M.remote()
  M.pick_server(M.server_menu)
end

return M
