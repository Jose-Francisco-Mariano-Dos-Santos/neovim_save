# Proteger segredos

[← Manual](../00-indice.md) · Guia: [Blue Team](../../guias/20-blue-team.md)

> [!NOTE]
> Segredo é o que dá acesso: senha, chave de API, chave privada. Esta página mostra onde guardar cada
> um, como dividir com a equipe e o que fazer quando alguém sai ou algo vaza.

## Qual usar

| Quero… | Ferramenta | Por quê |
|---|---|---|
| mandar ou guardar **um arquivo** cifrado | age | dois comandos, sem configuração |
| ter os segredos do projeto **dentro do git** | SOPS | cifra só os valores; o `git diff` continua útil |
| provar que um arquivo ou imagem é meu | cosign | assinatura que qualquer um confere |
| guardar as **minhas** senhas | KeePassXC (CLI) | cofre local, sem conta nem nuvem |

Cifrar e assinar são coisas diferentes: cifrar esconde o conteúdo; assinar prova de quem veio.

> [!WARNING]
> **Vazou? Troque o segredo primeiro**, no serviço que o criou. Apagar do git não resolve: já foi
> copiado, e continua no histórico.

## age

Cada pessoa tem um par: a chave **pública** (`age1…`), que ela distribui e serve para cifrar, e a
**privada**, que fica com ela e abre.

```sh
age-keygen -o chave.txt                          # cria o par e mostra a pública
age-keygen -y chave.txt                          # mostra a pública de novo
age -r age1… -o notas.txt.age notas.txt          # cifra para essa chave
age -d -i chave.txt -o notas.txt notas.txt.age   # abre
```

| Quero | Comando |
|---|---|
| usar senha em vez de chave | `age -p -o a.age a` |
| várias pessoas | `age -R destinatarios.txt -o a.age a` (uma pública por linha) |
| cifrar uma pasta | `tar cz pasta \| age -r age1… -o pasta.tgz.age` |
| abrir essa pasta | `age -d -i chave.txt pasta.tgz.age \| tar xz` |
| cifrar para quem tem chave SSH | `age -R ~/.ssh/id_ed25519.pub -o a.age a` |

O arquivo original continua no disco: apague depois de **testar** que o cifrado abre.

> [!WARNING]
> Perdeu a `chave.txt`, perdeu os arquivos: não há recuperação. Guarde uma cópia fora deste PC, no
> KeePassXC por exemplo, e nunca no git.

## SOPS

Cifra os valores e deixa os nomes à vista. No git, você vê **que** a senha mudou, sem ver a senha.

```sh
sops encrypt --age age1… --filename-override segredos.env --output segredos.env .env
sops segredos.env                                # abre no editor e cifra de novo ao salvar
sops decrypt segredos.env
```

O SOPS procura a chave privada em `~/.config/sops/age/keys.txt` (no Linux), ou onde a variável
`SOPS_AGE_KEY_FILE` indicar.

> [!WARNING]
> Ponha o `.env` aberto no `.gitignore` **antes** do primeiro commit e envie só o `segredos.env`. O
> nome precisa **terminar** em `.env`: com `.env.enc` ele não reconhece o formato ao abrir.

| Quero | Comando |
|---|---|
| rodar o programa sem gravar o segredo no disco | `sops exec-env segredos.env './app'` |
| mudar um valor sem abrir o editor | `sops set segredos.env '["DB_SENHA"]' '"nova"'` |
| ler um valor só | `sops decrypt --extract '["DB_SENHA"]' segredos.env` |
| cifrar só alguns campos de um YAML | `--encrypted-regex '^(senha\|token)$'` |

Cuidado com o `sops set`: o valor fica no histórico do shell. Para segredo de verdade, use o editor.

### Quem pode abrir: `.sops.yaml`

Na raiz do projeto, para ninguém ter de lembrar das chaves:

```yaml
creation_rules:
  - path_regex: segredos\.env$
    age: >-
      age1…chave-da-ana,
      age1…chave-da-bia
```

Mudar esse arquivo **não** muda os que já estão cifrados. Depois de editar a lista:

```sh
sops updatekeys segredos.env         # refaz quem pode abrir (mostra e pergunta)
sops rotate -i segredos.env          # troca a chave interna, que quem saiu pode ter guardado
```

## Receita: a Bia saiu da equipe

**Situação:** a Ana e a Bia abrem os segredos do projeto. A Bia saiu. O que falta fazer?

**Prepare** as duas chaves e um `.env` de mentira, cifrado para ambas:

```sh
mkdir -p ~/lab/segredos && cd ~/lab/segredos
age-keygen -o ana.txt; age-keygen -o bia.txt
ANA=$(age-keygen -y ana.txt); BIA=$(age-keygen -y bia.txt)
printf 'DB_HOST=127.0.0.1\nDB_SENHA=senha-de-mentira\n' > .env
printf 'creation_rules:\n  - path_regex: segredos\\.env$\n    age: %s,%s\n' $ANA $BIA > .sops.yaml
sops encrypt --filename-override segredos.env --output segredos.env .env
cp segredos.env antiga.env           # faz o papel do histórico do git
```

**Rode:** tire a Bia da lista e refaça o arquivo.

```sh
printf 'creation_rules:\n  - path_regex: segredos\\.env$\n    age: %s\n' $ANA > .sops.yaml
export SOPS_AGE_KEY_FILE=ana.txt
sops updatekeys -y segredos.env
sops rotate -i segredos.env
```

