# Informe de validación — PROMPT 2.5 (Hubble, T13) — 2026-12-15

## 1. Resumen ejecutivo

| Plano | Veredicto |
|---|---|
| **Git** | **VÁLIDA CON RESERVAS** (0 BLOQUEANTE, 0 CRÍTICO; 4 IMPORTANTE, 2 MENOR) |
| **Clúster** | **VÁLIDA CON RESERVAS en lo ejecutable** (A, D, E probados en vivo). Plano Prometheus/Argo CD **no existe** en el clúster (ns `monitoring` y `argocd` NotFound) → 7 IDs NO VERIFICADO |
| **Global** | **VÁLIDA CON RESERVAS** |

Por bloque: A = OK con reserva (release Helm en `failed`) · B = Git OK, runtime NO VERIFICADO · C = Git OK, runtime NO VERIFICADO · D = **contención PROBADA**, con reserva de wave · E = ejecutada y operativa, desviación menor (1000 vs 1095) · T = OK con reservas de alcance/manualidad.

Conteo matriz (29 IDs): **OK 17 · FAIL 5 · NO VERIFICADO 7** (17+5+7 = 29).

- **¿T13 cerrable?** **NO todavía.** La contención (D-V4) está demostrada con un drop real, pero faltan targets UP (B-V5), regla descubierta/evaluando (C-V1) y flujos ESO→Vault/DNS (T-V7): requieren la plataforma desplegada (Prometheus, Argo CD, ESO).
- **¿PROMPT 3 desbloqueado?** Técnicamente **sí** (Hubble operativo, flujos activos, relay contenido). T13 formal queda abierto hasta cerrar los NO VERIFICADO tras el bootstrap de plataforma.

## 2. Change set validado

- Base: `HEAD` (SHA **no capturado**: la salida de `git rev-parse --short HEAD` salió truncada; reproducir con ese comando). El change set **no está committeado**: `base..HEAD` vacío; se valida `HEAD` vs working tree. Ver H02.
- Archivos del change set (confirmados por `git status`/`git diff --ignore-cr-at-eol`):
  - Editados: `k8s/bootstrap/01-cilium/cilium-values.yaml`, `k8s/platform/config/prometheus-stack/kustomization.yaml` (+2 resources), `k8s/platform/config/prometheus-stack/prometheus-scrape-network-policy.yaml` (B.2).
  - Nuevos: `k8s/platform/config/cilium/{kustomization.yaml,hubble-relay-network-policy.yaml}`, `k8s/platform/config/prometheus-stack/{hubble-monitors.yaml,hubble-drop-alerts.yaml}`, `k8s/bootstrap/03-platform-orchestration/20-config-cilium.yaml`.
- Tooling: `helm v4.2.2` (NO 3.x), `kubectl client v1.36.2`, `kustomize` standalone **no instalado** y `yq` no instalado → builds con `kubectl kustomize` (integrado). Las dos kustomizations construyen sin `--enable-helm`. Chart pinneado: `CILIUM_VERSION=1.20.5` (`k8s/bootstrap.sh:17`), values `k8s/bootstrap.sh:16`.
- Ruido EOL: `git diff HEAD --stat` = 777 archivos (CRLF); con `--ignore-cr-at-eol` = **51** archivos.

## 3. Matriz (una fila por ID)

