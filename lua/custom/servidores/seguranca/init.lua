------------------------------------------------------------------
-- SEGURANÇA (<leader>kz): tela com tudo o que este PC está expondo, com risco.
--
--   ✖ alto   aberto para a INTERNET (compartilhamento, SSH com senha)
--   ▲ médio  aberto para a REDE LOCAL (porta em 0.0.0.0, SSH só com chave)
--   ● baixo  só neste PC (127.0.0.1: túneis, Live Server)
--   ✔        nada exposto
--
-- Partes (lua/custom/servidores/seguranca/):
--   acessos_abertos.lua          o que o NEOVIM abriu, com prazo (compartilhar, SSH deste PC)
--   procurar_portas_abertas.lua  o que está aberto POR FORA (apps, containers, SSH do sistema)
--   verificacao_automatica.lua   avisos em segundo plano (prazo vencido, aberto há muito tempo)
--   init.lua                     esta tela
------------------------------------------------------------------
local M = {}
local api = vim.api
local Lista = require("custom.base.janela_de_lista")
local Tuneis = require("custom.servidores.tuneis_ssh")
local Registro = require("custom.servidores.seguranca.acessos_abertos")
local Varredura = require("custom.servidores.seguranca.procurar_portas_abertas")
local Vigia = require("custom.servidores.seguranca.verificacao_automatica")
local EstePC = require("custom.servidores.este_pc")
local O = require("custom.base.sistema_operacional")
local notify = require("custom.base.avisos_e_perguntas").notifier("Segurança")

local HIGH, MED, LOW, OK = "✖", "▲", "●", "✔"
local HL = { alto = "DiagnosticError", medio = "DiagnosticWarn", baixo = "DiagnosticInfo" }

---------------------------------------------------------------
-- Tela
---------------------------------------------------------------
local HELP = {
  "# Segurança — como ler e o que fazer",
  "",
  "| Símbolo | Risco | Quer dizer |",
  "|---|---|---|",
  "| ✖ | alto | aberto para a **internet** (ou SSH aceitando senha) |",
  "| ▲ | médio | aberto para a **rede local** (Wi-Fi) |",
  "| ● | baixo | só **neste PC** (127.0.0.1): túneis, Live Server |",
  "| ✔ | — | nada exposto |",
  "",
  "## Aberto pelo Neovim",
  "Compartilhamentos (`<leader>kie`) e o SSH deste PC (`<leader>kh`) têm **prazo**.",
  "Ao vencer, o Neovim pergunta: fechar, +30 min, +2 h ou sem prazo.",
  "**Sem resposta em 2 minutos, fecha sozinho.** Ao sair do Neovim, os",
  "compartilhamentos fecham; o SSH (serviço do sistema) é lembrado na próxima abertura.",
  "",
  "## Aberto por fora do Neovim",
  "Apps rodando em 0.0.0.0, containers publicados, SSH do sistema. O Neovim",
  "**não fecha sozinho** (podem ser seus), mas a cada 15 min verifica e **avisa**",
  "o que está aberto na rede há mais de 2 h. Aqui, `K` encerra/para (com confirmação).",
  "",
  "## Boas práticas",
  "- Compartilhe **uma pasta**, nunca a home: o Neovim recusa `~`, `/`, `~/.ssh`, `~/.config`.",
  "- Arquivos ocultos (`.env`, `.git`, `.ssh`) **nunca** são servidos, nem links que saiam da pasta.",
  "- O link tem um **código aleatório**: sem ele, a resposta é 404.",
  "- Apps em desenvolvimento: prefira `localhost`; use `--host`/0.0.0.0 só quando for mostrar.",
  "- Para algo ficar **sempre** no ar, use uma VPS (`<leader>kw`), não o seu PC.",
  "- SSH do PC: só com chave e só na rede local. Nunca redirecione a porta 22 no roteador.",
}

