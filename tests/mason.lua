-- Máquina nova de verdade: abre o Neovim com tela e o Mason vazio, espera ele instalar tudo
-- sozinho e confere, num arquivo de cada linguagem, se o servidor liga, se formata e se avisa.
-- Baixa ~1,5 GB: não entra no tests/run.lua. Roda no workflow `mason` (Linux, macOS e Windows).
--
--   nvim --headless "+Lazy! restore" +qa      (com os XDG_* apontando para uma pasta vazia)
--   nvim -l tests/mason.lua [linguagem ...]
--
-- Este processo só comanda: um segundo Neovim, com a config inteira, é aberto por RPC com
-- `nvim_ui_attach`. Para a config, isso é igual a um terminal, em qualquer sistema.
local uv = vim.uv
local only = {}
for _, id in ipairs(arg or {}) do
  only[id] = true
end
local fails, total = {}, 0
local function ok(cond, name, detail)
  total = total + 1
  local text = name .. ((cond or detail == nil or detail == "") and "" or ": " .. tostring(detail))
  io.stdout:write((cond and "  ok    " or "  FALHA ") .. text .. "\n")
  io.stdout:flush()
  if not cond then
    fails[#fails + 1] = text
  end
  return cond
end

---------------------------------------------------------------
-- Um arquivo por linguagem. avisa = tem um erro que alguém tem de apontar;
-- forma = está fora do estilo, então formatar tem de mudar o texto
---------------------------------------------------------------
local samples = {
  { "lua", "a.lua", "local a  =  1\nprint(b)\n", avisa = true, forma = true },
  { "shell", "a.sh", "#!/bin/bash\necho $x\nif [ $y = 1 ];then\necho a\nfi\n", avisa = true, forma = true },
  { "json", "a.json", '{"a":1,\n"b":[1,2]}\n', forma = true },
  {
    "yaml",
    ".github/workflows/ci.yml",
    "on: push\njobs:\n  a:\n    runs-on: ubuntu-latst\n    steps:\n      - run: echo\n",
    avisa = true,
  },
  { "toml", "a.toml", "a   = 1\n", forma = true },
  { "web", "a.ts", 'const  a: number = "x";\nexport { a };\n', avisa = true, forma = true },
  { "html", "a.html", "<div><p>oi</p>\n\n\n\n</div>\n", forma = true },
  { "css", "a.css", "a{color:red;colr:x}\n", avisa = true, forma = true },
  { "cpp", "a.cpp", "int main(){int x; return y;}\n", avisa = true, forma = true },
  { "cmake", "CMakeLists.txt", "project(x)\nIF(A)\nendif()\n", avisa = true, forma = true },
  { "sql", "a.sql", "select a from b where c=1\n", avisa = true, forma = true },
  { "svelte", "a.svelte", '<script lang="ts">let a:number="x"</script>\n<p>{a}</p>\n', forma = true },
  { "angular", "ng/b.ts", "export const a = 1;\n", com = { ["ng/angular.json"] = "{}\n" } },
  { "python", "a.py", 'import os\nx:int="a"\n', avisa = true, forma = true },
  {
    "go",
    "go/a.go",
    "package main\n\nfunc main(){ var x int }\n",
    avisa = true,
    forma = true,
    com = { ["go/go.mod"] = "module x\n\ngo 1.22\n" },
  },
  {
    "rust",
    "rs/src/main.rs",
    "fn main(){let x:i32=1;}\n",
    forma = true,
    com = { ["rs/Cargo.toml"] = '[package]\nname = "x"\nversion = "0.1.0"\nedition = "2021"\n' },
  },
  { "zig", "a.zig", "const a=1;\n", forma = true },
  {
    "java",
    "java/A.java",
    'public class A { int x="b"; }\n',
    avisa = true,
    com = {
      ["java/pom.xml"] = "<project><modelVersion>4.0.0</modelVersion><groupId>x</groupId><artifactId>x</artifactId><version>1</version></project>\n",
    },
  },
  { "php", "php/a.php", "<?php\nfunction f(int $a){return $b;}\n", avisa = true, forma = true },
  { "docker", "Dockerfile", "FROM ubuntu\nRUN cd /x\n", avisa = true },
  { "terraform", "tf/a.tf", 'resource "a" "b" {\nx=1\n}\n', forma = true },
  {
    "helm",
    "helm/templates/a.yaml",
    "a: {{ .Values.a }}\n",
    com = { ["helm/Chart.yaml"] = "apiVersion: v2\nname: x\nversion: 0.1.0\n" },
  },
  { "r", "a.r", "x<-1\n", forma = true },
  { "julia", "a.jl", "x = 1\n" },
  { "markdown", "a.md", "# A\n\n[x](nao.md)\n", avisa = true },
  {
    "vue",
    "vue/a.vue",
    '<script setup lang="ts">\nconst a:number="x"\n</script>\n<template><p>{{ a }}</p></template>\n',
    avisa = true,
    forma = true,
    com = { ["vue/package.json"] = '{ "name": "x", "private": true }\n' },
  },
  { "blade", "a.blade.php", "<div>@if($a)\nx\n@endif</div>\n", forma = true },
  { "xml", "a.xml", "<a><b></a>\n", avisa = true },
  {
    "kotlin",
    "kt/a.kt",
    "fun main(){ val x=1 }\n",
    avisa = true,
    forma = true,
    com = { ["kt/settings.gradle.kts"] = 'rootProject.name = "x"\n' },
  },
  { "prisma", "a.prisma", "model A {\n id Int\n}\n", avisa = true, forma = true },
  { "glsl", "a.glsl", "void main(){int x=1;}\n", forma = true },
  { "asm", "a.asm", "mov eax, 1\n" },
}

local dir = vim.fs.normalize(vim.fn.tempname())
vim.fn.mkdir(dir .. "/.git", "p")
dir = vim.fs.normalize(uv.fs_realpath(dir)) -- no macOS a pasta temporária é um link
local function write(name, text)
  vim.fn.mkdir(vim.fs.dirname(dir .. "/" .. name), "p")
  vim.fn.writefile(vim.split(text, "\n"), dir .. "/" .. name, "b")
end
for _, s in ipairs(samples) do
  write(s[2], s[3])
  for name, text in pairs(s.com or {}) do
    write(name, text)
  end
end

---------------------------------------------------------------
-- O Neovim de verdade, com tela
---------------------------------------------------------------
local child = vim.fn.jobstart(
  { vim.v.progpath, "--embed", "-i", "NONE", "-n", "--cmd", "set nomore", dir .. "/a.lua" },
  { rpc = true, cwd = dir }
)
assert(child > 0, "o segundo Neovim não abriu")
vim.rpcrequest(child, "nvim_ui_attach", 180, 50, { rgb = true })

--- roda no Neovim aberto; uma mensagem que espera tecla travaria a conversa
local function call(code, ...)
  for _ = 1, 50 do
    if not vim.rpcrequest(child, "nvim_get_mode").blocking then
      break
    end
    vim.rpcrequest(child, "nvim_input", "<CR>")
    vim.wait(100)
  end
  return vim.rpcrequest(child, "nvim_exec_lua", code, { ... })
end
--- espera `fn` devolver algo verdadeiro
local function wait(seconds, fn)
  local value
  vim.wait(seconds * 1000, function()
    value = fn()
    return value and true or false
  end, 500)
  return value
end

--- quais pacotes ainda não estão instalados, e se algum está a caminho
local function state(pkgs)
  return call(
    [[
    local reg, missing, busy = require("mason-registry"), {}, false
    for _, name in ipairs(...) do
      if not reg.is_installed(name) then
        missing[#missing + 1] = name
        local found, pkg = pcall(reg.get_package, name)
        busy = busy or (found and pkg:is_installing())
      end
    end
    return { missing = missing, busy = busy }
  ]],
    pkgs
  )
end
--- espera instalar; desiste se nada estiver em andamento por `quiet` segundos
local function installed(pkgs, seconds, quiet)
  local last = uv.now()
  local s
  wait(seconds, function()
    s = state(pkgs)
    if s.busy then
      last = uv.now()
    end
    return #s.missing == 0 or uv.now() - last > quiet * 1000
  end)
  return s.missing
end

--- por que cada pacote falhou, do registro do Mason
local function reasons(pkgs)
  local path = call([[return vim.fn.stdpath("log") .. "/mason.log"]])
  local good, lines = pcall(vim.fn.readfile, path)
  for _, pkg in ipairs(pkgs) do
    for _, line in ipairs(good and lines or {}) do
      if line:find("Package(name=" .. pkg .. ") error=", 1, true) then
        io.stdout:write("        " .. pkg .. ": " .. line:gsub("^.-error=", ""):sub(1, 400) .. "\n")
      end
    end
  end
end

---------------------------------------------------------------
-- 1. Só abrir o Neovim
---------------------------------------------------------------
io.stdout:write("\n== Primeira abertura: o Mason instala sozinho\n")
local t0 = uv.now()
wait(60, function()
  return call([[return vim.v.vim_did_enter == 1 and package.loaded["mason-registry"] ~= nil]])
end)
local want = call([[
  local F = require("custom.codigo.ferramentas_de_linguagem")
  local plugin = require("lazy.core.config").plugins["mason.nvim"]
  local set = F.startup_packages()
  for _, name in ipairs(require("lazy.core.plugin").values(plugin, "opts", false).ensure_installed or {}) do
    set[name] = true
  end
  local list = vim.tbl_keys(set)
  table.sort(list)
  return list
]])
io.stdout:write("  pedidos: " .. table.concat(want, " ") .. "\n")
local miss = installed(want, 15 * 60, 60)
ok(
  #miss == 0,
  ("%d pacotes em %d s, sem nenhum comando"):format(#want, (uv.now() - t0) / 1000),
  "faltou " .. table.concat(miss, ", ")
)
reasons(miss)

---------------------------------------------------------------
-- 2. Um arquivo de cada linguagem
---------------------------------------------------------------
local CLIENTS = [[
  local names = {}
  for _, c in ipairs(vim.lsp.get_clients({ bufnr = 0 })) do
    if c.initialized then
      names[#names + 1] = c.name
    end
  end
  return names
]]
for _, s in ipairs(samples) do
  local id, file = s[1], s[2]
  if not next(only) or only[id] then
    local plan = call(
      [[
      local id, file = ...
      vim.cmd("silent! edit " .. vim.fn.fnameescape(file))
      local F = require("custom.codigo.ferramentas_de_linguagem")
      for _, l in ipairs(F.languages) do
        if l.id == id then
          local p = F.plan(l)
          return {
            nome = l.nome, lsp = p.lsp and p.lsp[1] or "", pacotes = p.pacotes,
            falta = vim.tbl_map(function(t) return t.precisa end, p.falta), ft = vim.bo.filetype, certo = vim.tbl_contains(l.ft, vim.bo.filetype) or l.raiz ~= nil,
          }
        end
      end
    ]],
      id,
      dir .. "/" .. file
    )
    io.stdout:write(("\n== %s (%s)\n"):format(plan.nome, file))
    ok(plan.certo, "tipo do arquivo reconhecido", plan.ft)
    local left = installed(plan.pacotes, 5 * 60, 20)
    ok(#left == 0, "instalado: " .. table.concat(plan.pacotes, " "), "faltou " .. table.concat(left, ", "))
    reasons(left)

    local ready = #plan.falta == 0
    if not ready then
      io.stdout:write("  (parcial: neste sistema falta " .. table.concat(plan.falta, ", ") .. ")\n")
    end
    if plan.lsp ~= "" and #left == 0 then
      local names = {}
      wait(id == "java" and 120 or 60, function()
        names = call(CLIENTS)
        return vim.tbl_contains(names, plan.lsp)
      end)
      ok(vim.tbl_contains(names, plan.lsp), "servidor ligado: " .. plan.lsp, "só " .. table.concat(names, ", "))
    end
    if s.avisa and ready and #left == 0 then
      local count = wait(id == "java" and 120 or 45, function()
        local n = call([[return #vim.diagnostic.get(0)]])
        return n > 0 and n
      end)
      ok(count, "aponta o erro do arquivo")
    end
    if s.forma and ready and #left == 0 then
      local res
      -- um servidor recém-ligado pode recusar o 1º pedido: insiste um pouco
      wait(20, function()
        res = call([[
          local function text()
            return table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
          end
          local before, err = text(), nil
          local good, fail = pcall(require("conform").format, { bufnr = 0, timeout_ms = 20000, lsp_format = "fallback" }, function(e)
            err = e
          end)
          return { changed = text() ~= before, err = tostring(err or (not good and fail) or "") }
        ]])
        return res.changed
      end)
      ok(res.changed, "formata", res.err ~= "" and res.err or "o texto não mudou")
    end
    call([[
      for _, c in ipairs(vim.lsp.get_clients({ bufnr = 0 })) do
        c:stop(true) -- 30 servidores juntos não cabem na memória do runner
      end
      vim.cmd("silent! enew!")
    ]])
  end
end

local errors = call([[
  local out = {}
  for _, n in ipairs(Snacks.notifier.get_history()) do
    if n.level == "error" then
      out[#out + 1] = ((n.title or "") .. " " .. n.msg):gsub("%s+", " "):sub(1, 300)
    end
  end
  return out
]])
if #errors > 0 then -- só informa: o que importa já foi conferido acima
  io.stdout:write("\nAvisos de erro durante a sessão:\n  " .. table.concat(errors, "\n  ") .. "\n")
end

pcall(vim.rpcnotify, child, "nvim_command", "qa!")
vim.fn.jobwait({ child }, 5000)
vim.fn.jobstop(child)
vim.fn.delete(dir, "rf")
if vim.env.GITHUB_ACTIONS and #fails > 0 then
  local text = table.concat(fails, "\n"):gsub("%%", "%%25"):gsub("\r", ""):gsub("\n", "%%0A")
  io.stdout:write("\n::error title=Mason::" .. text .. "\n")
end
io.stdout:write(("\n%d ok, %d falha(s)\n"):format(total - #fails, #fails))
os.exit(#fails > 0 and 1 or 0)
