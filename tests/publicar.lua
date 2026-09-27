-- Publicar/deploy em servidor
local H = ...
local ok, section, wait, tmp, root, O, uv = H.ok, H.section, H.wait, H.tmp, H.root, H.O, vim.uv
local Preparar = require("custom.servidores.publicar.preparar")
local Publicar = require("custom.servidores.publicar")
local Stack = require("custom.servidores.publicar.stack")
local ui = require("custom.base.ui")
local files = Stack.stack_files(
  { server = "vps", proxy = "caddy", email = "", postgres = true, redis = true, cloudflared = false },
  {
    { name = "api", mode = "docker", port = 3000, publish = { mode = "sslip", domain = "api.1-2-3-4.sslip.io" } },
  }
)
ok(
  files["compose.yaml"]:find("postgres:") and files["Caddyfile"]:find("reverse_proxy 127.0.0.1:3000"),
  "stack de containers (compose + Caddy)"
)
vim.fn.mkdir(tmp .. "/site", "p")
vim.fn.writefile({ "<h1>oi</h1>" }, tmp .. "/site/index.html")
ok(Publicar.project_kind(tmp .. "/site") == "static", "site só com index.html é reconhecido (Dockerfile estático)")
-- sem .git/Dockerfile, o projeto é a pasta do index.html aberto, não a pasta onde o Neovim abriu
vim.fn.mkdir(tmp .. "/site/css", "p")
vim.fn.writefile({ "h1{}" }, tmp .. "/site/css/a.css")
vim.cmd.edit(vim.fn.fnameescape(tmp .. "/site/css/a.css"))
ok(
  -- realpath dos dois lados: no macOS a pasta temporária é /var → /private/var
  vim.uv.fs_realpath(Publicar.project_root()) == vim.uv.fs_realpath(tmp .. "/site"),
  "projeto = pasta do index.html",
  Publicar.project_root()
)
vim.cmd("bwipeout!")
ok(
  Publicar.app_name("/x/Área de Trabalho") == "area-de-trabalho" and Publicar.app_name("/x/Web") == "web",
  "nome da app sem acento"
)
ok(
  ui.valid_port("8080") == 8080
    and not ui.valid_port("abc")
    and not ui.valid_port("70000")
    and not ui.valid_port("80", 1024),
  "porta validada"
)
local ipf = Stack.stack_files(
  { server = "s" },
  { { name = "web", mode = "docker", port = 8080, publish = { mode = "ip", public_port = 18081 } } }
)
ok(ipf["compose.yaml"]:find('"0.0.0.0:18081:8080"', 1, true), "publicar por IP:porta mapeia a porta pública")
ok(
  require("custom.servidores.ssh")
    .ssh_error_hint({ user = "root", host = "1.2.3.4" }, "Permission denied (publickey)")
    :find("PermitRootLogin"),
  "dica quando o servidor recusa root"
)
local us = Preparar.user_script({ root = true }, "deploy")
ok(
  us:find("getent group sudo", 1, true) and us:find('^sudo%(%) { "%$@"; }'),
  "criar usuário como root mantém 'getent group sudo'",
  us
)
local sd = Publicar.systemd_script({ name = "api", port = 3000, exec = "node app.js --port $PORT --x 50%" })
ok(
  sd:find("--port \\$PORT", 1, true) and sd:find("50%%", 1, true),
  "comando systemd chega intacto ($ escapado, % dobrado)",
  sd
)
local apps2 = {
  { name = "api", mode = "docker", port = 3000, publish = { mode = "sslip", domain = "api.1-2-3-4.sslip.io" } },
  { name = "web", mode = "docker", port = 8080, publish = { mode = "ip", public_port = 18081 } },
}
local ds = Stack.stack_script(
  { server = "vps", proxy = "caddy", email = "" },
  apps2,
  { build = "api", check = apps2[1] }
)
ok(
  ds:find("$DC build api", 1, true)
    and ds:find("$DC up -d --remove-orphans $SVCS", 1, true)
    and not ds:find("up -d --remove-orphans --build", 1, true),
  "deploy constrói a app e sobe o stack inteiro (o proxy sobe já no 1º deploy)",
  ds
)
ok(
  ds:find("until no_ar 3000", 1, true)
    and ds:find("exit 1", 1, true)
    and ds:find("--resolve 'api.1-2-3-4.sslip.io:80:127.0.0.1'", 1, true),
  "deploy confere se a app e o proxy respondem"
)
ok(
  Stack.local_port(apps2[2]) == 18081 and Stack.local_port(apps2[1]) == 3000,
  "porta conferida no servidor (IP:porta = a pública)"
)
ok(
  ds:find('iptables -C INPUT -p tcp --dport "$1" -m conntrack --ctstate NEW -j ACCEPT', 1, true),
  "iptables confere a mesma regra que insere (não duplica)"
)
if vim.fn.executable("bash") == 1 and not O.is_win then
  local sdeploy = Publicar.systemd_script({ name = "api", port = 3000, exec = "npm start" })
    .. "\n"
    .. Stack.stack_script({ server = "vps", proxy = "nginx", email = "a@b.c" }, apps2, { check = apps2[2] })
  local r = vim.system({ "bash", "-n" }, { stdin = ds .. "\n" .. sdeploy }):wait()
  ok(r.code == 0, "scripts de deploy sem erro de sintaxe (bash -n)", r.stderr)