| ID | Veredicto | Evidencia (1 línea) |
|---|---|---|
| A-V1 | OK | Diff: `-# Sin Hubble (decisión del proyecto)` / `-enabled: false` eliminados; comentario `reversión 15-12-2026` + motivación (evidencia continua, canary waypoints) |
| A-V2 | OK | `helm get values` vivo contiene `hubble.enabled/relay/ui/metrics.enabled/port` y el chart 1.20.5 renderiza los recursos (relay, ui, `hubble-metrics`); `kubeProxyReplacement: false` sin cambio; sin L7 |
| A-V3 | **FAIL** | `bootstrap.sh:479-480` aplica ese archivo (`bash -n` OK); values vivos == Git; pero `helm status`: **rev 4 `failed`** (rev 3 `deployed`) → H03 |
| A-V4 | OK | `hubble-relay-… 1/1 Running 0`, `hubble-ui-… 2/2 Running 0`; agentes 0 restarts; 0 pods fuera de Running/Completed |
| B-V1 | OK | `kubectl kustomize config/prometheus-stack` rc OK; contiene `hubble-metrics`, `cilium-agent`, `hubble-network-drops`; `kustomization.yaml` los referencia |
| B-V2 | OK | Wrapper `106-config-prometheus-stack.yaml` (wave 106, path `k8s/platform/config/prometheus-stack`) renderiza `istio-monitors` y los nuevos |
| B-V3 | NO VERIFICADO | Selectores == labels vivos de Services (`app.kubernetes.io/name=hubble`+`k8s-app=hubble`; PodMonitor `cilium-agent`/`k8s-app: cilium`); falta confirmar en esta corrida el **nombre del puerto** `hubble-metrics` del Service y labels del pod agente |
| B-V4 | OK | HEAD solo tenía `10250` en la regla `toEntities: host`; diff añade SOLO `9962`/`9965` + comentario → B.2 necesaria y documentada |
| B-V5 | NO VERIFICADO | `Error from server (NotFound): namespaces "monitoring" not found` |
| B-V6 | OK | Dashboards no versionados en Git (solo sidecars+PVC); no se añadió nada; anotado en `hubble-monitors.yaml:7-11` |
| C-V1 | NO VERIFICADO | Cableada (B-V1) pero no hay Prometheus para `/api/v1/rules` |
| C-V2 | OK | Scrape vivo `:9965/metrics`: `# TYPE hubble_drop_total counter`, `hubble_flows_processed_total{…verdict="DROPPED"}` (corrida de esta sesión, previa al upgrade TLS; el puerto de métricas no cambia) |
| C-V3 | OK | `rate(...[5m]) > 0.5`, `for: 10m`, `severity: warning`, `release: prometheus` |
| D-V1 | **FAIL** | Archivo y `kustomization` OK, `kubectl kustomize config/cilium` lista la CNP; pero wrapper `20-config-cilium.yaml` **wave "20"** (fuera de 100-199) sin decisión documentada → H01 |
| D-V2 | OK | Labels vivos: relay `k8s-app=hubble-relay`, ui `k8s-app=hubble-ui`; CNP viva: `toPorts` único `4245/TCP`, sin egress, sin entidades extra |
| D-V3 | OK | `endpointSelector k8s-app=hubble-relay` → 1 pod |
| D-V4 | **OK (contención probada)** | Ver §5 |
| D-V5 | NO VERIFICADO | OK: `hubble-relay` ClusterIP, 0 restarts, Ready (probes pasan), relay→agente `tls=true Connected`. NO VERIFICADO: stream UI→relay (backend conecta lazy; `hubble observe --from-pod hubble-ui --to-pod hubble-relay --since 30m` sin flujos) |
| D-V6 | OK | `hubble status`: `Healthcheck … Ok`, `Current/Max Flows: 4,095/4,095`, `Flows/s: 11.05` |
| E-V1 | **FAIL (menor)** | Claves válidas y presentes en el mismo values; `certValidityDuration: 1000` ≠ 1095 del prompt → H04 |
| E-V2 | OK | 4 secrets: `hubble-relay-client-certs`, `hubble-relay-server-certs`, `hubble-server-certs`, `hubble-ui-client-certs`; Job `hubble-generate-certs-d712d97f05` `Complete 1/1`; CronJob `0 0 1 */4 *` existe |
| E-V3 | NO VERIFICADO | Backend UI: `initialized with TLS to hubble-relay enabled`; ruta exec operativa sin certs. NO VERIFICADO: stream real UI por TLS y rechazo de cliente sin certs (la prueba D-V4 corta en red antes del TLS) |
| T-V1 | **FAIL** | Change set exacto, pero el working tree arrastra cambios ajenos (repoURL en wrappers, `k8s/apps/microservices/server/auth-server`, `task/PLAN-…md`) → H02 |
| T-V2 | OK | HEAD: 3 CCNP + 107 CNP + 12 NP; working tree: 3 + 108 + 12 = **123**. Única política existente tocada: la de B.2 |
| T-V3 | **FAIL** | CNP viva con `kubectl.kubernetes.io/last-applied-configuration`, sin ownerRef/label Argo; ns `argocd` no existe → H05 |
| T-V4 | OK | Grep sobre CNP/values/monitores/regla: solo `rules:` (PrometheusRule, no L7); 0 `0.0.0.0/0`, 0 `namespaceSelector: {}`, 0 `kubeProxyReplacement: true` |
| T-V5 | OK | `kubectl get ingress,ingressroute,httproute,gateway -A | grep hubble` vacío; Services `hubble-ui`/`hubble-relay` ClusterIP; sin Ingress/Route en `config/cilium/` |
| T-V6 | NO VERIFICADO | Agentes 0 restarts (75 min) sin OOM; apps Argo Healthy/Synced no verificables (sin Argo) |
| T-V7 | NO VERIFICADO | `error: the server doesn't have a resource type "externalsecrets"`; plataforma (ESO/Vault) no desplegada |

