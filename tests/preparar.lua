-- "Preparar servidor" (<leader>kb) numa VPS zerada com systemd, pelo mesmo
-- caminho da pessoa (menu → prévia → <CR> → terminal), e os scripts de
-- ligar/desligar o SSH deste PC (<leader>kh) rodando de verdade.
-- Só roda com: bash tests/vps.sh preparar   (precisa de internet: apt e Docker)
local H = ...
local ok, section, wait, user, ESC = H.ok, H.section, H.wait, H.user, H.ESC
local env = vim.env.NVIM_TESTE_ZERADA
section("Preparar servidor numa VPS zerada (systemd)")
if not env then
  io.stdout:write("  (pulado: rode bash tests/vps.sh preparar)\n")
  return
end
local host, port, key, known, ctr = env:match("^([^:]+):(%d+):([^:]+):([^:]+):(.+)$")
local Dados = require("custom.servidores.dados_salvos")
local Ssh = require("custom.servidores.ssh")
local Preparar = require("custom.servidores.publicar.preparar_servidor")
local Sistema = require("custom.servidores.este_pc.servidor_ssh")
Dados.config.ssh_options = { "-o", "UserKnownHostsFile=" .. known }

--- Ssh.run esperando o fim → ok, saída, erro
local function run(server, sh)
  local res
  Ssh.run(server, sh, function(...)
    res = { ... }
  end)
  wait(function()
    return res ~= nil
  end, 30000)
  return unpack(res or { false, "", "sem resposta" })
end

--- comando dentro do container (como se fosse o terminal "deste PC")
local function inside(who, sh)
  local r = vim
    .system({ "docker", "exec", "-u", who, "-w", "/home/" .. who, ctr, "bash", "-c", sh }, { text = true })
    :wait(300000)
  return r.code, (r.stdout or "") .. (r.stderr or "")
end

