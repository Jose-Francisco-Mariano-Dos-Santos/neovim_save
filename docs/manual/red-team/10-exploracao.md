# Exploração: o papel no pentest, e como responder

[← Manual](../00-indice.md) · Guia: [Red Team](../../guias/19-red-team.md)

> [!NOTE]
> Até aqui o manual achou e confirmou falhas. Esta página trata do que vem depois num teste de intrusão (pentest) —
> provar o impacto — e do outro lado: **como a defesa percebe e responde**. Traz também um laboratório de
> reuso de credencial, com máquinas suas.

> [!WARNING]
> Estas são as ferramentas de maior impacto, e usá-las fora do seu laboratório ou de um contrato de pentest é
> crime. O único comando de ataque aqui é contra máquinas **suas**. Antes de qualquer teste real: **escopo e
> autorização por escrito** (veja [o fim desta página](#antes-de-qualquer-teste-escopo-e-autorização)).

## O lugar disto num pentest

Um teste honesto é uma linha: autorização → [reconhecimento](01-portas-e-dns.md) →
[achar a falha](04-vulnerabilidades-web.md) → **provar o impacto** (esta página) → relatório →
a defesa corrige. Provar o impacto não é "destruir": é mostrar, com cuidado e dentro do escopo,
o que a falha permitiria, para o relatório ter peso. Quem defende precisa saber como isso aparece.

## Qual usar

Cada ferramenta demonstra uma fase diferente do que vem depois de uma falha:

| A ferramenta mostra… | Ferramenta |
|---|---|
| que a falha leva mesmo ao impacto | Metasploit |
| se a defesa vê o canal de controle | Sliver |
| até quantas máquinas uma credencial vai | NetExec |
| o estrago de uma conta de administrador tomada | Evil-WinRM |

Dois eventos do Windows aparecem adiante: o 4624 é um login bem-sucedido; o 4769 e os demais
estão na tabela de eventos da página de [Active Directory](09-active-directory.md#eventos-do-windows-para-vigiar).

## Metasploit

**O que demonstra:** reúne provas de conceito de falhas conhecidas num só lugar, de forma controlada. Num
pentest, confirma que a falha X leva mesmo ao impacto Y, sem código improvisado. É também um ótimo alvo de
estudo para a defesa: o comportamento dele é bem conhecido.

**Depende de:** credenciais ou uma falha já confirmada, e um alvo que o módulo alcança.

**Como a defesa percebe:** o agente padrão (Meterpreter) e os módulos têm assinaturas conhecidas; o antivírus
e as regras de rede os reconhecem. Conexões de saída inesperadas de um servidor são o sinal.

| Como perceber | Como responder |
|---|---|
| processo que não devia fazer conexão de rede a fazer | isolar a máquina da rede; preservar a memória |
| binário conhecido no disco | [ClamAV e YARA](../blue-team/06-analise-de-malware.md); [Volatility](../blue-team/05-forense.md) na memória |

Documentação: [docs.metasploit.com](https://docs.metasploit.com/).

## Sliver

**O que demonstra:** um *C2* (comando e controle) — o canal pelo qual o testador comanda a máquina de teste à
distância, imitando o que um invasor faria depois de entrar. Serve para medir se a defesa **vê o canal**.

**Depende de:** já haver execução na máquina de teste — o canal pressupõe que o acesso já aconteceu.

**Como a defesa percebe:** o truque está no tráfego. Um C2 costuma "ligar para casa" em intervalos regulares
(*beacon*); um padrão regular de conexões de saída é suspeito, mesmo cifrado.

| Como perceber | Como responder |
|---|---|
| conexões de saída repetidas, em intervalo regular, para o mesmo destino | [Suricata](../blue-team/03-vigiar-a-rede.md); bloquear o destino, isolar a origem |
| um domínio novo e sem reputação recebendo tráfego constante | registrar consultas de DNS; investigar o processo |

Documentação: [repositório oficial](https://github.com/BishopFox/sliver).

## NetExec

**O que demonstra:** depois de obter uma credencial no pentest, mede **até onde ela vai**: em quantas máquinas
da rede aquele usuário entra. É a prova do estrago que uma senha reaproveitada causa, e por que segmentar a
rede importa.

**Depende de:** uma credencial válida já obtida antes.

**Como a defesa percebe:** o mesmo usuário autenticando em muitas máquinas num curto intervalo.

| Como perceber | Como responder |
|---|---|
| logins da mesma conta em dezenas de máquinas em minutos (evento 4624, um login bem-sucedido) | desativar a conta; forçar troca de senha |
| conta local com a mesma senha em várias máquinas | senhas de admin local únicas (LAPS); segmentar a rede |

Documentação: [netexec.wiki](https://www.netexec.wiki/).

## Evil-WinRM

**O que demonstra:** com uma credencial de administrador válida, entra pelo canal **legítimo** de administração
remota do Windows (WinRM). O ponto é esse: não é uma falha, é um acesso de verdade. Prova por que proteger as
contas de admin importa mais que qualquer firewall.

**Depende de:** uma credencial de administrador válida e o WinRM ligado na máquina.

**Como a defesa percebe:** é tráfego administrativo normal — então o que se vigia é *quem*, *de onde* e *quando*.

| Como perceber | Como responder |
|---|---|
| sessão WinRM de uma origem ou horário fora do comum (evento 4624 tipo 3) | encerrar a sessão; girar a credencial usada |
| admin entrando direto de uma estação qualquer | administração só de estações dedicadas; segundo fator (2FA); limitar quem usa WinRM |

Documentação: [repositório oficial](https://github.com/Hackplayers/evil-winrm).

## Receita: até onde vai uma credencial reaproveitada

**Situação:** uma senha de administrador local repetida em várias máquinas — quanto estrago uma só credencial
causa? Prove no seu laboratório, com dois servidores de arquivos **seus**.

**Prepare** dois servidores SMB (containers ou VMs suas), cada um com a **mesma** conta local
`operador` / `Verao@2024` e um compartilhamento `dados`.

**Rode**, com essa única credencial, contra os dois:

```sh
for h in 192.0.2.10 192.0.2.11; do smbmap -u operador -p 'Verao@2024' -H "$h"; done
```

O **NetExec** automatiza isso em escala e marca `Pwn3d!` onde a conta é administrador:
`nxc smb maquinas.txt -u operador -p 'Verao@2024'`.

**Confira:** a mesma credencial autentica e lista `dados` como `READ ONLY` nas **duas** máquinas — uma senha
reaproveitada abre tudo onde foi repetida.

**Para o Blue Team:** o rastro é o mesmo usuário autenticando em muitas máquinas num curto intervalo (evento
4624). Correção: **senha de admin local única por máquina (LAPS)**, segmentar a rede, e segundo fator onde der.

**Limpe:** pare os containers ou VMs do laboratório.

## Antes de qualquer teste: escopo e autorização

Sem isto por escrito, não é pentest; é crime. O documento precisa dizer:

| Item | Exemplo |
|---|---|
| **Quem autoriza** | nome e cargo de quem pode autorizar (dono do sistema, não um colega) |
| **O que entra** | os endereços e domínios exatos; o que fica **de fora**, explícito |
| **Quando** | datas e horários; evitar horário de pico |
| **Até onde** | pode provar impacto? copiar dado de teste? parar na confirmação? |
| **Contato de emergência** | quem avisar se algo sair do ar, 24h |
| **Dados** | o que fazer com o que achar; nada sai do escopo |

Regras simples: no mínimo dano para provar o ponto; pare e avise se achar dado sensível de verdade; nunca
toque no que está fora da lista, mesmo que seja fácil.

## Modelo de relatório

O relatório é o produto do teste — não a invasão. Uma boa página de achado tem:

```
Título:           curto e claro (ex.: "Injeção de SQL no catálogo permite ler o banco")
Severidade:       crítica / alta / média / baixa — e por quê, no contexto deste sistema
Onde:             o endereço ou o sistema exato
Impacto:          o que isto permite, em uma frase que o gestor entenda
Como reproduzir:  passos mínimos para a equipe confirmar
Evidência:        uma captura ou trecho — sem expor dado real de terceiros
Correção:         o que mudar, concreto (liga-se às páginas de defesa)
Referência:       CWE/CVE (o código padrão da falha), link oficial
```

Ordene por severidade **no contexto do cliente**, não pelo rótulo da ferramenta: uma "média" que vaza dados de
clientes vem antes de uma "alta" num sistema interno sem acesso.

## Exercício de defesa: a linha do tempo de um incidente

Oito eventos, em ordem. Para cada um, você decide: já dá para detectar? O que isolar primeiro?

```
1. 09:02  um funcionário abre um anexo e digita a senha numa página falsa
2. 09:05  login na VPN com essa conta, de um país onde a empresa não opera
3. 09:14  essa conta lê vários shares de arquivos (como o smbmap)
4. 09:30  consultas LDAP em massa, mapeando grupos (como o BloodHound)
5. 10:10  pedidos de tíquete de serviço em excesso (evento 4769)
6. 11:40  a mesma conta entra em 20 máquinas em minutos (evento 4624)
7. 13:00  conexões de saída regulares para um domínio novo (beacon de C2)
8. 02:15  (madrugada) grande volume de dados sai para fora
```

**Resolva:**

- [ ] Em **qual** evento você detectaria primeiro, com o que o Blue Team já tem? (Dica: o 2 é um presente.)
- [ ] No evento 6, o que você isola **primeiro**: a conta ou as máquinas? Por quê?
- [ ] Quais eventos o [Chainsaw/Sigma](../blue-team/04-logs-e-caca.md) e o [Suricata](../blue-team/03-vigiar-a-rede.md) pegam?
- [ ] Escreva, para o relatório, o achado que torna o evento 1 possível e a sua correção.

**Uma leitura possível:** o evento 2 (login impossível de outro país) é o primeiro alarme barato. No 6, isole a
**conta** primeiro (desativar corta todas as máquinas de uma vez); depois trate as máquinas. O 7 e o 8 são
rede (Suricata); o 4, 5 e 6, eventos do Windows (Sigma). E o achado-raiz do 1 é a falta de segundo fator: a correção
que teria parado tudo no começo.

## Erros comuns

| Ideia errada | Por quê |
|---|---|
| "desligo a máquina para conter" | você perde a memória, onde está a melhor prova: **isole da rede** e preserve |
| "troquei a senha, acabou" | veja primeiro até onde a conta chegou; pode haver outro acesso aberto |
| "o antivírus não acusou nada" | um canal de controle cifrado passa por ele; vigie o tráfego de **saída** |
| "é teste interno, dispensa autorização" | autorização por escrito é o primeiro passo sempre, mesmo em casa |

## Pratique

- [ ] Resolva a linha do tempo e escreva onde você detectaria e o que isolaria
- [ ] Escreva um achado de relatório completo para uma falha da página de [vulnerabilidades web](04-vulnerabilidades-web.md)
- [ ] Liste o que precisa estar num documento de autorização antes de um teste
- [ ] Veja se as suas contas de admin entram por WinRM de qualquer estação
- [ ] Monte o laboratório de reuso de credencial e veja a mesma senha abrir duas máquinas

---

[← Active Directory](09-active-directory.md) · [Manual](../00-indice.md)