end
ok(
  Publicar.public_hint(apps2[2], { host = "192.168.0.9" }):find("rede local")
    and Publicar.public_hint(apps2[2], { host = "1.2.3.4" }):find("Security List")
    and Publicar.public_hint(apps2[1], { host = "1.2.3.4" }, 60):find("certificado"),
  "dica quando o endereço público não responde"
)
-- conferência "no ar" deste PC contra um servidor HTTP de verdade (local)
local srv_http = uv.new_tcp()
srv_http:bind("127.0.0.1", 0)
srv_http:listen(8, function()
  local c = uv.new_tcp()
  srv_http:accept(c)
  c:read_start(function(_, data)
    if data then
      c:write("HTTP/1.0 200 OK\r\nContent-Length: 2\r\n\r\nok", function()
        c:close()
      end)
    end
  end)
end)
local hport = srv_http:getsockname().port
local live
Publicar.check_public(
  { name = "web", mode = "docker", port = hport, publish = { mode = "ip", public_port = hport } },
  { host = "127.0.0.1" },
  function(good)
    live = good
  end
)
wait(function()
  return live ~= nil
end, 20000)
srv_http:close()
ok(live == true, "deploy confere deste PC que o endereço público responde", tostring(live))

---------------------------------------------------------------
section("Cenários: assistente de publicar (erros simples)")
do
  local user, ESC = H.user, H.ESC
  local Publicar = require("custom.servidores.publicar")
  local proj = tmp .. "/Meu Site"
  vim.fn.mkdir(proj, "p")
  vim.fn.writefile({ "<h1>oi</h1>" }, proj .. "/index.html")
  vim.cmd.edit(vim.fn.fnameescape(proj .. "/index.html"))
  H.with_data({
    servers = { { name = "vps", host = "1.2.3.4", port = 2222, user = "deploy" } },
    deploys = { { name = "web", server = "vps", dir = "/outro/projeto", mode = "docker", port = 8080 } },
  }, function(Dd)
    local r = user({
      "Meu Site", -- nome inválido → pergunta de novo
      "web", -- válido, mas já existe em vps (outro projeto) → pergunta de novo
      "vps",
      "web-2",
      "Container",
      "abc", -- porta inválida → pergunta de novo
      "8080",
      "IP:porta",
      "2222", -- porta do SSH → pergunta de novo
      "8081",
      "Não", -- primeiro deploy agora?
    }, function()
      Publicar.project()
    end)
    local mine = vim.tbl_filter(function(d)
      return d.name == "web-2"
    end, Dd.load().deploys)[1]
    ok(
      r.said("Nome inválido")
        and r.said("Já existe a app web")
        and r.said("Porta inválida")
        and r.said("é a do SSH"),
      "nome inválido, nome repetido no servidor, porta com letras e porta do SSH: explicam e perguntam de novo",
      r.all()
    )
    ok(
      mine and mine.port == 8080 and mine.publish.public_port == 8081 and #Dd.load().deploys == 2,
      "deploy salvo sem sobrescrever a app de outro projeto",
      vim.inspect(Dd.load().deploys)
    )
    ok(
      r.left == 0,
      "todas as respostas foram usadas (nenhuma pergunta a mais ou a menos)",
      r.left .. " sobrando · " .. vim.inspect(r.prompts)
    )
  end)
  vim.cmd("bwipeout!")
  ok(
    Publicar.check_domain("https://api.site.com.br/x")
      and not Publicar.check_domain("1.2.3.4")
      and not Publicar.check_domain("meu site.com")
      and not Publicar.check_domain("localhost"),
    "domínio: aceita colado com https://, recusa IP, espaço e nome sem ponto"
  )
end

section("Publicar: reconhece Python e Laravel")
do
  local P = require("custom.servidores.publicar")
  local py = H.tmp .. "/py-fastapi"
  vim.fn.mkdir(py .. "/app", "p")
  vim.fn.writefile({ "fastapi==0.141.1", "uvicorn" }, py .. "/requirements.txt")
  vim.fn.writefile({ "" }, py .. "/app/main.py")
  local kind, port = P.project_kind(py)
  H.ok(kind == "python" and port == 8000, "requirements.txt → Python (porta 8000)", tostring(kind))
  H.ok(
    P.python_cmd(py, 8000):find('"app.main:app"', 1, true),
    "FastAPI em app/main.py → uvicorn app.main:app",
    P.python_cmd(py, 8000)
  )
  local dj = H.tmp .. "/py-django"
  vim.fn.mkdir(dj .. "/meusite", "p")
  vim.fn.writefile({ "django", "gunicorn" }, dj .. "/requirements.txt")
  vim.fn.writefile({ "" }, dj .. "/manage.py")
  vim.fn.writefile({ "" }, dj .. "/meusite/wsgi.py")
  H.ok(
    P.python_cmd(dj, 8000):find('"meusite.wsgi"', 1, true),
    "Django → gunicorn <projeto>.wsgi",
    P.python_cmd(dj, 8000)
  )
  local lv = H.tmp .. "/laravel"
  vim.fn.mkdir(lv, "p")
  for _, f in ipairs({ "artisan", "composer.json", "package.json" }) do
    vim.fn.writefile({ "" }, lv .. "/" .. f)
  end
  H.ok(P.project_kind(lv) == "laravel", "artisan + composer.json → Laravel (mesmo com package.json do Vite)")
end
