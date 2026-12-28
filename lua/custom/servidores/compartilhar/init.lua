------------------------------------------------------------------
-- COMPARTILHAR (<leader>kie): mostrar uma PASTA ou uma APP deste PC para
-- outras pessoas, na rede local (http://<IP>:<porta>/<código>/) ou na
-- internet (link temporário da Cloudflare), sempre com prazo.
-- Tudo entra na tela de Segurança (<leader>kz).
--
-- Partes (lua/custom/servidores/compartilhar/):
--   init.lua             este fluxo (o que, para quem, por quanto tempo)
--   servidor_pasta.lua   servidor HTTP só leitura da pasta
--   link_cloudflare.lua  link temporário da internet
--   link_pinggy.lua      link reserva pela porta 443 (rede que bloqueia a Cloudflare)
------------------------------------------------------------------
local M = {}
local uv = vim.uv
local O = require("custom.base.sistema_operacional") -- Linux / macOS / Windows
local ui = require("custom.base.avisos_e_perguntas")
local Registro = require("custom.servidores.seguranca.acessos_abertos")
local Pasta = require("custom.servidores.compartilhar.servidor_pasta")
local Cloudflare = require("custom.servidores.compartilhar.link_cloudflare")
local Pinggy = require("custom.servidores.compartilhar.link_pinggy")
local PortaTemp = require("custom.servidores.seguranca.porta_temporaria")
local notify = ui.notifier("Compartilhar")

-- redes de escola, de convidados e Wi-Fi público costumam isolar os aparelhos
M.LAN_TIP = "\n\nNão abre no outro aparelho? Confira se estão no mesmo Wi-Fi."
  .. " Redes de escola, de convidados e Wi-Fi público costumam isolar os aparelhos:"
  .. " aí use Internet (link temporário)."

--- código aleatório do link (vim.uv.random: imprevisível, igual nos três sistemas)
local function token()
  return O.random_hex(6)
end

---------------------------------------------------------------
-- Fluxo
---------------------------------------------------------------
local function lan_ip()
  return (O.lan_ip())
end

local DURATIONS = {
  { 15 * 60, "15 minutos" },
  { 3600, "1 hora" },
  { 4 * 3600, "4 horas" },
  { false, "Sem prazo (o Neovim ainda mostra em <leader>kz)" },
}

local function choose(items, prompt, cb)
  vim.ui.select(items, {
    prompt = prompt,
    format_item = function(x)
      return x[2]
    end,
  }, function(x)
    if x then
      cb(x)
    end
  end)
end

--- publica (rede local ou internet) um serviço já rodando em 127.0.0.1/0.0.0.0:port
local function expose(opts)
  -- opts: {label, id, port, audience, ttl, suffix, close, stats, host}
  local entry -- o item em <leader>kz, quando o link está no ar
  --- o programa do link parou sozinho: o link não abre mais, então sai da lista
  local function dropped(code)
    if entry and Registro.items[opts.id] == entry then
      Registro.unregister(opts.id)
      pcall(opts.close)
      notify(
        ("O link de %s caiu (código %s) e não abre mais:\n%s\n\nCompartilhe de novo em <leader>kie."):format(
          opts.label,
          tostring(code),
          entry.url
        ),
        vim.log.levels.WARN
      )
    end
  end
  local function register(url, method)
    -- dois pedidos iguais ao mesmo tempo: o 1º link não pode ficar no ar fora da lista
    if Registro.items[opts.id] then
      Registro.close(opts.id, "trocado pelo link novo")
    end
    local lan, ifname, vpn = O.lan_ip()
    local e = Registro.register({
      id = opts.id,
      label = opts.label,
      audience = opts.audience,
      risk = opts.audience == "internet" and "alto" or "medio",
      url = url,
      ttl = opts.ttl,
      close = opts.close,
      method = method, -- qual caminho pôs no ar (cloudflared / pinggy / chisel)
    })
    entry = e
    if opts.stats then
      -- contador de acessos aparece na tela de Segurança
      setmetatable(e, {
        __index = function(_, k)
          if k == "hits" then
            return opts.stats.hits
          end
        end,
      })
    end
    vim.fn.setreg("+", url)
    notify(
      ("%s no ar (%s%s):\n%s\n\n(copiado · prazo: %s · controle em <leader>kz)%s"):format(
        opts.label,
        opts.audience,
        method and (" via " .. method) or "",
        url,
        opts.ttl and Registro.human(opts.ttl) or "sem prazo",
        opts.audience == "internet" and ""
          or lan and vpn and ("\n\nEste PC está só na VPN (%s): o endereço só abre em aparelhos da mesma VPN."):format(
            ifname
          )
          or M.LAN_TIP
      )
    )
  end
  if opts.audience == "internet" then
    notify("Criando o link temporário (uns 5 a 10 segundos)...")
    local proc
    local function kill()
      pcall(function()
        proc:kill(15)
      end)
    end
    -- último degrau da cascata: o servidor chisel do usuário (<leader>kic),
    -- que costuma passar onde cloudflared e pinggy são bloqueados
    local function try_chisel(prev_err)
      local Chisel = require("custom.rede.chisel")
      local server = Chisel.server()
      if not server then
        pcall(opts.close) -- derruba o servidor local da pasta/app
        return notify(
          ("Não consegui criar o link: %s\n\nNem o cloudflared nem o pinggy funcionaram."):format(tostring(prev_err))
            .. " Opções: configure um servidor chisel (<leader>kic) ou use a internet do celular (<leader>kih).",
          vim.log.levels.ERROR
        )
      end
      local host = server:match("//([^:/]+)")
      local rport = opts.port < 1024 and opts.port + 20000 or opts.port
      notify("Cloudflare e pinggy não funcionaram: tentando pelo seu servidor chisel...")
      Chisel.ensure(function()
        Chisel.client_reverse(
          server,
          rport,
          opts.port,
          function()
            local inner = opts.close
            opts.close = function()
              Chisel.stop(server, rport, opts.port)
              pcall(inner)
            end
            register(("http://%s:%d%s"):format(host, rport, opts.suffix or ""), "chisel")
          end,
          dropped,
          function()
            pcall(opts.close) -- nada no ar: derruba o servidor local da pasta/app
            notify("Nenhum caminho funcionou. Tente a internet do celular (<leader>kih).", vim.log.levels.ERROR)
          end
        )
      end)
    end
    local function on_url(url, err, method)
      if not url then
        kill()
        return try_chisel(err)
      end
      local inner = opts.close
      opts.close = function()
        kill()
        pcall(inner)
      end
      register(url .. (opts.suffix or ""), method)
    end
    proc = Cloudflare.quick_tunnel(opts.port, function(url, err)
      if url then
        return on_url(url, err, "cloudflared")
      end
      -- porta 7844 fechada nesta rede, limite de links, cloudflared com defeito…: em
      -- qualquer falha tenta o link reserva pela 443 (máx. 1 h)
      kill()
      if not opts.ttl or opts.ttl > Pinggy.MAX then
        opts.ttl = Pinggy.MAX
      end
      notify(
        (
          err == Cloudflare.BLOCKED and "A Cloudflare está bloqueada nesta rede"
          or ("A Cloudflare falhou (%s)"):format(err)
        ) .. ": usando o link reserva pela porta 443 (pinggy.io, máx. 1 h)..."
      )
      proc = Pinggy.tunnel(opts.port, "http", function(u, e)
        on_url(u, e and (e .. "\n\n" .. tostring(err)), "pinggy (porta 443)")
      end, opts.host, dropped)
    end, opts.host, dropped)
  else
    -- ufw ligado: a porta só abre para a rede local enquanto durar
    local fw = PortaTemp.open(opts.port, lan_ip(), "durar o compartilhamento")
    local inner = opts.close
    opts.close = function()
      fw.close()
      pcall(inner)
    end
    register(("http://%s:%d%s"):format(lan_ip() or "IP", opts.port, opts.suffix or ""))
  end
end

--- Compartilhar uma pasta (somente leitura)
function M.folder()
  local start = vim.fn.expand("%:p:h")
  if start == "" or vim.fn.isdirectory(start) == 0 then
    start = vim.fn.getcwd()
  end
  local function check(dir)
    local real = uv.fs_realpath(vim.fn.expand(dir))
    if not real or vim.fn.isdirectory(real) == 0 then
      return false, ("Pasta não encontrada: “%s” — confira o caminho (Tab completa)"):format(dir)
    elseif Pasta.forbidden(real) then
      return false,
        ("Por segurança, não compartilho %s inteira (home, sistema ou pasta oculta): escolha uma subpasta"):format(
          vim.fn.fnamemodify(real, ":~")
        )
    end
    return true
  end
  ui.input_valid("Pasta para compartilhar (só ela e o que está dentro): ", start, check, function(dir)
    do
      local real = uv.fs_realpath(vim.fn.expand(dir))
      -- aviso de conteúdo sensível visível (ocultos já são bloqueados)
      local sensitive = {}
      for name in vim.fs.dir(real, { depth = 2 }) do
        local base = vim.fs.basename(name)
        if
          base:match("%.pem$")
          or base:match("%.key$")
          or base:match("id_rsa")
          or base:match("id_ed25519")
          or base:lower():match("senha")
          or base:lower():match("password")
        then
          sensitive[#sensitive + 1] = name
        end
      end
      local function go()
        choose(
          {
            { "internet", "Internet — qualquer pessoa com o link (link temporário)" },
            { "rede local", "Rede local — só quem está no mesmo Wi-Fi" },
          },
          "Para quem?",
          function(aud)
            choose(DURATIONS, "Por quanto tempo?", function(dur)
              local key = token()
              local name = vim.fs.basename(real)
              local host = aud[1] == "internet" and "127.0.0.1" or "0.0.0.0"
              local function start_srv()
                local srv, err = Pasta.serve(real, host, key, name)
                if not srv then
                  return notify(err, vim.log.levels.ERROR)
                end
                expose({
                  id = "pasta:" .. real .. ":" .. key,
                  label = "pasta " .. vim.fn.fnamemodify(real, ":~"),
                  port = srv.port,
                  audience = aud[1],
                  ttl = dur[1] or nil,
                  suffix = "/" .. key .. "/",
                  close = srv.close,
                  stats = srv.stats,
                })
              end
              if aud[1] == "internet" then
                Cloudflare.ensure(start_srv)
              else
                start_srv()
              end
            end)
          end
        )
      end
      if #sensitive > 0 then
        vim.ui.select({ "Compartilhar mesmo assim", "Cancelar" }, {
          prompt = "Arquivos com cara de sensíveis: " .. table.concat(vim.list_slice(sensitive, 1, 4), ", "),
        }, function(c)
          if c == "Compartilhar mesmo assim" then
            go()
          end
        end)
      else
        go()
      end
    end
  end, { completion = "dir" })
end

--- Compartilhar uma app que já está rodando neste PC (pela internet)
function M.app()
  O.listening_ports(function(all, err)
    if err then
      notify(err .. ". Digite a porta da app.", vim.log.levels.WARN)
    end
    local ports = vim.tbl_filter(function(e)
      return e.proto == "tcp" and e.port >= 1024 and e.proc ~= nil and e.proc ~= "cloudflared" and e.proc ~= "nvim"
    end, all)
    local items = vim.tbl_map(function(e)
      return { e.port, ("porta %d · %s"):format(e.port, e.proc) }
    end, ports)
    items[#items + 1] = { false, "Outra porta (digitar)" }
    choose(items, "Qual app (porta) mostrar na internet?", function(it)
      local function create(port, id)
        choose(DURATIONS, "Por quanto tempo?", function(dur)
          Cloudflare.ensure(function()
            if Registro.items[id] then
              Registro.close(id, "trocado pelo link novo")
            end
            expose({
              id = id,
              label = "app porta " .. port,
              port = port,
              audience = "internet",
              ttl = dur[1] or nil,
              -- "localhost": a app pode escutar só em ::1 (Node 17+, Vite) e o
              -- cloudflared tenta os dois endereços; 127.0.0.1 daria erro 502
              host = "localhost",
              close = function() end,
            })
          end)
        end)
      end
      -- mesma porta já na internet: um link só (o antigo sairia da lista sem fechar)
      local function with_port(port)
        local id = "app:" .. port .. ":internet"
        local open = Registro.items[id]
        if not open then
          return create(port, id)
        end
        vim.ui.select({ "Manter o link atual (copiar)", "Trocar por um link novo (fecha o atual)" }, {
          prompt = ("A porta %d já está na internet: %s"):format(port, open.url),
        }, function(_, idx)
          if idx == 1 then
            vim.fn.setreg("+", open.url)
            notify("Copiado: " .. open.url)
          elseif idx == 2 then
            create(port, id)
          end
        end)
      end
      if it[1] then
        return with_port(it[1])
      end
      ui.input_port("Porta da app (ex: 3000, 5173, 8080): ", nil, function(p)
        -- nada escutando = quem abrir o link vê só erro 502
        require("custom.servidores.monitor").check("localhost:" .. p, function(up)
          if up then
            return with_port(p)
          end
          ui.ask_yes(
            ("Nada responde na porta %d agora (a app está rodando? <leader>rr). Compartilhar mesmo assim?"):format(p),
            function()
              with_port(p)
            end,
            true
          )
        end)
      end, { min = 1024, why = "a porta onde a sua app responde" })
    end)
  end)
end

--- <leader>kie
function M.open()
  local help = {
    "# Compartilhar este PC — o que cada opção expõe",
    "",
    "| Opção | Quem vê | O que fica exposto |",
    "|---|---|---|",
    "| **Pasta** | internet ou rede local | só a pasta escolhida, **só leitura**, sem ocultos (.env, .git), com código no link |",
    "| **App (porta)** | internet | só aquela app (as rotas dela); o resto do PC não |",
    "",
    "- Internet usa um link temporário `https://….trycloudflare.com` (grátis, sem conta, sem abrir o roteador).",
    "- Tudo tem **prazo**; ao vencer o Neovim pergunta se fecha (sem resposta em 2 min, fecha).",
    "- Ao sair do Neovim, tudo fecha. Acompanhe e feche antes em `<leader>kz`.",
    "- Para ficar no ar sempre, use uma VPS: `<leader>kw`.",
  }
  choose(
    {
      { "folder", "Pasta (somente leitura) — internet ou rede local" },
      { "app", "App rodando neste PC (porta) — internet" },
      { "sec", "Ver o que está exposto agora (Segurança)" },
      { "help", "Como funciona?" },
    },
    "Compartilhar",
    function(x)
      if x[1] == "folder" then
        M.folder()
      elseif x[1] == "app" then
        M.app()
      elseif x[1] == "sec" then
        require("custom.servidores.seguranca").open()
      else
        require("custom.servidores.executar_com_previa").explain("Compartilhar", help)
      end
    end
  )
end

return M
