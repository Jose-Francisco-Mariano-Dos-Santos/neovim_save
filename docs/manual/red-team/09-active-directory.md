# Active Directory: o caminho até o administrador

[← Manual](../00-indice.md) · Guia: [Red Team](../../guias/19-red-team.md)

> [!NOTE]
> Numa rede Windows de empresa (Active Directory, "AD"), o problema raramente é uma senha: é uma **permissão
> que sobra** e liga uma conta comum ao administrador, passo a passo. Além do conceito e da defesa, há uma
> receita para você reproduzir isso num AD **de laboratório**.

> [!WARNING]
> Estas ferramentas falam com um domínio de verdade. Use só num AD **seu** (laboratório, ou o da sua
> organização com autorização por escrito). O ataque aqui serve para achar e cortar o caminho que sobra.

## A ideia

Ninguém "invade o administrador" de uma vez. Junta-se informação (quem existe, quem está em quê, quem pode o
quê) até achar uma corrente: *a conta A controla o grupo B, que tem direito sobre a conta C, que é admin*. O
trabalho da defesa é enxergar essa corrente antes e cortar um elo.

## BloodHound (coletor)

**O que demonstra:** um coletor lê as relações do AD (grupos, sessões, direitos) e um programa desenha o
**grafo**. A pergunta "da conta de estágio, dá para chegar ao admin?" vira um caminho no desenho. É tão útil
para a defesa quanto para o ataque: mostra exatamente qual elo cortar.

**Depende de:** uma conta qualquer do domínio, mesmo sem privilégio, para ler o que o AD deixa qualquer um ler.

| Como perceber | Como corrigir |
|---|---|
| muitas consultas LDAP (ao diretório do AD) de uma conta comum | registrar e revisar consultas LDAP volumosas |
| caminhos curtos até "Domain Admins" no grafo | cortar o elo: tirar a permissão que sobra, reduzir quem é admin |