--- últimas linhas dos terminais abertos (para explicar uma falha)
local function terminals()
  local out = {}
  for _, b in ipairs(vim.api.nvim_list_bufs()) do
    if vim.bo[b].buftype == "terminal" then
      local ls = vim.tbl_filter(function(l)
        return l ~= ""
      end, vim.api.nvim_buf_get_lines(b, 0, -1, false))
      vim.list_extend(out, vim.list_slice(ls, math.max(1, #ls - 8)))
    end
  end
  return table.concat(out, "\n      ")
end

local root = { name = "zerada", host = host, port = tonumber(port), user = "root", key = key }

H.with_data({ servers = { root } }, function(Dd)
  local answers = {
    "1. Usuário",
    "neo", -- nome do novo usuário
    "Sim", -- "Login como neo funcionou. Usar neo daqui para frente?"
    "2. Endurecer",
    "3. Firewall",
    "Só SSH", -- a 443 fica fechada: o passo 6 precisa liberá-la
    "4. fail2ban",
    "5. Docker",
    "6. SSH também na porta 443",
    ESC, -- fecha o menu no fim
  }
  local titles = {}
  local r = user(answers, function(rr)
    Preparar.prepare(root)
    for _ = 1, 6 do
      -- a prévia do script abre; <CR> executa (como a pessoa faria)
      local shown = wait(function()
        return vim.bo.filetype == "sh" and vim.fn.maparg("<CR>", "n", false, true).buffer == 1
      end, 900000)
      if not shown then
        break
      end
      titles[#titles + 1] = vim.trim(vim.api.nvim_win_get_config(0).title[1][1])
      vim.fn.maparg("<CR>", "n", false, true).callback()
    end
    wait(function()
      return #rr.prompts >= #answers
    end, 900000)
  end)
  ok(#titles == 6, "os 6 passos mostraram a prévia e rodaram", table.concat(titles, " | "))
  for _, step in ipairs({ "Criar usuário", "Endurecer SSH", "Firewall", "fail2ban", "Docker", "SSH na porta 443" }) do
    ok(
      r.said(step .. ": concluído") or (step == "Criar usuário" and r.said("agora entra como neo")),
      "passo concluído: " .. step,
      r.all() .. "\n      " .. terminals()
    )
  end
  local neo = Dd.load().servers[1]
  ok(neo.user == "neo", "o servidor passou a entrar como neo (servers.json)", neo.user)

  -- o que ficou no servidor, conferido por uma conexão NOVA
  local good, out =
    run(neo, "sudo -n true && id -nG && sudo sshd -T | grep -E '^(passwordauthentication|permitrootlogin|port) '")
  ok(
    good and out:find("sudo") and out:find("passwordauthentication no") and out:find("permitrootlogin no"),
    "neo entra com sudo; SSH só com chave e sem root",
    out
  )
  -- (o passo 1 trocou o usuário na própria tabela do servidor: root é uma cópia nova)
  local _, _, err = run(vim.tbl_extend("force", neo, { user = "root" }), "true")
  ok(err ~= "" and err:find("PermitRootLogin"), "root não entra mais (e a mensagem explica)", err)
  local _, fw = run(neo, "sudo ufw status")
  ok(
    fw:find("Status: active")
      and fw:find("\n22/tcp")
      and fw:find(port .. "/tcp")
      and fw:find("443/tcp")
      and not fw:find("\n80/tcp"),
    "ufw ativo com a porta real do sshd (22), a de fora (" .. port .. ") e a 443 do passo 6",
    fw
  )
  local _, f2b = run(
    neo,
    "sudo fail2ban-client get sshd action iptables-multiport port 2>/dev/null || sudo grep ^port /etc/fail2ban/jail.local; sudo systemctl is-active fail2ban"
  )
  ok(f2b:find("22") and f2b:find("active"), "fail2ban ativo vigiando a porta real do SSH", f2b)
  local _, dk = run(neo, "docker compose version && docker run --rm hello-world 2>&1 | grep -m1 Hello")
  ok(dk:find("Docker Compose") and dk:find("Hello from Docker"), "Docker + Compose funcionando para neo (sem sudo)", dk)

  -- SSH pela 443 (publicada pelo container em NVIM_TESTE_ZERADA_443)
  local p443 = tonumber(vim.env.NVIM_TESTE_ZERADA_443 or "")
  if p443 then
    local g443, who443 = run(vim.tbl_extend("force", neo, { port = p443 }), "whoami; ss -tlnH | awk '{print $4}'")
    ok(
      g443 and who443:find("neo") and who443:find(":22\n") and who443:find(":443"),
      "passo 6: entra pela 443 e a 22 continua",
      who443
    )
  end

  -- o menu reconhece o que já foi feito (✓ em todos os passos)
  local facts
  Preparar.facts(neo, function(f)
    facts = f
  end)
  wait(function()
    return facts ~= nil
  end, 30000)
  ok(
    facts
      and facts.ssh_hardened
      and facts.ufw_active
      and facts.f2b_active
      and facts.compose
      and facts.ssh443
      and facts.sudo == "ok",
    "menu mostra ✓ em todos os passos",
    vim.inspect(facts)
  )
end)

---------------------------------------------------------------
section("SSH deste PC: scripts de ligar/desligar rodando de verdade (Linux)")
if H.O.is_win or H.O.is_mac then
  io.stdout:write("  (pulado: estes são os scripts do Linux)\n")
  return
end
-- chave "do celular" que vai ser autorizada
local phone = H.tmp .. "/celular"
vim.system({ "ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-C", "celular-teste", "-f", phone }):wait()
local pub = vim.trim(table.concat(vim.fn.readfile(phone .. ".pub"), ""))
local neo = { name = "zerada", host = host, port = tonumber(port), user = "neo", key = key }

local off_script = Sistema.ssh_disable_script()
local code, out = inside("neo", off_script)
local _, ss = inside("neo", "ss -tlnH")
ok(code == 0 and not ss:find(":22%s"), "desligar: nada mais escuta na porta 22", out .. "\n" .. ss)
local down = run(neo, "true")
ok(not down, "desligar: ninguém entra por SSH")

local on_script = Sistema.ssh_enable_script(pub, "neo", "127.0.0.1")
code, out = inside("neo", on_script)
_, ss = inside("neo", "ss -tlnH")
ok(code == 0 and ss:find(":22%s"), "ligar: o sshd volta a escutar na 22", out)
local _, ak = inside("neo", "cat ~/.ssh/authorized_keys")
ok(ak:find(pub, 1, true), "ligar: a chave do celular foi autorizada", ak)
local phone_srv = vim.tbl_extend("force", neo, { key = phone })
local okp, who = run(phone_srv, "whoami")
ok(okp and vim.trim(who) == "neo", "o 'celular' entra com a chave dele", who)
local _, cfg = inside("neo", "sudo sshd -T | grep -E '^(passwordauthentication|permitrootlogin|loglevel) '")
ok(
  cfg:find("passwordauthentication no") and cfg:find("permitrootlogin no") and cfg:find("loglevel VERBOSE"),
  "ligar: só chave, sem root, log com a impressão digital",
  cfg
)
local _, ufw = inside("neo", "sudo ufw status")
ok(ufw:find("192.168.0.0/16") and ufw:find("172.16.0.0/12"), "ufw ativo: SSH liberado só para a rede local", ufw)
-- de novo (idempotente): não duplica a chave nem falha
code = inside("neo", on_script)
_, ak = inside("neo", "grep -c celular-teste ~/.ssh/authorized_keys")
ok(code == 0 and vim.trim(ak) == "1", "ligar de novo não duplica a chave", ak)

-- "Endurecer" com o SSH já no ar aceitando senha: a senha tem de parar de valer na hora
--- jeitos de entrar que o sshd em execução oferece ("publickey,password")
local function methods()
  local r = vim
    .system({
      "ssh",
      "-o",
      "PreferredAuthentications=none",
      "-o",
      "PubkeyAuthentication=no",
      "-o",
      "UserKnownHostsFile=" .. known,
      "-p",
      port,
      "neo@" .. host,
      "true",
    }, { text = true })
    :wait(20000)
  return (r.stderr or ""):match("denied %((.-)%)") or r.stderr
end
local conf = "/etc/ssh/sshd_config.d/00-endurecer.conf"
inside("neo", ("echo 'PasswordAuthentication yes' | sudo tee %s >/dev/null; sudo systemctl reload ssh"):format(conf))
local before = methods()
code, out = inside("neo", (Sistema.ssh_enable_script("", "neo", "127.0.0.1", { ligado = true })))
local after = methods()
ok(
  code == 0 and before:find("password") and after == "publickey",
  "endurecer com o SSH no ar: o servidor deixa de oferecer senha na hora",
  ("antes %s · depois %s · %s"):format(before, after, out)
)
ok((run(phone_srv, "true")), "endurecer: quem tem a chave continua entrando")
