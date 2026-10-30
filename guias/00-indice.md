# Guias: como fazer as coisas nesta config

Estes guias são **por objetivo** ("quero publicar um site", "quero entender um
binário"), não por atalho. Cada um traz o caminho completo, do zero ao resultado,
e ideias para transformar o resultado em algo que dá para **mostrar**.

O manual completo, atalho por atalho, continua no [README](../README.md).

## Como ler estes guias

| Tecla | O que faz |
|---|---|
| `<CR>` em cima de um link | abre o guia ou a seção |
| `<C-o>` | volta para onde estava |
| `<leader>um` | liga/desliga o markdown desenhado (tabelas, títulos) |
| `<leader>Ug` ou `h` na tela inicial | abre este índice |

> **Tecla líder = Espaço.** `<leader>rr` é: Espaço, `r`, `r`. Na dúvida, aperte
> Espaço e **espere**: o painel mostra o que existe a partir dali.

## Quero…

| Objetivo | Guia |
|---|---|
| Me localizar: abrir arquivos, achar atalhos, os painéis principais | [Primeiros passos](01-primeiros-passos.md) |
| Criar um projeto, rodar, testar, depurar | [Projetos: criar, rodar e testar](02-projetos.md) |
| Programar em C/C++, programação competitiva, jogos | [C e C++](03-cpp.md) |
| Entender o que um programa faz por dentro (binário, memória, chamadas) | [Analisar programas](04-analisar-programas.md) |
| Fazer um site ou uma API e ver no navegador/celular | [Web e APIs](05-web-e-apis.md) |
| Colocar algo na internet (link temporário ou servidor fixo) | [Publicar](06-publicar.md) |
| Cuidar do que já está no ar: logs, banco, monitor, segurança | [Gerenciar servidores e apps](07-gerenciar.md) |
| Usar o Claude no código e estudar um assunto do zero | [IA e estudo](08-ia-e-estudo.md) |
| Ideias de projetos para portfólio que juntam tudo isso | [Ideias de projetos](09-ideias-de-projetos.md) |

## Os painéis que valem decorar

Quase tudo começa num destes. Cada painel mostra as próprias teclas.

| Atalho | Painel | Para quê |
|---|---|---|
| `<leader>r` | Projeto | rodar, compilar, testar, argumentos, entrada |
| `<leader>B` | Engenharia reversa | analisar um binário parado ou rodando |
| `<leader>ks` | Servidores | o que existe, o que está no ar, o que este PC mostra na rede |
| `<leader>kw` | Publicar | deploy do projeto atual num servidor |
| `<leader>kz` | Segurança | tudo que este PC está expondo, com prazo |
| `:DevCheck` | Dependências | o que falta instalar e como (instala sozinho) |

## Os grupos de atalho

| Prefixo | Assunto | Prefixo | Assunto |
|---|---|---|---|
| `<leader>r` | executar/compilar/testar | `<leader>k` | servidores, rede, publicar, cloud |
| `<leader>c` | código (LSP, C++) | `<leader>cx` | refatorar |
| `<leader>m` | CMake | `<leader>j` | Java/Spring |
| `<leader>W` | web (Live Server) | `<leader>R` | requisições HTTP |
| `<leader>B` | engenharia reversa | `<leader>E` | placas (ESP32, Arduino) |
| `<leader>a` | IA (Claude) | `<leader>T` | templates e snippets |
| `<leader>U` | úteis (compactar, enviar) | `<leader>D` | banco de dados |
| `<leader>g` | git | `<leader>d` | depurar |
