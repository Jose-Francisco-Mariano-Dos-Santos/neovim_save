# Kubernetes: kubectl, k9s e Helm

[← Manual](../00-indice.md) · Guia: [Docker e Kubernetes](../../guias/13-docker-e-kubernetes.md#receita-uma-app-num-kubernetes-local)

> [!NOTE]
> Você descreve o que quer; o cluster trabalha para chegar lá. Quase todo problema se
> resolve perguntando "o que ele está tentando fazer e o que o impede?".

## Quem é quem

| Peça | Papel |
|---|---|
| **Pod** | um ou mais containers juntos; descartável |
| **Deployment** | mantém N pods iguais e troca a versão sem parar |
| **Service** | endereço fixo na frente dos pods, escolhidos por *label* |
| **Ingress** | entrada HTTP: domínio e caminho → Service |
| **ConfigMap / Secret** | configuração / senhas (codificadas em base64, **não** cifradas) |
| **PVC** | disco que fica |
| **Job / CronJob** | tarefa única / agendada |

## kubectl

| Comando | Faz |
|---|---|
| `kubectl get pods -A -o wide` | tudo, com o nó |
| `kubectl get deploy,svc,ingress` | vários tipos |
| `kubectl describe pod X` | detalhes e **eventos** no fim |
| `kubectl logs -f deploy/api` | log ao vivo |
| `kubectl logs X --previous` | log de **antes** de cair |
| `kubectl logs -l app=api --prefix --tail 50` | de todos os pods da app |
| `kubectl exec -it X -- sh` | entra |
| `kubectl port-forward svc/api 8080:80` | traz para `localhost:8080` |
| `kubectl explain deploy.spec.strategy` | documentação de um campo |
| `kubectl get events --sort-by=.lastTimestamp` | o que houve há pouco |
| `kubectl top pods` | CPU e memória (precisa do metrics-server) |
| `kubectl auth can-i create pods` | tenho permissão? |

**Mudar com segurança:**

| Comando | Faz |
|---|---|
| `kubectl diff -f app.yaml` | o que mudaria |
| `kubectl apply --dry-run=server -f app.yaml` | valida no cluster, sem aplicar |
| `kubectl rollout status deploy/api` | espera a troca terminar |
| `kubectl rollout undo deploy/api` | **volta** à versão anterior |
| `kubectl rollout restart deploy/api` | reinicia sem parar (relê ConfigMap) |
| `kubectl scale deploy/api --replicas 3` | mais cópias |

**Gerar YAML em vez de decorar:**

```sh
kubectl create deploy api --image=app:1 --dry-run=client -o yaml > api.yaml
kubectl create secret generic db --from-env-file=.env --dry-run=client -o yaml
```

> [!WARNING]
> Confira o cluster antes: `kubectl config current-context`. O `<leader>kka` mostra o
> contexto na confirmação, e `<leader>kkx` troca.

## O que não pode faltar num Deployment

```yaml
containers:
  - name: api
    image: app:1.4.2          # nunca :latest
    resources:
      requests: { cpu: 100m, memory: 128Mi }   # o que ele reserva
      limits: { memory: 256Mi }                # passou disso, morre
    readinessProbe:                            # pode receber pedidos?
      httpGet: { path: /health, port: 8080 }
    livenessProbe:                             # travou? reinicia
      httpGet: { path: /health, port: 8080 }
      initialDelaySeconds: 20
```

O `livenessProbe` não deve testar o banco: se ele cair, o cluster reinicia todas as
apps e piora o problema.

## Diagnóstico pelo estado

| Estado | Causa | Veja |
|---|---|---|
| `Pending` | falta CPU, memória ou disco | eventos do `describe` |
| `ImagePullBackOff` | nome errado, registro privado, ou imagem só no seu PC | `kind load docker-image app:1` |
| `CrashLoopBackOff` | a app morre ao subir | `logs --previous` |
| `OOMKilled` | passou do limite de memória | `describe`, *Last State* |
| `CreateContainerConfigError` | ConfigMap ou Secret não existe | `describe` |
| `Running`, mas `0/1` | o readiness falha | caminho e porta do teste |
| `Terminating` sem fim | espera um *finalizer* | `get pod X -o yaml` |

**Service não responde?** `kubectl get endpointslices -l kubernetes.io/service-name=api`:
vazio quer dizer que o `selector` não casa com as *labels* dos pods.

**Imagem sem shell:** `kubectl debug -it X --image=busybox --target=api`.

## k9s: `<leader>kk9`

| Tecla | Faz |
|---|---|
| `:pods` `:deploy` `:svc` `:events` | muda de tela (`:ctx` cluster, `:ns` namespace) |
| `/texto` | filtra · `/!texto` esconde |
| `Enter` | entra: deployment → pods → containers → log |
| `l` / `p` | log / log anterior |
| `s` | shell · em deployments, muda as réplicas |
| `d` / `y` / `e` | describe / YAML / edita |
| `Shift+F` | encaminha uma porta |
| `Ctrl+D` / `Ctrl+K` | apaga / mata agora |
| `Shift+C` / `Shift+M` | ordena por CPU / memória |
| `?` | todas as teclas · `Esc` volta |

`k9s --readonly` é a forma segura de olhar um cluster de produção.

## Helm

| Comando | Faz |
|---|---|
| `helm repo add x URL` · `helm search repo nome` | acha pacotes |
| `helm show values x/pacote > valores.yaml` | tudo que dá para configurar |
| `helm upgrade --install app x/pacote -f valores.yaml` | instala ou atualiza |
| `helm template . -f valores.yaml` | o YAML que sairia |
| `helm history app` · `helm rollback app 3` | versões · volta |
| `helm get values app` | com que valores foi instalado |

## Pratique

- [ ] Quebre a imagem de um Deployment e siga até o `ImagePullBackOff`
- [ ] Volte a versão com `rollout undo`
- [ ] Erre a porta do readiness e ache o motivo no `describe`

---

[← Compose](04-compose.md) · [Manual](../00-indice.md) · [Caddy e HTTPS →](06-caddy-e-https.md)