**Confira** com a chave de cada uma:

```sh
SOPS_AGE_KEY_FILE=ana.txt sops decrypt segredos.env     # abre
SOPS_AGE_KEY_FILE=bia.txt sops decrypt segredos.env     # Failed to get the data key…
SOPS_AGE_KEY_FILE=bia.txt sops decrypt antiga.env       # abre!
```

**Explique:** a Bia não abre a versão nova, mas abre a antiga, que está no histórico e no computador
dela. Cifrar de novo só protege o que vem **depois**. Por isso falta o passo principal: trocar a
senha do banco e gravar a nova com `sops segredos.env`. Quem saiu fica com uma senha que não vale.

**Limpe:** `unset SOPS_AGE_KEY_FILE; rm -r ~/lab/segredos`.

## cosign

Assina arquivos e imagens de container. Quem baixa confere que o conteúdo é o que você publicou.

> [!WARNING]
> Por padrão, assinar grava a assinatura num **registro público e permanente** (Rekor). Sem chave
> própria, ele pede login e grava ali também o seu **e-mail**. Para projeto aberto, é a vantagem:
> todos podem auditar. Para treinar ou para coisa privada, use a configuração vazia abaixo.

```sh
mkdir -p ~/lab/cosign && cd ~/lab/cosign
echo 'versao 1' > programa.txt
cosign generate-key-pair                                 # pede uma senha para a chave
cosign signing-config create --out local.json            # sem serviço nenhum: nada é publicado
cosign sign-blob --key cosign.key --signing-config local.json \
  --bundle programa.sigstore.json programa.txt
cosign verify-blob --key cosign.pub --rekor-threshold=0 \
  --bundle programa.sigstore.json programa.txt           # Verified OK
echo x >> programa.txt
cosign verify-blob --key cosign.pub --rekor-threshold=0 \
  --bundle programa.sigstore.json programa.txt           # invalid signature
```

O `--rekor-threshold=0` diz para não exigir o registro público; o aviso que aparece é esperado aqui.
Limpe com `rm -r ~/lab/cosign`.

| Quero | Comando |
|---|---|
| conferir uma imagem de outro projeto | `cosign verify --certificate-identity … --certificate-oidc-issuer … imagem`, com os valores da documentação dele |
| conferir uma imagem assinada com chave | `cosign verify --key cosign.pub imagem` |

**O que a assinatura não diz:** que o programa é bom ou seguro. Ela prova a origem e que nada mudou no
caminho. E só vale se a chave pública veio por um canal confiável: baixada do mesmo lugar que o
arquivo, quem trocou um trocou os dois.

## KeePassXC (CLI)

O mesmo cofre `.kdbx` do programa com janelas, pelo terminal.

```sh
keepassxc-cli db-create -p cofre.kdbx                    # pede a senha-mestra
keepassxc-cli mkdir cofre.kdbx web
keepassxc-cli add -g -L 24 -u ana --url https://exemplo.com cofre.kdbx web/exemplo
keepassxc-cli clip cofre.kdbx web/exemplo                # copia; some em 10 segundos
```

| Quero | Comando |
|---|---|
| ver a lista | `keepassxc-cli ls -R cofre.kdbx` |
| procurar | `keepassxc-cli search cofre.kdbx exemplo` |
| mostrar a senha na tela | `keepassxc-cli show -s cofre.kdbx web/exemplo` |
| trocar a senha por outra gerada | `keepassxc-cli edit -g -L 24 cofre.kdbx web/exemplo` |
| criar uma senha-mestra fácil de lembrar | `keepassxc-cli diceware -W 6` (seis palavras) |
| vários comandos sem repetir a senha | `keepassxc-cli open cofre.kdbx` |
| achar senhas fracas ou repetidas | `keepassxc-cli db-info cofre.kdbx` |

Num script, leia para uma variável; a senha-mestra é pedida no terminal:

```sh
TOKEN=$(keepassxc-cli show -s -a password cofre.kdbx web/exemplo)
```

Não ponha a senha-mestra no script. Para tarefa que roda sozinha, o cofre pessoal é a ferramenta
errada: use o SOPS com uma chave só daquela máquina.

Copie o `cofre.kdbx` para outro lugar de tempos em tempos: ele é cifrado, então pode ir para um
pendrive ou para a nuvem. A senha-mestra não tem recuperação.

## Erros comuns

| Mensagem ou sintoma | Causa |
|---|---|
| age: `no identity matched any of the recipients` | o arquivo foi cifrado para outra chave |
| SOPS: `no matching creation rules found` | o nome do arquivo não casa com o `path_regex` do `.sops.yaml` |
| SOPS: `Could not unmarshal input data` | a extensão não diz o formato: renomeie para terminar em `.env`, `.yaml` ou `.json` |
| SOPS: `Failed to get the data key` | falta a chave privada: veja o `SOPS_AGE_KEY_FILE` |
| cosign: `invalid signature` | o arquivo mudou, ou a chave pública é outra |

## Pratique

- [ ] Cifre um arquivo para duas chaves e abra com cada uma
- [ ] Faça a receita e confirme que a Bia ainda abre a versão antiga
- [ ] Ponha o `.env` de um projeto seu no SOPS e rode-o com `sops exec-env`
- [ ] Crie um cofre de teste e use uma senha dele num script

---

[← Código e dependências](07-codigo-e-dependencias.md) · [Manual](../00-indice.md) · [Portas e DNS →](../red-team/01-portas-e-dns.md)
