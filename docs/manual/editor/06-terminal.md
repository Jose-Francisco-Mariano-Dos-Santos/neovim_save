# Terminal e shell

[← Manual](../00-indice.md) · Guia: [Primeiros passos](../../guias/01-primeiros-passos.md#janelas-abas-e-terminal)

> [!NOTE]
> `Alt+F12` ou `<leader>it` abre o terminal embaixo. Vale para bash e zsh (Linux e
> macOS); no Windows, use o Git Bash ou a WSL.

## Terminal dentro do editor

| Tecla | Faz |
|---|---|
| `Esc` `Esc` | sai do modo terminal: agora dá para rolar, buscar com `/` e copiar com `y` |
| `i` | volta a digitar |
| `gf` | abre o arquivo escrito na linha |
| `<C-/>` | mostra / esconde |

## Teclas do bash

| Tecla | Faz |
|---|---|
| `Ctrl+R` | procura no histórico (de novo = mais antigo) |
| `Ctrl+A` / `Ctrl+E` | começo / fim da linha |
| `Ctrl+W` / `Ctrl+U` | apaga a palavra / até o começo |
| `Alt+.` | cola o último argumento do comando anterior |
| `Ctrl+X` `Ctrl+E` | edita a linha no editor |
| `!!` | o último comando: `sudo !!` |
| `Ctrl+Z`, `bg`, `fg` | pausa · segue ao fundo · traz de volta |

## Juntar comandos

| Escrita | Faz |
|---|---|
| `a \| b` | a saída de `a` entra em `b` |
| `a && b` · `a \|\| b` | `b` só se deu certo · só se deu errado |
| `a > arq` · `a >> arq` | grava por cima · acrescenta |
| `a 2>&1` · `a 2>/dev/null` | junta os erros na saída · descarta os erros |
| `a \| tee arq` | mostra e grava |
| `diff <(a) <(b)` | compara a saída de dois comandos |
| `$(a)` | usa a saída de `a` como texto |

## Contar, cortar, somar

| Quero | Comando |
|---|---|
| os 10 mais repetidos | `sort \| uniq -c \| sort -rn \| head` |
| uma coluna | `awk '{print $2}'` (`-F,` para CSV simples) |
| somar uma coluna | `awk '{s+=$3} END {print s}'` |
| filtrar por valor | `awk '$9 >= 500'` |
| trocar texto | `sed 's/a/b/g'` · no próprio arquivo: `sed -i.bak 's/a/b/g' arq` |
| linhas 10 a 20 | `sed -n '10,20p' arq` |
| um campo de JSON | `jq -r '.itens[].nome'` |

**Exemplo:** os IPs que mais recebem erro 500 de um log do nginx:

```sh
awk '$9 == 500 {print $1}' access.log | sort | uniq -c | sort -rn | head
```

## Em muitos arquivos

```sh
find . -name '*.log' -mtime +30 -print            # olhe primeiro
find . -name '*.log' -mtime +30 -delete           # depois apague
find . -name '*.png' -print0 | xargs -0 -P4 -n1 optipng   # 4 ao mesmo tempo
for f in *.jpeg; do mv -- "$f" "${f%.jpeg}.jpg"; done
```

> [!WARNING]
> Sempre `"$f"` com aspas: sem elas, um nome com espaço vira dois arquivos. E rode com
> `echo` na frente antes de qualquer `rm` ou `mv` em massa.

## Script que falha direito

```bash
#!/usr/bin/env bash
set -euo pipefail                       # para no erro, na variável vazia e no meio do pipe
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

destino=${1:?uso: $0 <destino>}         # exige o argumento
[[ -d $destino ]] || { echo "não existe: $destino" >&2; exit 1; }
```

O editor aponta os erros com o **shellcheck** enquanto você digita. `bash -x script.sh`
mostra cada linha executada, com as variáveis já trocadas.

## Pratique

- [ ] Conte as extensões de arquivo mais comuns de uma pasta
- [ ] Edite um comando longo com `Ctrl+X` `Ctrl+E`
- [ ] Escreva um script com `set -euo pipefail` e deixe o shellcheck sem avisos

---

[← Ler código](05-ler-codigo.md) · [Manual](../00-indice.md) · [Depurador →](../codigo/01-depurador.md)
