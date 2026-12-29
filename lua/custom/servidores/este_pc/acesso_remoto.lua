------------------------------------------------------------------
-- ESTE PC · ACESSO DE OUTRA REDE (<leader>kh → "Acesso de outra rede")
-- Vários caminhos para entrar neste PC por SSH de FORA, ordenados por quanto
-- bloqueio de firewall cada um atravessa. A rede da faculdade/empresa costuma:
--   • bloquear portas de saída (só deixa 80/443),
--   • isolar os aparelhos entre si (nem na mesma rede dá para alcançar),
--   • filtrar por SNI/DPI (derruba até conexões na 443 para destinos "estranhos").
-- Por isso não há UM método que sempre passa: a tela mostra todos e diz o que
-- cada um vence, do que precisa de menos para o que fura mais.
--
--   1. Tailscale   malha VPN; passa em quase toda rede (443 + NAT traversal).
--                  Melhor opção estável. Precisa do Tailscale nos DOIS lados.
--   2. Link 443    pinggy.io pela porta 443 (este_pc/ponte_tls → sshd). O outro
--                  lado só precisa de openssl. Passa onde a 443 sai livre.
--   3. .onion      serviço oculto Tor: o acesso inteiro vai por dentro do Tor,
--                  então a rede só vê tráfego Tor (e há pontes obfs4 se o Tor
--                  for bloqueado). Fura o mais pesado. O outro lado precisa de Tor.
--   4. Chisel      túnel sobre HTTP(S) pelo SEU servidor (VPS). Você controla a
--                  ponta, então é confiável; parece tráfego web.
------------------------------------------------------------------
local M = {}
local O = require("custom.base.sistema_operacional") -- Linux / macOS / Windows
local notify = require("custom.base.avisos_e_perguntas").notifier("SSH de outra rede")

-- prazo dos caminhos sem limite próprio (.onion, chisel): igual ao do link 443.
-- Vencido, o <leader>kz pergunta se mantém; sem resposta, fecha.
M.TTL = 3600

local function user()
  return vim.env.USER or vim.env.USERNAME or "usuario"
end

--- descrição de cada método e se dá para usar AGORA neste PC (cb, porque
--- descobrir o Tailscale é assíncrono). `ssh_info` vem da varredura.
--- → cb({ {id, label, hint, ready} }, tailscale_ip?)
function M.methods(cb)
  require("custom.rede.vpn").tailscale_state(function(ts)
    local ts_ip = ts and ts.up and ts.ip or nil
    local methods = {
      {
        id = "tailscale",
        label = "Tailscale — malha privada (passa em quase toda rede)",
        hint = ts_ip and ("ligado: ssh %s@%s"):format(user(), ts_ip)
          or (
            O.has("tailscale") and "instalado, desligado — ligo em <leader>kiv"
            or "não instalado — :DevCheck / <leader>kiv"
          ),
        ready = ts_ip ~= nil,
      },
      {
        id = "pinggy",
        label = "Link temporário pela porta 443 (pinggy.io, máx. 1 h)",
        hint = "o outro lado só precisa de openssl; passa onde a 443 sai livre",
        ready = O.has("ssh"),
      },
      {
        id = "onion",
        label = "Serviço oculto Tor (.onion) — fura o bloqueio mais pesado",
        hint = O.has("tor") and "tudo vai por dentro do Tor; o outro lado precisa de Tor"
          or "precisa do pacote tor neste PC (:DevCheck)",
        ready = O.has("tor") and not O.is_win,
      },
      {
        id = "chisel",
        label = "Chisel pelo meu servidor (VPS) — parece tráfego web",
        hint = "precisa de uma VPS sua (configure em <leader>kic)",
        ready = require("custom.rede.chisel").server() ~= nil,
      },
    }
    cb(methods, ts_ip)
  end)
end