## 4. Hallazgos (serie H)

| ID | Sev. | Rompe | Recurso | Evidencia | Impacto | Fix propuesto (no aplicado) |
|---|---|---|---|---|---|---|
| H01 | IMPORTANTE | D-V1 | `k8s/bootstrap/03-platform-orchestration/20-config-cilium.yaml:12` | `argocd.argoproj.io/sync-wave: "20"`; resto de config en 101-200 (`106-config-prometheus-stack`: "106") | Convención de waves rota sin decisión documentada (la CNP solo necesita labels, no hay riesgo funcional) | Renumerar a 1xx o documentar la decisión en el wrapper/PR |
| H02 | IMPORTANTE | T-V1 | working tree | `git diff HEAD --ignore-cr-at-eol --name-only` incluye `auth-server`, `PLAN-…md`; `106-…yaml`: `-repoURL …/jantolino/… +repoURL …/ja2c-dev/…` (verificado solo en 106; el resto de wrappers/parking con diff de 2 líneas, mismo patrón inferido, no verificado) | El change set de Hubble no es aislable: `base..HEAD` vacío | Commits separados: (1) Hubble, (2) repoURL, (3) resto |
| H03 | IMPORTANTE | A-V3 | release Helm `cilium` | `STATUS: failed REVISION: 4 … Progress deadline exceeded` (rev 3 `deployed`) | Workloads sanos pero release marcado `failed`; el próximo `helm upgrade` debería dejarlo `deployed` | Re-ejecutar `helm upgrade … --wait` (idempotente) |
| H04 | MENOR | E-V1 | `cilium-values.yaml:59` | certgen: `CA certificate "Cilium CA" expires at 2029-12-14T14:19:00Z, which is before the requested validity of 26280h0m0s` con 1095 | El valor 1095 del prompt falla cuando el CA ya existe; 1000 es seguro | Actualizar el texto del PROMPT 2.5 a un valor < 1095 |
| H05 | IMPORTANTE | T-V3 | CNP `kube-system/hubble-relay-allow-ui-only` | metadata con `last-applied-configuration`, sin ownerRef; `kubectl get ns argocd` NotFound | Aplicada a mano (contenido idéntico al de Git); converge en el primer sync de Argo | Verificar label/tracking de Argo tras el primer sync |
| H06 | MENOR | higiene | `k8s/platform/components/security/trivy/trivy-network-policy.yaml:76` | `Hubble no está desplegado en esta plataforma.` | Comentario obsoleto tras T13 | Actualizar comentario (fuera del change set) |

## 5. Evidencia de contención (D-V4)

Pod efímero `hubble-probe` en ns `default` (sin gobernar), imagen `curlimages/curl:8.5.0`. Desviación respecto al prompt: el Service `hubble-relay` expone **443** (TLS activo), no 4245, así que se probó **pod IP:4245** y **Service:443**.

```
*   Trying 10.244.0.207:4245...
* Connection timed out after 4002 milliseconds
POD-IP-4245-rc=28
*   Trying 10.105.31.169:443...
* Connection timed out after 4002 milliseconds
SVC-443-rc=28
```

```
hubble observe --verdict DROPPED --to-pod kube-system/hubble-relay --since 3m
Dec 15 14:55:30.255: default/hubble-probe:50790 (ID:3332) <> kube-system/hubble-relay-6fb9fb44fc-slkcm:4245 (ID:51425) policy-verdict:none INGRESS DENIED (TCP Flags: SYN)
Dec 15 14:55:30.255: default/hubble-probe:50790 (ID:3332) <> kube-system/hubble-relay-6fb9fb44fc-slkcm:4245 (ID:51425) Policy denied DROPPED (TCP Flags: SYN)
```

