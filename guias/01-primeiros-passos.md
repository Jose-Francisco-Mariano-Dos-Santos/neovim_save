# Primeiros passos

[← Índice](00-indice.md)

## Descobrir atalhos sem decorar

1. Aperte **Espaço** e espere meio segundo: aparece o painel com os grupos.
2. Aperte a letra do grupo (ex.: `k`) e espere de novo: aparecem as ações.
3. Procurar por nome: `<leader>sk` lista **todos** os atalhos; digite parte do
   que quer fazer ("deploy", "porta", "assembly").
4. Num painel (`<leader>r`, `<leader>B`, `<leader>ks`…), o rodapé mostra as teclas
   daquela tela. `?` costuma abrir a ajuda.

## Tela inicial

Aparece ao abrir o Neovim sem arquivo. Mostra a situação do projeto e da máquina.

| Tecla | Faz | Tecla | Faz |
|---|---|---|---|
| `f` | buscar arquivo | `g` | buscar texto |
| `r` | arquivos recentes | `p` | projetos |
| `n` | arquivo novo | `t` | novo a partir de template |
| `s` | servidores e rede | `d` | DevCheck (dependências) |
| `c` | arquivos da configuração | `h` | estes guias |
| `q` | sair | `1`…`9` | abrir um recente |

## Andar pelos arquivos

| Atalho | Faz |
|---|---|
| `<leader><space>` | achar arquivo pelo nome |
| `<leader>/` | achar texto em todo o projeto |
| `<leader>e` | explorador de arquivos |
| `<leader>sr` | buscar e substituir no projeto |
| `<leader>,` | trocar entre arquivos abertos |
| `<C-o>` / `<C-i>` | voltar / avançar no histórico de saltos |

## Ler e mudar código

| Atalho | Faz |
|---|---|
| `gd` | ir para a definição |
| `gr` | onde é usado |
| `K` | documentação do que está sob o cursor |
| `<leader>ca` | ações de código (importar, corrigir, gerar) |
| `<leader>cr` | renomear em todo o projeto |
| `<leader>cf` | formatar |
| `]d` / `[d` | próximo / anterior erro ou aviso |
| `<leader>xx` | lista de erros do arquivo |

## Quando falta um programa

Se um atalho reclamar que falta algo (`clangd`, `docker`, `strace`…), rode
`:DevCheck`. Ele mostra cada ferramenta com ✓/✗, para que serve e instala o que
falta com `i` (Linux, macOS e Windows). Detalhes no [README](../README.md#21-devcheck-dependências-fora-do-neovim).

## Uma rotina que funciona

1. `h` na tela inicial → escolha o guia do que vai fazer.
2. Abra o projeto (`p`) ou crie um (`t`) — veja [Projetos](02-projetos.md).
3. `<leader>r` para rodar e testar enquanto escreve.
4. `<leader>gg` para revisar e commitar (lazygit).
5. Quer mostrar? [Web e APIs](05-web-e-apis.md#mostrar-no-celular) (rede local)
   ou [Publicar](06-publicar.md) (internet).