--- texto que explica a escada de bloqueios (tecla ? / opção "Como escolher")
function M.help_text()
  return {
    "# Entrar neste PC de outra rede, mesmo com firewall bloqueando",
    "",
    "Redes de faculdade, empresa ou Wi-Fi público costumam **bloquear portas de",
    "saída** (só deixam 80/443), **isolar os aparelhos** entre si e às vezes",
    "**filtrar por SNI/DPI**. Não existe um método que sempre passa — tente do",
    "que precisa de menos para o que fura mais:",
    "",
    "1. **Tailscale** (recomendado para algo estável) — uma malha privada entre",
    "   os seus aparelhos. Instale nos dois lados (`<leader>kiv` ou `:DevCheck`),",
    "   faça login com a mesma conta, e de qualquer rede: `ssh você@100.x.y.z`.",
    "   Passa em quase tudo porque usa a 443 e fura NAT sozinho.",
    "2. **Link pela porta 443** (pinggy.io) — temporário, sem instalar nada no",
    "   outro lado além do `openssl`. Passa onde a saída na 443 é livre.",
    "3. **Serviço oculto Tor (.onion)** — o acesso inteiro viaja por dentro do",
    "   Tor, então a rede só vê tráfego Tor. É o que fura o bloqueio mais pesado;",
    "   se a própria rede bloquear o Tor, ligue **pontes/obfs4** (`<leader>kio`).",
    "   O outro computador precisa de Tor: `torsocks ssh você@endereço.onion`.",
    "4. **Chisel pelo seu servidor** — se você tem uma VPS, o `<leader>kic` tunela",
    "   o SSH por cima de HTTP(S) a partir dela; parece tráfego web comum.",
    "",
    "Se **nada** sair da rede (bloqueio total), troque a saída para a **internet",
    "do celular** (`<leader>kih`) — aí qualquer método acima volta a funcionar.",
    "",
    "Regras que valem para todos: só com **chave** (nunca senha), por **prazo**, e",
    "o que estiver aberto aparece em `<leader>kz` para fechar quando quiser.",
  }
end

