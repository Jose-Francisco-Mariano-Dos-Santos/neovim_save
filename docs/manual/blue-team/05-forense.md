# Forense: investigar o que aconteceu

[← Manual](../00-indice.md) · Guia: [Blue Team](../../guias/20-blue-team.md)

> [!NOTE]
> Forense é responder "o que aconteceu?" de um jeito que outra pessoa possa conferir. As mesmas
> ferramentas servem para algo mais comum: recuperar a foto apagada do pendrive. Pratique com
> discos e arquivos seus; os dados de outra pessoa exigem autorização.

## Qual usar

| Quero… | Ferramenta | Por quê |
|---|---|---|
| ver o que rodava na memória | Volatility 3 | processos e conexões que o disco não guarda |
| provar que nada mudou desde a coleta | hashdeep | hash de uma pasta inteira, com conferência |
| achar e recuperar um arquivo apagado, sabendo o nome | The Sleuth Kit | lê o sistema de arquivos sem montar o disco |
| recuperar partição perdida, ou fotos sem nome | TestDisk | guiado por menus; traz o PhotoRec |
| saber quando, onde e com que aparelho | ExifTool | lê os dados escondidos em fotos e documentos |
| pôr tudo em ordem de data | Plaso | junta arquivos e logs numa linha do tempo |

## Antes de tocar em qualquer coisa

1. **Colete do que some primeiro para o que some por último:** memória, conexões, disco. Desligar
   apaga a memória.
2. **Trabalhe só em cópia.** Ligar o computador ou abrir a pasta já muda datas.
3. **Calcule o hash** do original e da cópia, e anote. Se baterem, a cópia vale pelo original.
4. **Anote quem, quando e o quê** a cada passo. É a *cadeia de custódia*: sem ela, ninguém tem como
   confiar no resultado.

Copiar um pendrive para um arquivo (confira o nome com `lsblk` e **não** o monte):

```sh
sudo dd if=/dev/sdX of=pendrive.img bs=4M status=progress
sudo sha256sum /dev/sdX pendrive.img
```

> [!WARNING]
> No `dd`, `if` é a origem e `of` é o destino: trocar os dois **apaga o pendrive**. Se ele parar
> com erro de leitura, o disco está com defeito: use o `ddrescue`, que não insiste nas partes ruins.

## Volatility 3

