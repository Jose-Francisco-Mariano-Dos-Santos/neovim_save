-- SSH deste PC: chave recebida e tela de chaves autorizadas
local H = ...
local ok, section, wait, tmp, root, O, uv = H.ok, H.section, H.wait, H.tmp, H.root, H.O, vim.uv
local Sistema = require("custom.servidores.este_pc.sistema")
---------------------------------------------------------------
section("Chave SSH: conferida antes de gravar")
-- chave ed25519 de teste (32 bytes 0x01..0x20)
local blob = "\0\0\0\11ssh-ed25519\0\0\0\32"
for i = 1, 32 do
  blob = blob .. string.char(i)
end
local b64 = vim.base64.encode(blob)
local good = "ssh-ed25519 " .. b64 .. " u0_a1@localhost"
local k = Sistema.parse_pubkey(good)
local expect_fp = "SHA256:" .. vim.base64.encode(vim.text.hexdecode(vim.fn.sha256(blob))):gsub("=+$", "")
ok(
  k and k.line == good and k.comment == "u0_a1@localhost" and k.fingerprint == expect_fp,
  "chave válida",
  vim.inspect(k)
)
local wrapped = Sistema.parse_pubkey("ssh-ed25519 " .. b64:sub(1, 30) .. "\n" .. b64:sub(31) .. " u0_a1@localhost\n")
ok(wrapped and wrapped.line == good, "chave quebrada em duas linhas (colagem) é juntada")
local typo = good:gsub("C", "#", 1)
ok(Sistema.parse_pubkey(typo) == nil, "caractere trocado (C → #) é recusado")
ok(Sistema.parse_pubkey("ssh-ed25519 " .. b64:sub(1, -6) .. " x") == nil, "chave cortada é recusada")
ok(Sistema.parse_pubkey("-----BEGIN OPENSSH PRIVATE KEY-----\nabc") == nil, "chave privada é recusada")
local other = "ssh-rsa " .. vim.base64.encode("\0\0\0\7ssh-rsa\0\0\0\1\3\0\0\0\1\5") .. " ana@pc"
local old_same = "ssh-ed25519 " .. vim.base64.encode(blob:sub(1, -2) .. "\255") .. " u0_a1@localhost"
local lines, removed, present = Sistema.authorized_keys_update({
  "# minhas chaves",
  typo,
  other,
  old_same,
  "",
}, k)
ok(
  vim.deep_equal(lines, { "# minhas chaves", other, "", good }) and #removed == 2 and not present,
  "authorized_keys: tira a ilegível e a antiga do mesmo aparelho, mantém o resto",
  vim.inspect(lines)
)
local again, removed2, present2 = Sistema.authorized_keys_update(lines, k)
ok(vim.deep_equal(again, lines) and #removed2 == 0 and present2, "chave já autorizada não é duplicada")
---------------------------------------------------------------
section("Chaves SSH autorizadas")
do
  local CH = require("custom.servidores.este_pc.chaves")
  local good_line = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKYli3ADvIELA6NOW2LubNEZlW5U+irqwA4fawWYKTsF u0_a423@localhost"
  local broken = "ssh-ed25519 AAAAC#NzaC1lZDI1NTE5AAAAKYli3ADvIELA6NOW2LubNEZlW5U+irqwA4fawWYKTsF u0_a423@localhost"
  local restricted = 'from="192.168.0.0/16" ' .. good_line
  local es = CH.parse(CH.split(broken .. "\r\n# comentário\n\n" .. restricted .. "\n"))
  ok(
    #es == 4 and es[1].kind == "broken" and es[2].kind == "other" and es[3].kind == "other" and es[4].kind == "key",
    "lê chave, linha quebrada, comentário e linha vazia",
    vim.inspect(vim.tbl_map(function(e)
      return e.kind
    end, es))
  )
  ok(
    es[4].options == 'from="192.168.0.0/16"'
      and es[4].key.fingerprint == "SHA256:uzbDorQhNRU29oE8UkBP3IEyBHlHDlCXIqCv0k2nHzk",
    "chave com restrição: impressão digital igual ao ssh-keygen",
    es[4].key and es[4].key.fingerprint
  )
  local renamed = CH.renamed(es[4], "celular")
  ok(
    renamed:match('^from="192.168.0.0/16" ssh%-ed25519 %S+ celular$') ~= nil,
    "renomear mantém a restrição",
    renamed
  )
  ok(CH.join({}) == "" and CH.join({ "a", "b" }) == "a\nb\n", "arquivo vazio fica vazio; senão termina com \\n")
  -- o script do servidor, rodado aqui num HOME temporário (Linux/macOS)
  if not O.is_win then
    local home = tmp .. "/home-srv"
    vim.fn.mkdir(home .. "/.ssh", "p")
    vim.fn.writefile({ "A", "B" }, home .. "/.ssh/authorized_keys")
    local function run(old, new)
      return vim.system({ "bash", "-c", CH.remote_script(old, new) }, { env = { HOME = home }, text = true }):wait()
    end
    local r1 = run("A\nB\n", "B\n")
    local r2 = run("OUTRO\n", "X\n")
    ok(
      r1.code == 0
        and r2.code == 3
        and vim.deep_equal(vim.fn.readfile(home .. "/.ssh/authorized_keys"), { "B" })
        and vim.deep_equal(vim.fn.readfile(home .. "/.ssh/authorized_keys.bak-nvim"), { "A", "B" }),
      "servidor: grava com cópia; se mudou por fora, não grava",
      (r1.stderr or "") .. (r2.stderr or "")
    )
  end
end

---------------------------------------------------------------
section("Cenários: chave do outro aparelho")
local ESC, user = H.ESC, H.user
local EstePC = require("custom.servidores.este_pc")
local Receber = require("custom.servidores.este_pc.receber_chave")
do
  -- colar uma chave quebrada: explica e pergunta de novo; colar a boa: confirma
  local got
  local r = user({ "Colar", good:gsub("C", "#", 1), good, 1 }, function()
    EstePC.ask_key(function(key)
      got = key
    end)
  end)
  ok(
    r.said("Chave recusada") and got and got.fingerprint == expect_fp and r.prompts[3]:find("✗"),
    "colar chave quebrada: explica e pergunta de novo (com o motivo no título)",
    r.all() .. " · " .. vim.inspect(r.prompts)
  )
  r = user({ "Colar", ESC }, function()
    EstePC.ask_key(function()
      got = "chamou"
    end)
  end)
  ok(got ~= "chamou", "Esc ao colar: cancela")
end

-- receber por curl (servidor HTTP de verdade na rede local)
if O.lan_ip() and vim.fn.executable("curl") == 1 then
  local keyfile = tmp .. "/id_teste.pub"
  vim.fn.writefile({ good }, keyfile)
  local badfile = tmp .. "/quebrada.pub"
  vim.fn.writefile({ typo }, badfile)
  local got
  local r = user({ 1 }, function(rr)
    Receber.receive_key(function(key)
      got = key
    end)
    -- a URL aparece na janela
    local url
    for _, l in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do
      url = url or l:match("(http://%S+)")
    end
    -- assíncrono: o servidor HTTP é deste mesmo Neovim e precisa do loop livre para responder
    local function curl(args)
      local out
      vim.system(vim.list_extend({ "curl", "-s", "-w", "\n%{http_code}" }, args), { text = true }, function(res)
        out = res.stdout or ""
      end)
      wait(function()
        return out ~= nil
      end, 10000)
      return out
    end
    local wrong = url and curl({ "-T", keyfile, (url:gsub("/%x+$", "/errado")) })
    local get = url and curl({ url })
    local bad = url and curl({ "-T", badfile, url })
    wait(function()
      return rr.said("Chave recusada")
    end, 5000)
    local fine = url and curl({ "-T", keyfile, url })
    wait(function()
      return got ~= nil
    end, 5000)
    ok(url ~= nil, "janela mostra o comando curl com o endereço", url)
    ok(wrong and wrong:find("não encontrado") and wrong:find("404$") and get and get:find("404$"), "código errado ou GET: 404 não encontrado", (wrong or "") .. " · " .. (get or ""))
    ok(bad and bad:find("400$") and bad:find("recusada"), "chave quebrada: o curl diz por quê (400)", bad)
    ok(fine and fine:find("200$") and got and got.fingerprint == expect_fp, "chave boa: recebida e confirmada", fine)
  end)
  ok(r.said("Chave recusada"), "PC também avisa da chave quebrada", r.all())
else
  io.stdout:write("  (receber chave pulado: sem IP de rede local ou sem curl)\n")
end

if not O.is_win and vim.fn.executable("bash") == 1 then
  local script = Sistema.ssh_enable_script(good, "ana", "192.168.0.10")
  local r = vim.system({ "bash", "-n" }, { stdin = script }):wait()
  ok(r.code == 0, "script de ligar o SSH sem erro de sintaxe (bash -n)", r.stderr)
  r = vim.system({ "bash", "-n" }, { stdin = (Sistema.ssh_disable_script()) }):wait()
  ok(r.code == 0, "script de desligar o SSH sem erro de sintaxe (bash -n)", r.stderr)
end