function M.open()
  Vigia.watch()
  local view, gen = nil, 0
  local function width()
    return math.min(120, vim.o.columns - 4)
  end
  local function fit(s, w)
    s = tostring(s or "")
    if vim.fn.strdisplaywidth(s) > w then
      s = vim.fn.strcharpart(s, 0, w - 1) .. "…"
    end
    return s .. (" "):rep(w - vim.fn.strdisplaywidth(s))
  end
  view = Lista.view({
    title = "Segurança · o que este PC está expondo",
    every = 10,
    fit = true,
    footer = { "x fechar", "K encerrar", "? ajuda" },
    render = function(set)
      gen = gen + 1
      local mine = gen
      local lines, items, hl = {}, {}, {}
      local function add(text, item, group)
        lines[#lines + 1] = text
        items[#lines] = item
        if group then
          hl[#hl + 1] = { #lines - 1, group }
        end
      end
      local function title(t)
        if #lines > 0 then
          add("")
        end
        add("  " .. t, nil, "Title")
      end
      local function row(icon, a, b, c, d, item, group)
        -- "  i a b c d": 7 separadores + margem de 2 à direita; em janela estreita
        -- as colunas encolhem (o fim da linha nunca é cortado pela borda)
        local free = width() - 9
        local wa, wb = math.min(26, math.max(16, math.floor(free * 0.3))), 11
        local wd = math.min(30, math.max(14, math.floor(free * 0.25)))
        local wc = math.max(8, free - wa - wb - wd)
        add(("  %s %s %s %s %s"):format(icon, fit(a, wa), fit(b, wb), fit(c, wc), fit(d, wd)), item, group)
      end

      -- itens do Neovim (já sabemos, sem esperar a varredura)
      local mine_items = vim.tbl_values(Registro.items)
      table.sort(mine_items, function(a, b)
        return a.started < b.started
      end)
      -- túneis SSH e Live Server também são do Neovim (só este PC)
      local lows = {}
      for key, t in pairs(Tuneis.active) do
        lows[#lows + 1] =
          { label = "túnel " .. (t.tunnel.name or key), url = ("localhost:%d"):format(t.tunnel["local"]) }
      end
      if package.loaded["custom.web.live_server"] and require("custom.web.live_server").port then
        lows[#lows + 1] =
          { label = "Live Server", url = ("localhost:%d"):format(require("custom.web.live_server").port) }
      end

      local function draw(scan)
        if mine ~= gen or not (view and api.nvim_buf_is_valid(view.buf)) then
          return
        end
        lines, items, hl = {}, {}, {}
        local counts = { alto = 0, medio = 0, baixo = #lows }
        for _, e in ipairs(mine_items) do
          counts[e.risk] = counts[e.risk] + 1
        end
        if scan then
          for _ in ipairs(scan.ports) do
            counts.medio = counts.medio + 1
          end
          for _, c in ipairs(scan.containers) do
            if c.public then
              counts.medio = counts.medio + 1
            end
          end
          if scan.ssh and scan.ssh.on and not Registro.items["ssh-local"] then
            counts[Varredura.risk_of_ssh(scan.ssh)] = counts[Varredura.risk_of_ssh(scan.ssh)] + 1
          end
        end
        add(
          ("  %s %d alto   %s %d médio   %s %d baixo%s"):format(
            HIGH,
            counts.alto,
            MED,
            counts.medio,
            LOW,
            counts.baixo,
            scan and "" or "   … verificando"
          ),
          nil,
          "Comment"
        )

        title("ABERTO PELO NEOVIM (fecha no prazo, perguntando antes)")
        if #mine_items == 0 and #lows == 0 then
          add("    nada — compartilhar pasta/app: e · SSH deste PC: h", nil, "Comment")
        end
        for _, e in ipairs(mine_items) do
          local left = Registro.remaining(e)
          local when = left and ("fecha em " .. Registro.human(left)) or "sem prazo"
          if e.hits then
            when = when .. " · " .. e.hits .. " acesso(s)"
          end
          local aud = e.audience .. (e.method and (" · " .. e.method) or "")
          row(Registro.icons[e.risk], e.label, aud, e.url or "", when, { kind = "mine", e = e }, HL[e.risk])
        end
        for _, l in ipairs(lows) do
          row(LOW, l.label, "só este PC", l.url, "fecha ao sair", nil, "Comment")
        end

        title("NESTE PC, ABERTO POR FORA DO NEOVIM")
        if not scan then
          add("    verificando…", nil, "Comment")
        else
          local any = false
          if scan.err then
            any = true
            add("    ⚠ " .. scan.err, nil, "DiagnosticWarn")
          end
          for _, e in ipairs(scan.ports) do
            any = true
            row(
              MED,
              ("%s (porta %d)"):format(Varredura.port_label(e), e.port),
              "rede local",
              table.concat(e.addrs, ", "),
              e.age and ("há " .. Registro.human(e.age)) or "",
              { kind = "port", port = e },
              e.age and e.age > Registro.config.long_running and "DiagnosticWarn" or nil
            )
          end
          for _, c in ipairs(scan.containers) do
            any = true
            row(
              c.public and MED or LOW,
              "container " .. c.name,
              c.public and "rede" or "só este PC",
              c.ports ~= "" and c.ports or "sem portas",
              c.age,
              { kind = "container", c = c },
              c.public and "DiagnosticWarn" or "Comment"
            )
          end
          if scan.ssh and scan.ssh.on and not Registro.items["ssh-local"] then
            any = true
            local r = Varredura.risk_of_ssh(scan.ssh)
            row(
              Registro.icons[r],
              "SSH deste PC (sistema)",
              "rede",
              (
                scan.ssh.password and "aceita SENHA"
                or scan.ssh.password == false and "só chave"
                or "aceita senha? não deu para ver"
              )
                .. (scan.ssh.port ~= 22 and scan.ssh.port and (" · porta " .. scan.ssh.port) or ""),
              "h desliga/endurece",
              { kind = "ssh" },
              HL[r]
            )
          end
          if not any then
            add(("  %s nada aberto na rede por outros programas"):format(OK), nil, "DiagnosticOk")
          end
        end

        title("TECLAS")
        local keys = {
          "x fechar (do Neovim)",
          "+ mais 30 min",
          "X fechar tudo do Neovim",
          "K encerrar processo/parar container",
          "e compartilhar pasta/app",
          "h SSH deste PC",
          "y copiar endereço",
          "a atualizar sozinho",
          "? ajuda",
        }
        local line, max = "   ", width() - 4
        for _, k in ipairs(keys) do
          local piece = (line == "   " and "" or " · ") .. k
          if vim.fn.strdisplaywidth(line .. piece) > max then
            add(line, nil, "Comment")
            line, piece = "   ", k
          end
          line = line .. piece
        end
        add(line, nil, "Comment")
        set(lines, items, hl)
      end
      draw(nil)
      Varredura.scan(draw)
    end,
    keys = {
      {
        "x",
        function(it, v)
          if it and it.kind == "mine" then
            Registro.close(it.e.id, "fechado por você")
            vim.defer_fn(v.refresh, 300)
          elseif it and it.kind == "ssh" then
            EstePC.ssh_disable(v.refresh)
          else
            notify("x fecha o que o Neovim abriu; para processos/containers use K")
          end
        end,
        "fechar",
      },
      {
        "+",
        function(it, v)
          if it and it.kind == "mine" then
            local e = it.e
            local left = Registro.remaining(e)
            if not left then
              return notify(e.label .. " já está sem prazo: não há o que estender")
            end
            -- prazo já vencido: conta a partir de agora
            e.ttl = os.time() - e.started + math.max(left, 0) + 30 * 60
            v.refresh()
          end
        end,
        "+30 min",
      },
      {
        "X",
        function(_, v)
          vim.ui.select(
            { "Sim, fechar tudo que o Neovim abriu", "Não" },
            { prompt = "Fechar todos os compartilhamentos?" },
            function(c)
              if c and c:find("^Sim") then
                Registro.close_all()
                v.refresh()
              end
            end
          )
        end,
        "fechar tudo",
      },
      {
        "K",
        function(it, v)
          if it and it.kind == "port" and not it.port.pid then
            notify(
              ("A porta %d é de outro usuário ou do sistema: só o administrador vê e encerra (sudo ss -tlnp)"):format(
                it.port.port
              ),
              vim.log.levels.WARN
            )
          elseif it and it.kind == "port" then
            local p = it.port
            if
              vim.fn.confirm(("Encerrar %s (PID %d, porta %d)?"):format(p.proc, p.pid, p.port), "&Sim\n&Não", 2) == 1
            then
              local ok, err = O.terminate(p.pid, p.proc)
              notify(
                ok and ("Encerrado: " .. p.proc) or ("Não encerrei %s: %s"):format(p.proc, err),
                ok and vim.log.levels.INFO or vim.log.levels.ERROR
              )
              vim.defer_fn(v.refresh, 500)
            end
          elseif it and it.kind == "container" then
            if vim.fn.confirm("Parar o container " .. it.c.name .. "?", "&Sim\n&Não", 2) == 1 then
              vim.system(
                { "docker", "stop", it.c.name },
                { text = true },
                vim.schedule_wrap(function(res)
                  local ok = res.code == 0
                  notify(
                    ok and ("Parado: " .. it.c.name) or (res.stderr or ""),
                    ok and vim.log.levels.INFO or vim.log.levels.ERROR
                  )
                  v.refresh()
                end)
              )
            end
          elseif it and it.kind == "ssh" then
            EstePC.ssh_disable(v.refresh)
          end
        end,
        "encerrar",
      },
      {
        "y",
        function(it)
          local url = it and it.e and it.e.url
          if url then
            vim.fn.setreg("+", url)
            notify("Copiado: " .. url)
          end
        end,
        "copiar",
      },
      {
        "e",
        function()
          require("custom.servidores.compartilhar").open()
        end,
        "compartilhar",
      },
      {
        "h",
        function()
          EstePC.local_ssh()
        end,
        "SSH",
      },
      {
        "?",
        function()
          require("custom.servidores.executar_com_previa").explain("Segurança — ajuda", HELP)
        end,
        "ajuda",
      },
    },
  })
end

return M