--- menu principal
function M.open(ssh_info)
  local Registro = require("custom.servidores.seguranca.acessos_abertos")
  if ssh_info and ssh_info.password then
    return notify(
      "O SSH deste PC ainda aceita SENHA: pela internet qualquer um tentaria adivinhar."
        .. " Escolha antes “Endurecer (só chave, sem root)”.",
      vim.log.levels.ERROR
    )
  end
  if ssh_info and ssh_info.on and ssh_info.password == nil and not ssh_info.confirmado then
    return require("custom.base.avisos_e_perguntas").ask_yes(
      "Não deu para ver se o SSH deste PC aceita senha (só o administrador lê a configuração). Já escolheu “Endurecer” e quer abrir mesmo assim?",
      function()
        M.open(vim.tbl_extend("force", ssh_info, { confirmado = true }))
      end,
      true
    )
  end
  if Registro.items["ssh-remoto"] then
    return notify("Já há um acesso de outra rede aberto: veja em <leader>kz", vim.log.levels.WARN)
  end

  M.methods(function(methods)
    local items = vim.deepcopy(methods)
    items[#items + 1] = { id = "help", label = "Como escolher? (bloqueios e qual método usar)" }
    require("custom.base.avisos_e_perguntas").select(
      items,
      "Acesso de outra rede — do que passa em mais bloqueio",
      function(x)
        local mark = x.ready == true and "● " or (x.ready == false and "○ " or "  ")
        return mark .. x.label .. (x.hint and ("  —  " .. x.hint) or "")
      end,
      function(x)
        if not x then
          return
        elseif x.id == "help" then
          require("custom.servidores.executar_com_previa").explain("Acesso de outra rede", M.help_text())
        elseif x.id == "tailscale" then
          M.tailscale()
        elseif x.id == "pinggy" then
          M.pinggy()
        elseif x.id == "onion" then
          M.onion()
        elseif x.id == "chisel" then
          M.chisel()
        end
      end
    )
  end, ssh_info)
end

---------------------------------------------------------------
-- Método 1: Tailscale
---------------------------------------------------------------
function M.tailscale()
  require("custom.rede.vpn").tailscale_state(function(ts)
    if ts and ts.up and ts.ip then
      local cmd = ("ssh %s@%s"):format(user(), ts.ip)
      vim.fn.setreg("+", cmd)
      return require("custom.servidores.executar_com_previa").explain("Tailscale: entrar neste PC", {
        "# Pronto — este PC está na sua malha Tailscale",
        "",
        "No OUTRO computador (com Tailscale ligado na MESMA conta), rode (copiado):",
        "",
        "    " .. cmd,
        "",
        "Funciona de qualquer rede, sem abrir porta nem link temporário: o Tailscale",
        "cuida do caminho. Para o celular/notebook: instale o app do Tailscale e",
        "entre com a mesma conta. `tailscale ssh` dispensa até a chave, se você ligar.",
      })
    end
    require("custom.servidores.executar_com_previa").explain("Tailscale (ainda não ligado)", {
      "# Deixar este PC acessível de qualquer rede com o Tailscale",
      "",
      O.has("tailscale") and "O Tailscale está instalado, mas desligado." or "O Tailscale ainda não está instalado.",
      "",
      "1. Ligue/instale em `<leader>kiv` (VPN) ou pelo `:DevCheck`.",
      "2. Faça login (`tailscale up`) com a sua conta.",
      "3. Instale o app do Tailscale no outro aparelho, com a MESMA conta.",
      "4. De qualquer rede: `ssh " .. user() .. "@<IP 100.x do Tailscale>`.",
      "",
      "É a opção mais estável para acessar sempre, sem link que expira.",
    })
  end)
end

---------------------------------------------------------------
-- Método 2: link pela porta 443 (pinggy + ponte TLS)
---------------------------------------------------------------
function M.pinggy()
  local Pinggy = require("custom.servidores.compartilhar.link_pinggy")
  local Registro = require("custom.servidores.seguranca.acessos_abertos")
  notify("Criando o link temporário pela porta 443 (uns 5 a 10 segundos)...")
  M.sshd_port(function(sshd)
    require("custom.servidores.este_pc.ponte_tls").start(
      function(bport, bridge)
        if not bport then
          return notify("Não consegui abrir a ponte TLS: " .. tostring(bridge), vim.log.levels.ERROR)
        end
        local proc
        proc = Pinggy.tunnel(
          bport,
          "tls",
          function(url, err)
            if not url then
              pcall(function()
                proc:kill(15)
              end)
              pcall(function()
                bridge:kill(15)
              end)
              return notify("Não consegui abrir o link 443: " .. tostring(err), vim.log.levels.ERROR)
            end
            local cmd = Pinggy.ssh_command(user(), (url:gsub("^tls://", "")))
            Registro.register({
              id = "ssh-remoto",
              label = "SSH deste PC (outra rede · 443)",
              audience = "internet",
              risk = "alto",
              url = cmd,
              ttl = Pinggy.MAX,
              close = function()
                pcall(function()
                  proc:kill(15)
                end)
                pcall(function()
                  bridge:kill(15)
                end)
              end,
            })
            vim.fn.setreg("+", cmd)
            notify(
              "Link 443 aberto por 1 h. No OUTRO computador rode (copiado):\n\n"
                .. cmd
                .. "\n\n(precisa da chave autorizada e do openssl; no Windows use o Git Bash."
                .. " Fechar antes: <leader>kz)"
            )
          end,
          nil,
          function(code)
            if Registro.items["ssh-remoto"] then
              Registro.close("ssh-remoto", ("o link caiu, código %s; abra de novo em <leader>kh"):format(code))
            end
          end
        )
      end,
      sshd, -- a porta de verdade do sshd (nem sempre é a 22)
      function(code)
        if Registro.items["ssh-remoto"] then
          Registro.close("ssh-remoto", ("a ponte TLS parou, código %s; abra de novo em <leader>kh"):format(code))
        end
      end
    )
  end)
end

---------------------------------------------------------------
-- Método 3: serviço oculto Tor (.onion)
---------------------------------------------------------------
--- porta onde o sshd deste PC escuta. Ordem: um "sshd" nas portas abertas (só
--- aparece quando o sistema mostra o dono do processo: sem root, o Linux e o
--- macOS escondem o do sshd), depois o `Port` do sshd_config, depois 22.
function M.sshd_port(cb)
  require("custom.base.sistema_operacional").listening_ports(function(list)
    for _, e in ipairs(list or {}) do
      if e.proc and e.proc:find("sshd") then
        return cb(e.port)
      end
    end
    cb(require("custom.servidores.este_pc.servidor_ssh").sshd_config_port() or 22)
  end)
end

function M.onion()
  local Onion = require("custom.servidores.este_pc.acesso_onion")
  local Registro = require("custom.servidores.seguranca.acessos_abertos")
  if not require("custom.base.sistema_operacional").has("tor") then
    return notify("Para o .onion é preciso o pacote tor neste PC (:DevCheck).", vim.log.levels.WARN)
  end
  notify("Subindo o serviço oculto Tor. A 1ª vez leva 1-2 min (o Tor precisa conectar)...")
  M.sshd_port(function(port)
    Onion.start(function(onion, proc)
      if not onion then
        return notify("Não consegui abrir o .onion: " .. tostring(proc), vim.log.levels.ERROR)
      end
      local cmd = Onion.ssh_command(user(), onion)
      Registro.register({
        id = "ssh-remoto",
        label = "SSH deste PC (outra rede · Tor .onion)",
        audience = "internet",
        risk = "alto",
        url = cmd,
        ttl = M.TTL,
        close = function()
          pcall(function()
            proc:kill(15)
          end)
        end,
      })
      vim.fn.setreg("+", cmd)
      require("custom.servidores.executar_com_previa").explain("Acesso por .onion aberto", {
        "# Entrar neste PC pelo Tor (passa onde quase nada passa)",
        "",
        "O serviço já está PUBLICADO (o Tor deste PC conectou 100%). Endereço (copiado):",
        "",
        "    " .. onion,
        "",
        "## No OUTRO computador é PRECISO ter o Tor rodando",
        "",
        "- Com o **daemon tor** (Linux/macOS, SOCKS em 127.0.0.1:9050):",
        "",
        "    " .. cmd,
        "",
        "- Com **só o Tor Browser aberto** (SOCKS em 127.0.0.1:**9150**):",
        "",
        "    " .. Onion.ssh_command_browser(user(), onion),
        "",
        "## Deu `connection refused` / `torsocks[...]`?",
        "",
        "Esse erro é do OUTRO lado, não daqui: o Tor dele não está no ar, ou está",
        "numa porta diferente. Confira lá:",
        "- o Tor está rodando? (`sudo systemctl start tor`, ou abra o Tor Browser);",
        "- é o Tor Browser? então use o comando da 9150 acima (torsocks sozinho tenta a 9050);",
        "- `curl --socks5-hostname 127.0.0.1:9050 https://check.torproject.org` deve responder.",
        "",
        "Só entra com a chave autorizada. Fica no ar por 1 h (o `<leader>kz` pergunta",
        "se mantém) e enquanto o Neovim estiver aberto; feche quando quiser em `<leader>kz`.",
      })
    end, {
      ssh_port = port,
      on_bridges = function(kind)
        notify(("Esta rede parece bloquear o Tor: tentando com as pontes %s..."):format(kind))
      end,
      on_progress = function(pct)
        if pct < 100 then
          notify(("Tor conectando: %d%%..."):format(pct))
        end
      end,
      on_stop = function(code)
        if Registro.items["ssh-remoto"] then
          Registro.close("ssh-remoto", ("o Tor do .onion parou, código %s; abra de novo em <leader>kh"):format(code))
        end
      end,
    })
  end)
end

---------------------------------------------------------------
-- Método 4: chisel pelo seu servidor
---------------------------------------------------------------
--- comando que o OUTRO computador roda: o SSH aparece na porta `rp` da VPS
function M.chisel_command(server, rp)
  local host = server:gsub("^https?://", ""):gsub(":%d+.*$", "")
  return ("ssh -p %d %s@%s"):format(rp, user(), host)
end

function M.chisel()
  local Chisel = require("custom.rede.chisel")
  local server = Chisel.server()
  if not server then
    return require("custom.servidores.executar_com_previa").explain("Chisel (sem servidor ainda)", {
      "# Entrar neste PC pela sua VPS, com o chisel",
      "",
      "O chisel tunela o SSH por cima de HTTP(S) a partir de um servidor SEU, o que",
      "costuma passar onde SSH direto é bloqueado.",
      "",
      "1. Numa VPS sua: `chisel server --port 8080 --reverse --auth usuario:senha`.",
      "   Neste PC, antes de abrir o nvim: `export AUTH=usuario:senha`.",
      "2. Aqui, em `<leader>kic`, defina a URL do servidor (tecla S) e abra um túnel",
      "   reverso da porta 22 deste PC para uma porta da VPS (tecla A).",
      "3. No outro computador: `ssh -p <porta da VPS> " .. user() .. "@<IP da VPS>`.",
    })
  end
  local Registro = require("custom.servidores.seguranca.acessos_abertos")
  require("custom.base.avisos_e_perguntas").input_port("Porta na sua VPS onde o SSH vai aparecer: ", 2222, function(rp)
    Chisel.ensure(function()
      -- a porta de verdade do sshd deste PC (nem sempre é a 22), como no .onion
      M.sshd_port(function(port)
        Chisel.client_reverse(server, rp, port, function()
          local cmd = M.chisel_command(server, rp)
          -- registrado como os outros caminhos: aparece em <leader>kz, com prazo
          Registro.register({
            id = "ssh-remoto",
            label = "SSH deste PC (outra rede · chisel)",
            audience = "internet",
            risk = "alto",
            url = cmd,
            ttl = M.TTL,
            close = function()
              Chisel.stop(server, rp, port)
            end,
          })
          vim.fn.setreg("+", cmd)
          notify(
            "Túnel chisel aberto por 1 h. No outro computador (copiado):\n\n" .. cmd .. "\n\nFechar antes: <leader>kz"
          )
        end, function(code)
          if Registro.items["ssh-remoto"] then
            Registro.close("ssh-remoto", ("o túnel chisel caiu, código %s; abra de novo em <leader>kh"):format(code))
          end
        end)
      end)
    end)
  end, { min = 1 })
end

return M
