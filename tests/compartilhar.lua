-- Compartilhar pasta/app deste PC
local H = ...
local ok, section, wait, tmp, root, O, uv = H.ok, H.section, H.wait, H.tmp, H.root, H.O, vim.uv
---------------------------------------------------------------
section("Compartilhar pasta: só leitura e sem escapar da pasta")
local C = require("custom.compartilhar")
local base = tmp .. "/share"
vim.fn.mkdir(base .. "/pub/sub", "p")
vim.fn.mkdir(base .. "/fora", "p")
vim.fn.mkdir(base .. "/pub/.git", "p")
vim.fn.writefile({ "publico" }, base .. "/pub/a.txt")
vim.fn.writefile({ "sub" }, base .. "/pub/sub/b.txt")
vim.fn.writefile({ "SEGREDO" }, base .. "/pub/.env")
vim.fn.writefile({ "x" }, base .. "/pub/.git/config")
vim.fn.writefile({ "FORA" }, base .. "/fora/segredo.txt")
local links = pcall(uv.fs_symlink, base .. "/fora", base .. "/pub/link_fora", { dir = true })
-- link com nome comum apontando para um oculto DENTRO da pasta
local link_oculto = pcall(uv.fs_symlink, base .. "/pub/.env", base .. "/pub/leia.txt")
local real = uv.fs_realpath(base .. "/pub")
local s = C._serve_dir(real, "127.0.0.1", "abc123", "pub")
local url = "http://127.0.0.1:" .. s.port
local cases = {
  { "/abc123/a.txt", "200" },
  { "/abc123/", "200" },
  { "/abc123/sub/b.txt", "200" },
  { "/abc123", "301" },
  { "/a.txt", "404" },
  { "/errado/a.txt", "404" },
  { "/abc123/.env", "404" },
  { "/abc123/.git/config", "404" },
  { "/abc123/../fora/segredo.txt", "404" },
  { "/abc123/%2e%2e/fora/segredo.txt", "404" },
  { "/abc123/sub/%2E%2E/%2E%2E/fora/segredo.txt", "404" },
  { "/abc123/..%5c..%5cfora%5csegredo.txt", "404" },
  { "/abc123/C:%5cWindows%5cwin.ini", "404" },
}
if links then
  cases[#cases + 1] = { "/abc123/link_fora/segredo.txt", "404" }
end
if link_oculto and uv.fs_realpath(base .. "/pub/leia.txt") then
  cases[#cases + 1] = { "/abc123/leia.txt", "404" }
end
local pending = #cases
for _, c in ipairs(cases) do
  vim.system(
    { "curl", "-s", "--path-as-is", "-o", O.is_win and "NUL" or "/dev/null", "-w", "%{http_code}", url .. c[1] },
    { text = true },
    function(r)
      c.got = r.stdout
      pending = pending - 1
    end
  )
end
wait(function()
  return pending == 0
end, 30000)
for _, c in ipairs(cases) do
  ok(c.got == c[2], ("GET %s → %s"):format(c[1], c[2]), "obtido " .. tostring(c.got))
end
s.close()
ok(C._inside("/a/b", "/a/b/c") and not C._inside("/a/b", "/a/bc"), "contido na pasta (prefixo parecido não passa)")
if not O.is_win then
  -- cloudflared falso: primeiro a mensagem de erro (com api.trycloudflare.com), depois o link
  local fake = tmp .. "/fakebin"
  vim.fn.mkdir(fake, "p")
  vim.fn.writefile({
    "#!/bin/sh",
    'echo "$@" > "$(dirname "$0")/args"',
    [[echo 'ERR failed to request quick Tunnel: Post "https://api.trycloudflare.com/tunnel": EOF' >&2]],
    "sleep 1",
    "echo '|  https://abc-def-ghi.trycloudflare.com  |' >&2",
    "sleep 5",
  }, fake .. "/cloudflared")
  vim.fn.setfperm(fake .. "/cloudflared", "rwxr-xr-x")
  local old_path = vim.env.PATH
  vim.env.PATH = fake .. ":" .. old_path
  local got_url
  local proc = C._quick_tunnel(4321, function(u)
    got_url = u or false
  end, "localhost")
  wait(function()
    return got_url ~= nil
  end, 10000)
  pcall(proc.kill, proc, 15)
  vim.env.PATH = old_path
  local args = table.concat(vim.fn.readfile(fake .. "/args"), " ")
  ok(
    got_url == "https://abc-def-ghi.trycloudflare.com" and args:find("http://localhost:4321", 1, true),
    "link da internet: ignora api.trycloudflare.com das mensagens de erro",
    tostring(got_url) .. " · " .. args
  )
end
