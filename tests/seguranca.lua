-- Segurança: prazos do que o Neovim abriu (lua/custom/servidores/seguranca/)
local H = ...
local ok, section, wait, user = H.ok, H.section, H.wait, H.user
local Registro = require("custom.servidores.seguranca.registro")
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
ok(r.prompts[1]:find("pasta a") and r.prompts[1]:find("Fechar"), "pergunta diz o que é e há quanto tempo", r.prompts[1])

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