Lê uma cópia da memória RAM. Ela não faz a cópia: no Linux, use o
[AVML](https://github.com/microsoft/avml); em máquina virtual, o próprio programa salva a memória.

```sh
vol -f memoria.raw banners.Banners           # Linux: que kernel é este?
vol -f memoria.raw windows.info.Info         # Windows: versão e data da captura
```

O nome do comando depende do sistema de onde veio a **memória**, não do seu:

| Quero | Windows | Linux |
|---|---|---|
| processos, em árvore | `windows.pstree.PsTree` | `linux.pstree.PsTree` |
| processos escondidos | `windows.psscan.PsScan` | `linux.psscan.PsScan` |
| linha de comando de cada um | `windows.cmdline.CmdLine` | `linux.psaux.PsAux` |
| conexões de rede | `windows.netscan.NetScan` | `linux.sockstat.Sockstat` |
| código colocado dentro de outro processo | `windows.malware.malfind.Malfind` | `linux.malware.malfind.Malfind` |
| comandos digitados | | `linux.bash.Bash` |

| Procure | Por quê |
|---|---|
| processo no `psscan` e fora do `pslist` | terminou há pouco, ou está se escondendo |
| pai estranho: o Word abrindo o PowerShell | documento que executou um comando |
| nome quase certo (`svch0st.exe`) ou fora da pasta normal | disfarce |

**Cuidado ao ler:** o `malfind` acusa muito programa legítimo que gera código em tempo real, como
navegadores, Java e .NET. É por onde começar, não a conclusão.

O Volatility precisa dos *símbolos* do kernel. Os do Windows ele baixa sozinho; para o Linux, procure
os do kernel exato em [volatility3-symbols](https://github.com/Abyss-W4tcher/volatility3-symbols) e
passe a pasta com `-s`. Tutoriais com `--profile` são da versão 2 e não funcionam aqui.

## hashdeep

Calcula o hash de cada arquivo de uma pasta e depois confere: o que mudou, entrou ou sumiu.

```sh
hashdeep -c sha256 -r -l provas > lista.txt        # antes
hashdeep -r -l -a -vv -k lista.txt provas          # depois: confere
```

| Opção | Faz |
|---|---|
| `-r` · `-l` | entra nas subpastas · grava o caminho relativo, para conferir em outro PC |
| `-k lista.txt` · `-a` | usa a lista · modo de conferência |
| `-vv` | diz **quais** arquivos, e não só se passou |

| Mensagem | Significa |
|---|---|
| `Audit passed` | tudo igual (saída `0`) |
| `No match` | arquivo novo, ou com conteúdo diferente |
| `Known file not used` | estava na lista e não foi achado igual: mudou ou sumiu |

Um arquivo alterado aparece nas **duas** últimas. Guarde a lista fora da pasta e longe das provas:
quem altera um arquivo poderia refazer a lista também.

## The Sleuth Kit

Um conjunto de comandos pequenos que leem uma imagem de disco sem montá-la, sempre nesta ordem:

```sh
mmls disco.img                       # onde começa cada partição
fls -r -o 2048 disco.img             # arquivos da que começa no setor 2048
icat -o 2048 disco.img 5 > saida     # conteúdo do arquivo número 5
```

O `mmls` não respondeu nada? A imagem é de uma partição só: use os outros sem o `-o`.

| Comando | Faz |
|---|---|
| `fls -rd` | só os apagados, marcados com `*` |
| `istat imagem 5` | datas, tamanho e setores do arquivo 5 |
| `tsk_recover imagem pasta/` | recupera de uma vez todos os apagados |
| `fls -r -m / imagem > corpo.txt` e `mactime -b corpo.txt` | linha do tempo do disco |

**Por que dá para recuperar:** apagar só marca o espaço como livre; o conteúdo fica até algo ser
gravado por cima. Em **SSD** é diferente: o sistema avisa o disco (TRIM), que limpa os blocos por
conta própria, e em geral não sobra nada. Por isso, pare de usar o disco assim que notar a falta.

## TestDisk

Dois programas com menus, guiados pelas setas e pelo `Enter`:

| Problema | Use | Recupera |
|---|---|---|
| a partição sumiu, ou o disco aparece vazio | `testdisk` | a tabela de partições e arquivos com nome |
| o disco foi formatado, ou nada mais funciona | `photorec` | arquivos pelo **conteúdo**, sem nome nem pasta |

```sh
testdisk pendrive.img
photorec pendrive.img
```

| No TestDisk | Faça |
|---|---|
| `Analyse` → `Quick Search` | procura partições perdidas; não grava nada |
| `P` sobre uma partição achada | lista os arquivos: apareceram os seus, é ela |
| `Advanced` → `Undelete` | arquivos apagados; `c` copia para outro lugar |
| `Write` | grava a tabela nova no disco |

> [!WARNING]
> Nunca salve o recuperado no **mesmo disco**: você grava por cima do que falta achar. E só use o
> `Write` numa cópia, ou depois de ver os seus arquivos com o `P`.

Treine sem risco em [A partição que sumiu](09-laboratorio.md#caso-4-a-partição-que-sumiu).

## ExifTool

Mostra e altera os metadados: dados sobre o arquivo que o visualizador não exibe.

```sh
exiftool foto.jpg                    # troque por uma foto do seu celular
exiftool -a -gps:all foto.jpg        # só a localização; sem o -a, faltam os números
```

Não tem uma com localização? Ponha a do Cristo Redentor numa **cópia** qualquer e confira de novo:

```sh
exiftool -GPSLatitude=22.9519 -GPSLatitudeRef=S -GPSLongitude=43.2105 -GPSLongitudeRef=W copia.jpg
```

| Quero | Comando |
|---|---|
| achar fotos com localização numa pasta | `exiftool -r -if '$gpslatitude' -filename .` |
| planilha com data e lugar | `exiftool -r -csv -datetimeoriginal -gpsposition . > fotos.csv` |
| tirar só a localização | `exiftool -gps:all= foto.jpg` |
| cópia sem nada | `exiftool -all= -o limpa.jpg foto.jpg` |
| o mesmo, sem a foto ficar deitada | `exiftool -all= -tagsfromfile @ -Orientation -o limpa.jpg foto.jpg` |

Ao alterar, ele guarda o original como `foto.jpg_original`. Para publicar, confira se essa cópia, que
**ainda tem** a localização, não vai junto.

| Situação | A localização |
|---|---|
| foto publicada em rede social | costuma sair do arquivo, mas a empresa a recebeu |
| foto enviada **como documento** num mensageiro | vai inteira |
| foto no seu próprio site | vai inteira: limpe antes |

**Cuidado ao ler:** qualquer um escreve o que quiser nesses campos, como você acabou de fazer. É
indício, não prova.

## Plaso

Lê arquivos, logs e históricos e monta uma linha do tempo única. São dois passos: extrair (demora)
e gerar a lista (rápido, e você repete à vontade).

```sh
plaso-log2timeline --storage-file caso.plaso pasta-ou-imagem
plaso-psort -o dynamic -w linha.csv caso.plaso
```

No Debian os comandos começam com `plaso-`; instalado pelo `pipx`, são `log2timeline` e `psort`.

| Quero | Comando |
|---|---|
| só um intervalo | acrescente `"date > '2026-03-10 02:00:00' AND date < '2026-03-10 03:00:00'"` ao fim do `psort` |
| extrair só o que é de Linux, mais rápido | `--parsers linux` no primeiro passo |
| saber o que foi lido, e os erros | `plaso-pinfo caso.plaso` |

| Coluna `timestamp_desc` | É |
|---|---|
| `Content Modification Time` | mudança do conteúdo; num log, a hora do evento |
| `Metadata Modification Time` | mudança de nome, dono, permissão **ou data** |
| `Last Access Time` | última leitura; muitos sistemas nem sempre atualizam |

Não leia do começo: ache um fato conhecido, como a hora do alerta, e olhe os minutos em volta.

### Uma data que mente

```sh
mkdir -p ~/lab/plaso/dados && cd ~/lab/plaso
echo a > dados/primeiro.txt; echo b > dados/segundo.txt
touch -d '2026-03-10 02:00:00 UTC' dados/primeiro.txt
touch -d '2026-03-10 02:05:00 UTC' dados/segundo.txt
plaso-log2timeline --status_view none --storage-file caso.plaso dados
plaso-psort -o dynamic -w linha.csv caso.plaso
cut -d, -f1,2,5 linha.csv
```

Os dois aparecem em março, na ordem certa. Mas a `Metadata Modification Time` de ambos é de
**hoje**: o `touch` muda a primeira data e não consegue mudar a segunda. Diferença assim pode ser
falsificação, ou só um arquivo copiado de outro lugar: confirme com um log. Limpe com
`rm -r ~/lab/plaso`.

## Receita: o contrato que sumiu do pendrive

**Situação:** alguém apagou um arquivo do pendrive. Dá para recuperar, e provar que é o mesmo?

**Prepare** um pendrive de mentira. Precisa do `mtools` (`sudo apt install mtools`), que mexe na
imagem sem montar:

```sh
mkdir -p ~/lab/forense/origem && cd ~/lab/forense
echo 'lista de compras' > origem/compras.txt
echo 'contrato assinado em 10/03' > origem/contrato.txt
seq 5000 > origem/relatorio.txt
truncate -s 16M pendrive.img && /usr/sbin/mkfs.vfat -n LAB pendrive.img
mcopy -i pendrive.img origem/*.txt ::
mdel -i pendrive.img ::contrato.txt
hashdeep -c sha256 -l pendrive.img > prova.txt
```

**Rode:** liste, recupere pelo número e compare.

```sh
fls -r pendrive.img
icat pendrive.img 5 > recuperado.txt         # o número que o fls mostrou no apagado
sha256sum recuperado.txt origem/contrato.txt
hashdeep -l -a -k prova.txt pendrive.img
```

**Confira:** o `fls` marca com `*` só o `_ontrato.txt`; os outros dois aparecem sem marca. Os dois
SHA-256 são iguais, e o hashdeep responde `Audit passed`.

**Explique:** o sistema FAT marca um arquivo apagado trocando a primeira letra do nome, por isso ela
some. O hash igual prova que o **conteúdo** é o mesmo; o `Audit passed` prova que a investigação não
alterou a imagem. Num caso real você não teria o original: compararia com um anexo de e-mail ou
uma cópia de segurança.

**Limpe:** `rm -r ~/lab/forense`.

## Erros comuns

| Mensagem ou sintoma | Causa |
|---|---|
| `fls`: `Cannot determine file system type` | faltou o `-o` com o começo da partição, ou o disco é cifrado |
| `icat` devolve lixo | o espaço já foi reaproveitado por outro arquivo |
| `vol`: `A symbol table requirement was not fulfilled` | faltam os símbolos daquele kernel |
| PhotoRec trouxe milhares de arquivos | normal: ele traz tudo que reconhece. Limite os tipos em `File Opt` |
| Plaso avisa que a versão tem mais de 6 meses | é só um aviso; a do Debian funciona |

## Pratique

- [ ] Faça a receita e depois grave um arquivo novo no `pendrive.img`: ainda recupera?
- [ ] Mude um byte de uma pasta de teste e ache o arquivo com o hashdeep
- [ ] Veja se as suas fotos do celular têm localização, e limpe uma cópia
- [ ] Mude a data de um arquivo com o `touch` e mostre com o `stat` o que denuncia a troca

---

[← Logs e caça a ameaças](04-logs-e-caca.md) · [Manual](../00-indice.md) · [Análise de malware →](06-analise-de-malware.md)
