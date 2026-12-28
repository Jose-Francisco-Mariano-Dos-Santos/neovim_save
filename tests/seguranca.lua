-- Segurança: prazos do que o Neovim abriu (lua/custom/servidores/seguranca/)
local H = ...
local ok, section, wait, user = H.ok, H.section, H.wait, H.user
local Registro = require("custom.servidores.seguranca.acessos_abertos")
section("Cenários: prazo vencido")

local closed = {}
local function item(id, ttl)
  return Registro.register({
    id = id,
    label = "pasta " .. id,
    audience = "rede local",
    risk = "medio",
    started = os.time() - 100,
    ttl = ttl,
    close = function()
      closed[id] = true
    end,
  })
end

-- escolhe "Manter mais 30 min": prazo estende, não fecha
local e = item("a", 10)
local r = user({ "30 min" }, function()
  Registro.ask_expired(e)
end)
ok(
  not closed.a and Registro.items.a and Registro.remaining(e) > 25 * 60,
  "manter mais 30 min: continua aberto e o prazo cresce",
  Registro.remaining(e)
)
ok(
  r.prompts[1]:find("pasta a") and r.prompts[1]:find("Fechar"),
  "pergunta diz o que é e há quanto tempo",
  r.prompts[1]
)

-- ninguém responde: fecha sozinho no tempo
local saved = Registro.config.ask_timeout
Registro.config.ask_timeout = 1
local b = item("b", 10)
local pending_cb
user({}, function(rr)
  H.with(vim.ui, {
    select = function(_, _, cb)
      pending_cb = cb -- a pergunta fica aberta, sem resposta
    end,
  }, function()
    Registro.ask_expired(b)
    wait(function()
      return closed.b
    end, 4000)
  end)
  ok(closed.b and not Registro.items.b and rr.said("sem resposta"), "sem resposta: fecha sozinho e avisa", rr.all())
end)
Registro.config.ask_timeout = saved
-- responder depois de já ter fechado não reabre nem dá erro
local good = pcall(pending_cb, "Manter sem prazo")
ok(good and not Registro.items.b, "responder depois que já fechou: nada acontece")

-- Esc na pergunta = fechar (o seguro)
local c = item("c", 10)
user({ H.ESC }, function()
  Registro.ask_expired(c)
end)
ok(closed.c and not Registro.items.c, "Esc na pergunta: fecha (o seguro é fechar)")

Registro.unregister("a")
ok(vim.tbl_isempty(Registro.items), "registro vazio no fim")

section("Porta temporária no ufw (pasta, Live Server, receber chave)")
do
  local PT = require("custom.servidores.seguranca.porta_temporaria")
  local Exec = require("custom.servidores.executar_com_previa")
  local shown, deleted = {}, {}
  local pending_cb
  H.with(PT, {
    ufw_on = function()
      return true
    end,
  }, function()
    H.with(Exec, {
      confirm_run = function(_, _, script, cb)
        shown[#shown + 1] = script
        pending_cb = cb
      end,
      run_script = function(_, script)
        deleted[#deleted + 1] = script
      end,
    }, function()
      local h = PT.open(5500, "192.168.15.10", "teste")
      pending_cb(0) -- a pessoa confirmou e digitou a senha
      h.close()
      h.close() -- fechar de novo não repete
      local h2 = PT.open(5501, "192.168.15.10")
      h2.close() -- fechou antes da senha do sudo
      pending_cb(0)
    end)
  end)
  ok(
    shown[1] == "sudo ufw allow from 192.168.15.0/24 to any port 5500 proto tcp",
    "libera só para a rede /24 deste PC",
    shown[1]
  )
  ok(
    #deleted == 2
      and deleted[1]:find("delete allow from 192.168.15.0/24 to any port 5500")
      and deleted[2]:find("port 5501"),
    "fecha ao terminar, uma vez só, mesmo se fechou antes do sudo",
    vim.inspect(deleted)
  )
  local none = H.with(PT, {
    ufw_on = function()
      return false
    end,
  }, function()
    return PT.open(80, "192.168.15.10")
  end)
  ok(none and none.close, "sem ufw ligado: não pede nada")
end

section("ufw em outro idioma (pt_BR: Estado: ativo)")
do
  -- "ufw status" muda com o idioma e precisa de sudo: ligado/desligado vem do ufw.conf
  local bad = {}
  for _, f in ipairs(vim.fn.globpath(H.root .. "/lua", "**/*.lua", false, true)) do
    for n, l in ipairs(vim.fn.readfile(f)) do
      if l:find("Status: active", 1, true) then
        bad[#bad + 1] = vim.fn.fnamemodify(f, ":t") .. ":" .. n
      end
    end
  end
  ok(#bad == 0, "nenhuma checagem depende do texto do 'ufw status'", table.concat(bad, ", "))
  if not H.O.is_win and not H.O.is_mac then
    local script = require("custom.servidores.este_pc.servidor_ssh").ssh_enable_script("", "u", "1.2.3.4")
    -- roda o trecho do firewall com um ufw.conf de mentira e um sudo que só anota
    local fw = script:match("(if command %-v ufw.-\nfi)")
    local bin = H.tmp .. "/fakesudo"
    vim.fn.mkdir(bin, "p")
    vim.fn.writefile({ "#!/bin/sh", 'echo "SUDO $*"' }, bin .. "/sudo")
    vim.fn.writefile({ "#!/bin/sh", "true" }, bin .. "/ufw")
    vim.fn.setfperm(bin .. "/sudo", "rwxr-xr-x")
    vim.fn.setfperm(bin .. "/ufw", "rwxr-xr-x")
    vim.fn.writefile({ "# ufw", "ENABLED=yes" }, H.tmp .. "/ufw.conf")
    local code = (fw or ""):gsub("/etc/ufw/ufw%.conf", H.tmp .. "/ufw.conf")
    local out = vim
      .system({ "bash", "-c", code }, { text = true, env = { PATH = bin .. ":" .. vim.env.PATH, LANG = "pt_BR.UTF-8" } })
      :wait().stdout or ""
    ok(
      out:find("SUDO ufw allow from 192.168.0.0/16 to any port 22", 1, true),
      "ufw ligado (sistema em português): ligar o SSH libera a 22 para a rede local",
      out
    )
  end
end