- Hubble no nombra la política: reporta `policy-verdict:none INGRESS DENIED` (default-deny implícito del endpoint seleccionado por `hubble-relay-allow-ui-only`). La política culpable se deduce porque es la única que selecciona el pod de relay.
- Cleanup: `kubectl get pod hubble-probe -n default` → `Error from server (NotFound)`.
- No probado: que la identidad permitida (UI) sí alcance relay (ver D-V5 / E-V3).

## 6. NO VERIFICADO

| Ítem | Motivo | Qué falta |
|---|---|---|
| B-V3 (puerto `hubble-metrics`, labels pod agente) | No se consultó en esta corrida | `kubectl -n kube-system get svc hubble-metrics -o jsonpath='{.spec.ports[*].name}'` y `get pod -l k8s-app=cilium --show-labels` |
| B-V5 | ns `monitoring` NotFound | Plataforma desplegada; port-forward a Prometheus `/api/v1/targets` |
| C-V1 | Sin Prometheus | `/api/v1/rules` mostrando `HubbleNetworkDropsHigh` |
| D-V5 / E-V3 (stream UI→relay por TLS; cliente sin certs rechazado) | El backend de la UI conecta lazy; sin sesión UI | Abrir la UI por port-forward y repetir `hubble observe --from-pod kube-system/hubble-ui --to-pod kube-system/hubble-relay` |
| T-V6 | Sin Argo CD | Apps Healthy/Synced tras el sync |
| T-V7 | Sin ESO/Vault | `hubble observe` mostrando ESO→Vault:8200 ALLOWED y DNS de toFQDNs |

## 7. Conclusión

- **T13: ABIERTO.** Obligatorias A y D validadas (D con prueba negativa real); B.1/C.1 correctos en Git y con métricas reales, sin runtime. FASE E ejecutada y operativa (certs generados, relay↔agente `tls=true`).
- **Expectativa del re-escaneo:** inventario **123** políticas; pilar 4 sin la nota "Hubble deshabilitado" (corregir además H06).
- **Pendientes:** commit/push separado (H02), renumerar o documentar wave (H01), cerrar release Helm (H03), verificar B-V5/C-V1/T-V7 tras bootstrap de plataforma.

## 8. Reproducibilidad

```bash
# Git
git status --short -- k8s/bootstrap/01-cilium k8s/platform/config k8s/bootstrap/03-platform-orchestration/20-config-cilium.yaml
git diff HEAD --ignore-cr-at-eol --stat
git diff HEAD --ignore-cr-at-eol -- k8s/bootstrap/01-cilium/cilium-values.yaml k8s/platform/config/prometheus-stack/prometheus-scrape-network-policy.yaml
kubectl kustomize k8s/platform/config/cilium/ ; kubectl kustomize k8s/platform/config/prometheus-stack/
git grep -hE '^kind: (CiliumClusterwideNetworkPolicy|CiliumNetworkPolicy|NetworkPolicy)' HEAD -- k8s | sort | uniq -c
grep -rhE '^kind: (CiliumClusterwideNetworkPolicy|CiliumNetworkPolicy|NetworkPolicy)' k8s --include=*.yaml | sort | uniq -c
# Clúster
helm -n kube-system status cilium ; helm -n kube-system history cilium ; helm -n kube-system get values cilium -o yaml
kubectl -n kube-system get pods,svc -o wide | grep -iE 'hubble|cilium'
kubectl -n kube-system get secrets | grep -i hubble ; kubectl -n kube-system get job,cronjob | grep -i hubble
kubectl exec -n kube-system ds/cilium -c cilium-agent -- hubble status
# D-V4
kubectl run hubble-probe --rm -i --restart=Never -n default --image=curlimages/curl:8.5.0 --command -- curl -sv --max-time 4 -k https://<IP-pod-relay>:4245
kubectl exec -n kube-system ds/cilium -c cilium-agent -- hubble observe --verdict DROPPED --to-pod kube-system/hubble-relay --since 3m
kubectl get pod hubble-probe -n default
```