Documentação: [BloodHound.py](https://github.com/dirkjanm/BloodHound.py) e [bloodhound.readthedocs.io](https://bloodhound.readthedocs.io/).

## enum4linux-ng

**O que demonstra:** quanto um desconhecido lê sem senha, pela conta anônima (*null session*): lista de
usuários, grupos e política de senhas. Uma lista de usuários pronta é meio caminho para adivinhar senhas.

**Depende de:** SMB acessível e a sessão anônima permitida.

| Como perceber | Como corrigir |
|---|---|
| conexões SMB sem autenticação listando contas | bloquear a enumeração anônima (`RestrictAnonymous`) |
| a política de senhas exposta | não é segredo, mas revele o mínimo; exija senhas longas |

Documentação: [repositório oficial](https://github.com/cddmp/enum4linux-ng).

## smbmap

**O que demonstra:** quais pastas compartilhadas (*shares*) uma conta lê ou escreve. É comum achar um share
aberto com script de login, cópia de configuração ou senha num arquivo.

**Depende de:** uma conta (ou a anônima) e shares acessíveis.

| Como perceber | Como corrigir |
|---|---|
| contas comuns lendo shares administrativos | revisar permissão de cada share; princípio do menor acesso |
| arquivos com senha dentro de um share | tirar os segredos; [cofre ou arquivo cifrado](../blue-team/08-proteger-segredos.md) |

Documentação: [repositório oficial](https://github.com/ShawnDEvans/smbmap).

## kerbrute

**O que demonstra:** o Kerberos responde **diferente** para um usuário que existe e um que não existe, o que
deixa confirmar nomes de conta sem errar nenhuma senha. Depois, testar poucas senhas comuns em muitas contas
(*password spraying*) passa sob o limite de bloqueio.

**Depende de:** o serviço Kerberos acessível e a falta de alertas para esse padrão.

| Como perceber | Como corrigir |
|---|---|
| muitas falhas pré-autenticação (evento 4768/4771) de várias contas | alertar para uma senha testada em muitas contas |
| contas de serviço com senha fraca | senhas longas; contas gerenciadas (gMSA) |

Documentação: [repositório oficial](https://github.com/ropnop/kerbrute).

## Impacket

**O que demonstra:** uma caixa de ferramentas em Python que fala os protocolos do Windows (SMB, Kerberos). No
pentest, confirma caminhos achados no grafo. Dois conceitos que ela ilustra e que **se corrigem na origem**:

- *Kerberoasting*: qualquer conta pode pedir um tíquete de uma conta de serviço e testar a senha
  offline. Correção: senha longa na conta de serviço, ou gMSA.
- Reaproveitar uma autenticação capturada. Correção: **assinatura SMB obrigatória**
  (liga-se ao [Responder](06-proxy-e-pacotes.md#responder)).

**Depende de:** credenciais já obtidas e das brechas acima.

| Como perceber | Como corrigir |
|---|---|
| pedidos de tíquete de serviço em excesso (evento 4769) | senhas longas em contas de serviço; gMSA |
| logins com a mesma credencial de várias máquinas | assinatura SMB; segmentar a rede |

Documentação: [repositório oficial](https://github.com/fortra/impacket).

## Certipy

**O que demonstra:** a autoridade de certificados do Windows (AD CS), se mal configurada, deixa uma conta
comum **pedir um certificado em nome de outra** e virar admin com ele. É hoje um dos caminhos mais usados, e
nasce de um modelo de certificado configurado errado.

**Depende de:** AD CS no domínio e um modelo vulnerável.

| Como perceber | Como corrigir |
|---|---|
| pedidos de certificado com nome de outro usuário (evento 4886/4887) | revisar os modelos; tirar "enroll" de quem não precisa |
| modelos que deixam o solicitante escolher o nome | desligar essa opção; aprovação do gerente |

Documentação: [repositório oficial](https://github.com/ly4k/Certipy).

## Receita: montar e atacar um AD de laboratório

**Situação:** você quer ver uma conta comum virar o caminho até o administrador — e como a defesa pega cada
passo. Só num AD **seu**.

**Prepare** um AD de laboratório. Um controlador de domínio com **Samba** (Linux) já serve para treinar a
*enumeração*; mas a quebra de ticket só reproduz fielmente num AD Windows — use o
[GOAD](https://github.com/Orange-Cyberdefense/GOAD) (laboratório de AD pronto, em VMs) ou um Windows Server de
avaliação. Crie uma conta comum (`ana`) e uma conta de serviço com SPN e senha fraca (`svc_sql`).

**Rode**, com uma conta comum, a enumeração — o que qualquer usuário do domínio lê (roda contra qualquer DC):

```sh
kerbrute userenum -d lab.local --dc 192.0.2.10 usuarios.txt   # confirma quais contas existem
smbmap -u ana -p 'Senha!Ana123' -H 192.0.2.10                 # o que essa conta lê nos compartilhamentos
```

**Confira:** o kerbrute marca `VALID USERNAME` só nas contas reais (o Kerberos responde diferente para quem
existe); o smbmap lista `sysvol`/`netlogon` como `READ ONLY`. Uma lista de usuários pronta já é meio caminho.

**Ataque as credenciais** (no seu AD Windows). *Kerberoasting* — qualquer conta pede o ticket de uma conta de
serviço e quebra a senha offline:

```sh
GetUserSPNs.py lab.local/ana:'Senha!Ana123' -dc-ip 192.0.2.10 -request -outputfile tgs.txt
hashcat -m 13100 tgs.txt lista.txt        # senha fraca -> KEY FOUND! [ ... ]
```

*AS-REP roasting*, para contas sem pré-autenticação: `GetNPUsers.py lab.local/ -usersfile usuarios.txt
-dc-ip 192.0.2.10 -no-pass -format hashcat -outputfile asrep.txt` e `hashcat -m 18200 asrep.txt lista.txt`.
*BloodHound* desenha o caminho: `bloodhound-python -d lab.local -u ana -p 'Senha!Ana123' -ns 192.0.2.10 -c all
--zip`; abra o `.zip` e rode "Shortest paths to Domain Admins".

**Confira:** a conta de serviço com senha fraca sai no hashcat (`KEY FOUND`); uma longa resiste. No BloodHound,
o caminho `ana → grupo → … → Domain Admins` aparece como uma linha: o elo a cortar.

**Para o Blue Team:** cada passo deixa rastro nos [eventos do Windows](#eventos-do-windows-para-vigiar) que o
[Chainsaw/Sigma](../blue-team/04-logs-e-caca.md) correlaciona — o kerbrute enche de 4768/4771; o Kerberoasting
pede tickets RC4 (4769); a enumeração LDAP em massa é a marca do BloodHound. Correção na origem: senha longa ou
**gMSA** nas contas de serviço, e cortar o elo que o grafo mostra.

**Limpe:** desligue as VMs do laboratório; não deixe um DC de teste exposto.

## Eventos do Windows para vigiar

| Evento | O que é | Suspeito quando |
|---|---|---|
| 4768 / 4771 | tíquete inicial pedido / falhou | muitas contas num curto intervalo (spraying) |
| 4769 | tíquete de serviço pedido | muitos de uma conta só (Kerberoasting) |
| 4662 | operação sobre um objeto do AD | uma conta comum mexendo em objeto sensível |
| 4886 / 4887 | certificado pedido / emitido | nome que não corresponde ao solicitante |

Leve-os ao [Chainsaw ou às regras Sigma](../blue-team/04-logs-e-caca.md) do Blue Team.

## Exercício de defesa: achar a permissão que sobra

Um domínio fictício, cinco contas e três grupos:

```
Contas:  ana (estágio) · bruno (TI) · dba (serviço) · helena (admin) · backup (serviço)
Grupos:
  Suporte        → ana, bruno
  Operadores DB  → bruno, dba          e tem direito de "redefinir senha" sobre: helena  ← o elo que sobra
  Domain Admins  → helena
```

**Resolva:**

- [ ] Qual é o caminho de `ana` até `Domain Admins`? (Dica: `ana` só chega a algo por um grupo.)
- [ ] Qual é o caminho de `bruno`? Qual único direito o torna possível?
- [ ] Que permissão você tira para que **nenhuma** conta comum chegue a `helena`?
- [ ] `backup` não está em grupo nenhum de risco. Por que ainda assim merece senha longa e vigilância?

**Confira:** `ana` não chega (só está em "Suporte", sem direito sobre ninguém). `bruno` chega:
Suporte → também em "Operadores DB" → que pode **redefinir a senha de helena** → que é Domain Admin. O elo que
sobra é esse direito de "Operadores DB" sobre `helena`: tire-o, e `bruno` para. `backup` importa porque contas
de serviço costumam ter senha fraca e acesso amplo — o alvo preferido do Kerberoasting.

## Erros comuns

| Ideia errada | Por quê |
|---|---|
| "ninguém de fora alcança o AD" | a maioria dos caminhos começa com **uma** conta comum já dentro |
| "é só não ser admin" | o problema é a corrente de permissões, não um único privilégio |
| "contas de serviço são chatas de mexer, deixa" | são o alvo nº 1; gMSA resolve sem a dor |

## Pratique

- [ ] Resolva o exercício acima e escreva qual permissão você cortaria
- [ ] Liste as suas contas de serviço e veja quais têm senha que não expira
- [ ] Veja se a enumeração anônima está ligada num servidor de teste seu
- [ ] Monte, com o Blue Team, um alerta para o evento 4769 em excesso
- [ ] Monte o AD de laboratório (GOAD), rode kerbrute e Kerberoasting, e ache o 4769 com o Chainsaw

---

[← Senhas e wordlists](08-senhas-e-wordlists.md) · [Manual](../00-indice.md) · [Exploração →](10-exploracao.md)
