# PROMPT — TLS INTERNO PLATAFORMA-WIDE (SERVIDOR ↔ CLIENTE) + SERVICE MESH (ISTIO AMBIENT)

## 0. INSTRUCCIÓN GENERAL

Lee este prompt completo antes de tocar un solo archivo. Es una implementación **por fases, con verificación obligatoria entre fase y fase**. La regla de oro: **nada se rompe en caliente** — cada fase es aditiva o reversible hasta la última, que cierra el tráfico en claro. Si en algún punto no puedes verificar un dato del repo, márcalo **NO VERIFICADO** y sigue; no inventes rutas, campos de chart, labels ni versiones.

## 1. TU ROL

DevOps Senior Platform Architect / Experto Kubernetes con especialización en: cert-manager (PKI interna), Cilium (zero-trust, default-deny por namespace, L4/L7 policy), Argo CD GitOps (app-of-apps, sync waves, health checks nativos), Kustomize+Helm, Vault+External Secrets Operator, CNPG, RabbitMQ, OpenSearch, kube-prometheus-stack. Español directo, "en cristiano", decisiones justificadas en una línea, matrices en tablas. Cero relleno.

## 2. CONTEXTO — ESTRUCTURA REAL DEL REPO (verifícala al empezar, no la asumas)

- Repo: `jantolino/microservices-platform`. GitOps puro vía Argo CD (root app-of-apps en `k8s/bootstrap/03-platform-orchestration/`).
- Componentes (charts): `k8s/platform/components/**` — opensearch, opensearch-dashboards, fluent-bit, prometheus, grafana, cnpg/postgres, redis, gitlab, sonarqube, jenkins, nexus, trivy, vault, traefik (en `components/networking/` — ELIMINAR con el edge Istio), mailpit, headlamp, istio (en `components/service-mesh/`).
- Configs de plataforma: `k8s/platform/config/**` — solo integraciones post-arranque (IngressRoutes, ServiceMonitors, tráfico entre componentes).
- Foundation Cilium default-deny: `k8s/bootstrap/00-foundation/**`.
- **Namespaces REALES (foundation/namespaces/)**: `cert-manager`, `secrets-manager` (ESO+Vault), `data-services` (postgres CNPG, redis, rabbitmq), `monitoring` (prometheus-stack, opensearch, fluent-bit, tempo, grafana), `devops-tools` (jenkins), `repositories` (gitlab, sonarqube, nexus), `networking` (traefik — **ELIMINAR con su retirada**), `istio-system` (mesh — nuevo, SIN default-deny por excepción documentada), `notifications` (mailpit), `headlamp`, `security` (trivy), `microservices`. **NO existe namespace `util`.**
- **Modelo de PKI DECIDIDO: NO se crea app nueva ni wave nueva.** Todos los Certificates/issuers van DENTRO de la Application `cert-manager` existente (wave `-7`, `k8s/platform/components/cert-manager/`), con `argocd.argoproj.io/sync-wave` interna: chart=0 → issuers=1 → certificates=2 → ca-configmaps=3. ArgoCD espera health entre waves → el webhook de cert-manager ya responde cuando llegan los Certificates.
- Recursos PKI YA EXISTENTES que hay que **mover** (no crear de nuevo): `config/platform-tls/platform-ca.yaml` (selfsigned-issuer + Certificate platform-ca + ClusterIssuer platform-ca-issuer) y `config/opensearch/opensearch-tls.yaml` (Certificate `opensearch-node-tls`, ns monitoring). El `TLSStore` default de `config/platform-tls/platform-tls.yaml` **se elimina junto con Traefik** (CRD de Traefik).
- Cilium: default-deny por namespace, CNP-only (prohibido mezclar ANP nativa), toFQDNs allowlist 1:1, DNS L7 solo `*.cluster.local`. Sin Hubble.
- **Capa 3 DECIDIDA: Service Mesh Istio ambient (F6) — Cilium WireGuard descartado.** Con el mesh cifrando workload↔workload, WG sería doble cifrado sin propiedad nueva. Destino conocido: ~22 componentes + 16 microservicios → el mesh es el estándar de la plataforma, no un parche.
- **Edge DECIDIDO: `istio-ingressgateway` + Gateway API + Kiali — Traefik descartado de los componentes.** **Traefik se ELIMINA del repo desde el inicio (decisión del propietario): todas las peticiones las gestiona el API Gateway de Istio.** Las IngressRoute se sustituyen in situ por `HTTPRoute` (mismo nombre de fichero `*-ingress-route.yaml`, en `config/<componente>/`); `components/networking/`, `config/traefik/`, `config/platform-tls/` (TLSStore), el ns `networking` y los wrappers `temp/100` y `temp/105` desaparecen. Lo que Traefik hacía y Gateway API no (basicAuth de redis-insight, dashboard de Traefik, h2c de argocd) se reporta como excepción/NO SOPORTADO. El wildcard `*.dev.lab` sirve el TLS del gateway.
- Credenciales de apps: siempre Vault → ESO. Una CA interna es pública por diseño → **ConfigMap, jamás Vault**.
- `kustomize` no corre en la máquina del propietario y `helm` no está en PATH → la validación de manifests es revisión manual/push, no `kustomize build`.

## 3. OBJETIVO Y ALCANCE — DEFENSA EN TRES CAPAS

La plataforma maneja seguridad en tres capas ortogonales (el overhead es asumido a conciencia):

| Capa | Qué hace | Qué NO hace | Estado |
|---|---|---|---|
| **1. CiliumNetworkPolicy** (default-deny + allowlist) | Define QUIÉN puede hablar con quién | No cifra nada | Ya corre (foundation) |
| **2. TLS de aplicación** (cert-manager) | Cifra pod→pod incl. mismo nodo + identidad del servidor (del cliente solo con mTLS) | No evita que un no-autorizado intente conectar | Este prompt: F0-F5 |
| **3. Service Mesh (Istio ambient)** | mTLS transparente workload↔workload (incl. mismo nodo) + identidad de cliente SPIFFE + authz L7 vía waypoints | No sustituye el TLS de app donde la app lo exige (OpenSearch, PG, AMQP) | Este prompt: F6, al final |

El núcleo de este prompt es la capa 2. TLS a nivel de aplicación para **todo flujo interno servidor↔cliente**, por prioridad:

| Prioridad | Flujo | Qué se protege |
|---|---|---|
| **P0** | OpenSearch: REST `:9200` + transport `:9300` TLS (cert ya existe, falta activar); dashboards y Fluent Bit como clientes | Logs + credenciales |
| **P0** | PostgreSQL (CNPG): `:5432` TLS + `pg_hba` hostssl | Datos reales |
| **P1** | RabbitMQ: AMQPS `:5671` TLS + `disableNonTLSListeners` | Colas y credenciales (sin consumidores hoy — wiring futuro) |
| **P1** | Redis: `:6379` TLS | Sesiones/caché (consumidor real: gitlab) |
| **P1** | SonarQube: `:9000` TLS — el scanner de Jenkins envía `sonar.token` | Credencial de análisis (verificar en F0: `sonar.web.httpsPort` + keystore PKCS12 en initContainer desde el Secret) |
| **P2** | Prometheus server `:9090` TLS — datasource de Grafana | Queries internas (`prometheusSpec.web.tlsConfig`, soportado nativo) |
| **P2** | Tempo `:3200`/OTLP TLS | Trazas (soporta TLS por endpoint en su config) |
| **P2** | Prometheus scraping HTTPS por ServiceMonitor | Metadata de métricas — la MAYORÍA de exporters NO sirven TLS (kube-state-metrics, node-exporter, fluent-bit `:2020`...) → evaluar por target, muchos caerán en NO SOPORTADO |
| **P2** | Mailpit SMTP `:1025` TLS | Notificaciones |

**P0 → P2 es ORDEN DE EJECUCIÓN, no alcance opcional:** todo lo listado se implementa donde el chart lo soporte; lo que no soporte queda como NO SOPORTADO con propuesta (regla 8).

**Sin soporte limpio en su chart → excepción resuelta por el mesh (NO sidecar manual):** Jenkins (`:8080`), Nexus (`:8081`), GitLab (`:443` interno). El edge de acceso humano (`*.dev.lab`) pasa a `istio-ingressgateway` (Gateway API) — Traefik queda descartado (ADR en sección 3). El tráfico interno por Service (que **NO pasa por Traefik**) se cifra con mTLS al enrollar los namespaces en el mesh (F6). Durante F0-F5 esos flujos conviven en claro detrás de CNP estricta; el hueco se cierra de verdad en F6.

**Capa 3 — Service Mesh Istio ambient (fase F6, OBLIGATORIA y SIEMPRE al final):** instalar `istiod` + `ztunnel` por GitOps (charts de Istio como componentes, ns `istio-system` nuevo), enrollar namespaces con `istio.io/dataplane-mode=ambient` y fijar `PeerAuthentication STRICT` cuando todo esté enrollado. ztunnel da mTLS workload↔workload transparente — **incluido el mismo nodo** (a diferencia de WireGuard) — con identidad de cliente SPIFFE. **Decisión registrada (ADR):** WireGuard descartado — una vez el mesh cifra los mismos saltos, WG sería doble cifrado sin propiedad de seguridad nueva (overhead puro). La matriz de distros objetivo (minikube, k0s, k3s, microk8s, kubeadm) exige verificar soporte ambient por distro en F6.

**Decisiones registradas (ADR):** (a) **Edge consolidado bajo Istio** — `istio-ingressgateway` + `Gateway`/`HTTPRoute` terminan el edge `*.dev.lab`; Traefik descartado (TLSStore/IngressRoute mueren con él). **Kiali** entra como UI del mesh (chart `kiali-operator`, repo `https://kiali.org/helm-charts`, v1.40.0). (b) **Autoridad de red L3/L4 = las CNP** — Istio aporta mTLS/identidad SPIFFE/authz L7 opt-in; las CiliumNetworkPolicy siguen siendo la única autoridad "quién puede hablar" y no se duplican en AuthorizationPolicy. (c) **CA de workload = la propia de istiod** — cert-manager queda solo para el TLS de app; istio-csr descartado salvo requisito futuro de raíz unificada. (d) **`istio-system` exento del estándar CNP** — ztunnel/istio-cni son host-network (no seleccionables) e istiod/gateway necesitan flujos cluster-wide (xDS desde todos los ns, ingress desde `world`): una CNP sería compleja y frágil. CNP sí para **kiali**: workload normal desplegado en `monitoring` (co-ubicado con Prometheus/Grafana, bajo su default-deny — fail-closed), jamás en `istio-system`.

**Fuera de alcance:** Argo CD y API de Kubernetes (TLS por diseño). **Vault: verificar en F0** — su listener TLS no está confirmado en los values del repo (puede estar en modo dev HTTP); si no va con TLS, reportarlo como hallazgo, no tocarlo aquí. **CNPG queda fuera de la wave general de certs:** usa su integración nativa `spec.certificates` con cert-manager — no emitas sus certs a mano.

Si un componente de la matriz no soporta TLS por su chart, genera la propuesta y marca "NO SOPORTADO" en el reporte (regla 8).

## 4. ESTRUCTURA DE IMPLEMENTACIÓN — LA CADENA DE CONFIANZA

```
Application cert-manager  (k8s/platform/components/cert-manager — wave "-7")
   │  sync-wave interna 0: chart cert-manager (ya corre, crds.enabled: true)
   │
   └──► sync-wave interna 1: platform-ca.yaml (MOVIDO desde config/platform-tls/)
   │         selfsigned-issuer → Certificate platform-ca → ClusterIssuer
   │         platform-ca-issuer   [YA EXISTE — reutilizar, no crear paralelo]
   │
   ├──► sync-wave interna 2: Certificates (uno por servicio, Secret en su ns)
   │         ├── Certificate platform-tls   (ns istio-system — MOVIDO desde
   │         │    config/platform-tls/; sirve wildcard `*.dev.lab` al gateway;
         │    el TLSStore muere con Traefik)
   │         ├── Certificate opensearch-node-tls  (ns monitoring — MOVIDO desde
   │         │    config/opensearch/; Secret → opensearch-values secretMounts)
   │         ├── Certificate rabbitmq-amqp-tls    (ns data-services — NUEVO;
   │         │    Secret → RabbitmqCluster.spec.tls.secretName → AMQPS :5671)
   │         └── Certificate redis-tls / mailpit-tls / sonarqube-tls /
   │              prometheus-server-tls / tempo-tls (P1/P2, ns data-services /
   │              notifications / repositories / monitoring — solo si F0
   │              confirma soporte del chart)
   │
   └──► sync-wave interna 3: ConfigMaps `platform-ca` con ca.crt
             (una copia por namespace CONSUMIDOR: monitoring, data-services,
              repositories, devops-tools, notifications, microservices...)
                  └──► cliente monta la CA → flip:
                       amqps:// (rabbitmq) · sslmode=verify-full (postgres)
                       https:// (opensearch REST) · tls.verify "true" (fluent-bit)
                       rediss:// (redis)
```

```
   ═══ CAPA 3 TRANSVERSAL (fase F6 — se activa AL FINAL, no toca apps) ═══
Istio ambient   (istiod control-plane + ztunnel DaemonSet por nodo,
                 ns istio-system — los pods NO se modifican)
   └──► mTLS transparente workload↔workload + identidad SPIFFE;
        cubre los flujos sin TLS de app (excepciones) y añade
        identidad de cliente a los que ya lo tienen
        └──► certs de workload: CA propia de istiod (DECIDIDO —
             cert-manager queda solo para el TLS de app)
```

**Reglas de la cadena:**
1. El Secret TLS nace en el namespace del `Certificate`. Server-cert → ns del servidor. Client-cert (solo si mTLS) → ns del cliente. CA → ConfigMap en cada ns que la necesite.
2. No se "inyecta" nada en values: el chart/CR **referencia el Secret por nombre** (`tls.secretName`, `existingSecret`, o el campo exacto que el chart defina — verifícalo con `helm show values`, no lo inventes).
3. Un `Certificate` por SERVICIO. Wildcard (`*.ns.svc.cluster.local`) solo como excepción documentada: comparte blast-radius y hace imposible mTLS de cliente.

## 5. ESTRUCTURA DE ARCHIVOS GITOPS

```
k8s/platform/components/cert-manager/          (Application existente, wave -7)
├── kustomization.yaml    ← QUITAR `namespace: cert-manager` global para que
│                            cada Certificate aterrice en SU namespace; el chart
│                            ya fija su ns en la entrada helmCharts; añadir
│                            `namespace: cert-manager` explícito a la CNP
├── cert-manager-values.yaml          (sin cambios: crds.enabled: true)
├── cert-manager-network-policy.yaml  (añadir namespace explícito si lo pierde)
├── platform-ca.yaml                  ← MOVIDO desde config/platform-tls/
│      sync-wave interna "1": selfsigned-issuer + Certificate platform-ca
│      (ns cert-manager) + ClusterIssuer platform-ca-issuer
├── platform-tls-cert.yaml            ← Certificate wildcard EXTRAÍDO de
│      config/platform-tls/platform-tls.yaml (ns istio-system, sync-wave "2")
│      — wildcard `*.dev.lab`; el Secret debe vivir donde corre su
│        consumidor — el gateway (istio-system), no en el ns muerto networking
├── opensearch-tls.yaml               ← MOVIDO desde config/opensearch/
│      (Certificate opensearch-node-tls, ns monitoring, sync-wave "2")
├── rabbitmq-amqp-tls.yaml            ← NUEVO (ns data-services, sync-wave "2",
│      SANs del service rabbitmq + headless)
└── ca-configmaps.yaml                ← NUEVO (sync-wave "3"): un ConfigMap
       `platform-ca` con ca.crt por namespace consumidor
```

NO hay app nueva ni wrapper nuevo: la Application `cert-manager` de
`03-platform-orchestration/00-cert-manager.yaml` ya existe; solo añadir
`syncPolicy.retry` si no lo tiene (el primer apply de un Certificate puede
llegar antes de que el webhook acepte — el retry lo cubre).

Además:
- **Por componente servidor**: editar `k8s/platform/components/<componente>/` values/CR para referenciar el Secret TLS y habilitar los listeners TLS (OpenSearch: bloques comentados FASE 2 en `opensearch-values.yaml`; RabbitMQ: `spec.tls` en `rabbitmq-cluster.yaml`; CNPG: `spec.certificates` nativo).
- **Por cliente**: montar el ConfigMap `platform-ca` + cambiar connstring (dashboards `certificateAuthorities`, fluent-bit `extraVolumes`+`tls.verify "true"`, consumidores pg `sslmode=verify-full`).
- **config/**: `config/opensearch` queda solo con netpol + IngressRoute (sacar `opensearch-tls.yaml` del kustomization); `config/traefik` y `config/platform-tls` se retiran con Traefik (su TLSStore es CRD suyo); `config/rabbitmq` ajusta IngressRoute (15671 HTTPS) y reglas de puertos.
- **CiliumNetworkPolicy**: la regla del puerto TLS se añade cuando el listener existe; la del puerto en claro se elimina solo en la fase de cierre.
- **Service Mesh (F6, OBLIGATORIA al final)**: Istio ambient como componente GitOps nuevo (`k8s/platform/components/service-mesh/istio/`, ns `istio-system` **creado en `foundation/namespaces/` con su ResourceQuota — convención de cualquier componente**; excepción documentada: sin default-deny CNP propio, dataplane host-network). **Application en wave `-6`** (después de cert-manager `-7` — el TLS del gateway consume el wildcard cert que cert-manager emite; la instalación solo levanta istiod/ztunnel — el enrollment es opt-in por label y eso sí va en F6). Verifica en F0 la coexistencia Cilium↔Istio CNI (`cni.exclusive` en la config de Cilium y orden del CNI chaining — si Istio instala su propio CNI plugin, Cilium no debe reclamar exclusividad del directorio). Estructura del kustomization (repo de charts `https://blob.istio.io/istio-release/charts`; values de referencia por chart en `manifests/charts/` del repo istio/istio — **los nombres publicados difieren de las carpetas**: `istio-cni`→chart `cni`, `istio-control/istio-discovery`→chart `istiod`; los charts de ejemplo `default`/`gateways/istio-ingress`/`gateways/istio-egress` del repo NO se instalan — el edge es el chart genérico `gateway` con releaseName `istio-ingressgateway`, que SÍ va en esta lista):

```yaml
namespace: istio-system
resources:
  # CRDs de Gateway API — prerequisito de ambient (istiod registra la GatewayClass
  # istio-waypoint y watch de Gateway/HTTPRoute). DECIDIDO: vendored en repo —
  # descarga experimental-install.yaml de gateway-api v1.6.1 y guárdalo como
  # fichero local: contenido versionado/auditable, cero fetch externo por sync.
  - gateway-api-crds.yaml
  # SIN istio-network-policy.yaml — excepción documentada al estándar CNP:
  # ztunnel/istio-cni son host-network (no seleccionables por CNP), istiod
  # necesita flujos desde TODOS los ns (xDS/webhook) y gateway desde world.
  # La autoridad CNP permanece en los ns de app (regla HBONE si aplica — F6).
helmCharts:                       # orden deseado base→cni→istiod→ztunnel→gateway — NO es sync-wave con health-gate (kustomize renderiza todo en un apply; la race de CRDs/webhooks la cubre el retry del wrapper — F6 decide si hace falta gate real por recurso)
  - { name: base,   repo: https://blob.istio.io/istio-release/charts, version: "1.32.1", releaseName: istio-base,  namespace: istio-system, valuesFile: istio-base-values.yaml }
  - { name: cni,    repo: https://blob.istio.io/istio-release/charts, version: "1.32.1", releaseName: istio-cni,   namespace: istio-system, valuesFile: istio-cni-values.yaml }    # profile: ambient
  - { name: istiod, repo: https://blob.istio.io/istio-release/charts, version: "1.32.1", releaseName: istiod,      namespace: istio-system, valuesFile: istiod-values.yaml }     # profile: ambient
  - { name: ztunnel,repo: https://blob.istio.io/istio-release/charts, version: "1.32.1", releaseName: ztunnel,     namespace: istio-system, valuesFile: ztunnel-values.yaml }
  - { name: gateway, repo: https://blob.istio.io/istio-release/charts, version: "1.32.1", releaseName: istio-ingressgateway, namespace: istio-system, valuesFile: istio-ingressgateway-values.yaml }   # edge *.dev.lab (reemplaza Traefik)
```

(Versiones pineadas `1.32.1` — re-verificar la vigente en F6. `profile: ambient` solo en `cni` e `istiod`. `gateway` = `istio-ingressgateway`: termina el edge `*.dev.lab` con TLS del wildcard cert-manager — Traefik descartado y sus IngressRoute migran a `Gateway`/`HTTPRoute`. **Componente aparte — Kiali**: `k8s/platform/components/monitoring/kiali/`, chart `kiali-operator` repo `https://kiali.org/helm-charts` v`1.40.0`, ns `kiali-operator`, values `cr.create: true` / `cr.namespace: monitoring` / `cr.spec.auth.strategy: anonymous`; Application propia en wave `0` (slot libre — `-5` lo ocupa external-secrets; tras istio `-6` y cert-manager `-7`). El pod de Kiali vive en `monitoring` (`cr.namespace` — NO en `istio-system`: co-ubicado con Prometheus/Grafana que es su función, fail-closed bajo el default-deny existente, enrollable en ambient, y `istio-system` permanece 100% exento sin CNPs; `istio_namespace` del CR apunta al control plane — verificar nombre exacto del campo en F6): su CNP va en `components/monitoring/kiali/` apuntando a `monitoring` — ingress desde `istio-ingressgateway` :20001, egress apiserver/DNS, prometheus same-ns :9090, istiod cross-ns (+ lo que se verifique en F6). **Config requerida en el CR**: `external_services.prometheus.url` → el Service real del stack en `monitoring` (Kiali asume `prometheus.istio-system:9090` por defecto — verificar nombre real del svc en F0); verificar headroom de la ResourceQuota de `monitoring` para el pod extra. Los ns `istio-system` y `kiali-operator` se crean en `foundation/namespaces/` con ResourceQuota, como el resto.)

## 6. FASES (orden obligatorio, con gate de verificación entre cada una)

**F0 — Inventario (solo lectura).** Genera la matriz real de conexiones: servidor → cliente → puerto → protocolo → seguridad actual. Verifica: issuer interno existente (nombre real), `encryption` de Cilium on/off, namespaces reales de cada componente, versiones de charts/operadores y su soporte TLS (`helm show values`), labels reales de los Services a scrapear (precedentes del repo: SonarQube usa `app`+`release`; redis `app=redis`+`redis_setup_type=standalone`; cnpg `cnpg.io/cluster=postgres` — usa los labels REALES, no genéricos). Gate: matriz completa publicada.

**F1 — PKI aditiva (dentro de components/cert-manager).** Quitar `namespace:` global del kustomization (+ns explícito en la CNP), mover `platform-ca.yaml` y `opensearch-tls.yaml`, extraer el Certificate wildcard a `platform-tls-cert.yaml`, crear `rabbitmq-amqp-tls.yaml` y `ca-configmaps.yaml`, sync-waves internas 1/2/3, añadir `syncPolicy.retry` al wrapper. **Cluster ya vivo: al mover resources entre Applications, el prune de la app vieja y el adopt de la nueva pueden regenerar el CA Secret — asume rotación de CA y rollout de clientes; documéntalo.** No rompe nada funcional: nadie usa los Secrets nuevos aún (opensearch sigue con certs demo hasta F2). Gate: `kubectl get certificate -A` todos `Ready=True` (ArgoCD espera el health check nativo de `Certificate` — no necesitas hooks ni sleeps).

**F2 — TLS en servidores (por servicio, NO asumas dual-listener universal).** RabbitMQ: `spec.tls.secretName` añade :5671 manteniendo :5672 (dual real); Postgres/CNPG: `spec.certificates` + pg_hba puede admitir `host` + `hostssl` en paralelo (dual real); **OpenSearch NO tiene dual-listener**: activar `plugins.security.ssl.*` cambia el puerto a TLS y exige restart — es un flip coordinado servidor+clientes en el mismo cambio, aceptable porque dashboards/fluent-bit son los únicos clientes y se actualizan en la misma PR. Cilium: añadir puerto TLS sin quitar el plano todavía (en RabbitMQ: probes del kubelet pasan de 5672 a 5671 — ajusta `rabbitmq-server-zta`). Gate: handshake TLS verificado con `openssl s_client` desde un pod con la CA montada.

**F3 — Flip de clientes (uno por vez).** Por cada flujo: montar ConfigMap `platform-ca` → connstring TLS → (si aplica, ServiceMonitor `scheme: https` + `tlsConfig` con `serverName` **obligatorio**) → egress Cilium del cliente al puerto TLS → **verificar ese flujo antes de pasar al siguiente**. En OpenSearch el flip va junto con F2 (dashboards `certificateAuthorities`, fluent-bit `extraVolumes` + `tls.verify "true"` + `tls.ca`). Gate: cada flujo migrado funciona por TLS.

**F4 — Cierre de plain.** RabbitMQ: `spec.tls.disableNonTLSListeners: true` (cierra :5672); Postgres: dejar solo `hostssl` en `pg_hba`; y **no escribir/mantener la regla Cilium del puerto plain** (el default-deny hace el resto). Gate: ningún flujo legítimo en claro ni dropeado.

**F5 — Verificación global del TLS.**

**F6 — Service Mesh Istio ambient (capa 3; OBLIGATORIA, ejecutar SOLO si F0-F5 están verdes).** Antes de instalar, verifica: soporte ambient en la distro/kernel actual (ztunnel usa iptables/nftables — en la matriz minikube/k0s/k3s/microk8s/kubeadm se re-verifica por distro), coexistencia Cilium↔Istio CNI (`cni.exclusive` y orden del CNI chaining), y que el dataplane del mesh puede establecerse (HBONE `:15008` entre ztunnels — si ztunnel corre hostNetwork, evalúalo como entidad host en las CNPs; verifícalo, no lo asumas). Luego, por GitOps: charts `base` (CRDs) → `istio-cni` (redirect) → `istiod` (control plane) → `ztunnel` (dataplane) → `gateway` (istio-ingressgateway, edge) en ns `istio-system` (creado en `foundation/namespaces/` + ResourceQuota, convención; SIN netpol propia — excepción documentada), Application en wave `-6`. **Migración de edge (sub-paso obligatorio de F6)**: cada IngressRoute de Traefik → `Gateway` + `HTTPRoute` preservando `*.dev.lab` (TLS del wildcard en el Gateway); Traefik ya fue retirado del repo (el API Gateway de Istio gestiona todas las peticiones); la retirada ELIMINA del repo: `k8s/platform/components/networking/` completo (incluye `traefik/`), `k8s/platform/config/traefik/`, `k8s/platform/config/platform-tls/` (TLSStore), y `k8s/bootstrap/00-foundation/namespaces/networking.yaml` (fichero + su entrada en `00-foundation/kustomization.yaml`) — el ns `networking` desaparece del cluster. Kiali sube como Application propia (`components/monitoring/kiali/`, wave `0`, pod en ns `monitoring`); enrolla namespaces **de uno en uno** con `istio.io/dataplane-mode=ambient`, empezando por uno de bajo riesgo (notifications/headlamp). **El conjunto a enrollar lo define la matriz de F0 — mínimo todo ns cuyos pods hablen con pods de ns enrollados**: data-services, monitoring (Prometheus scrapea pods enrollados — sin enrollment STRICT lo rechaza; Kiali vive aquí), repositories, devops-tools, notifications, microservices cuando exista — **el edge NO necesita enrollment: `istio-ingressgateway` es parte del mesh y habla mTLS/HBONE de fábrica** (a diferencia de Traefik, que hubiera roto todo bajo STRICT). Fuera: kube-system, argocd, cert-manager (solo hablan con el API server); `PeerAuthentication` queda en `PERMISSIVE` hasta que TODOS los namespaces con flujos entre sí estén enrollados → entonces `STRICT`. Waypoint proxies: NO por defecto — solo donde necesites authz L7 (va a próximos pasos). Gate: `istioctl ztunnel-config workloads` muestra los workloads enrollados · handshakes mTLS en logs de ztunnel sin errores · flujos excepción (sonarqube→jenkins:8080, jenkins→nexus, jenkins→gitlab) verificados por mTLS · targets Prometheus sin down.

**F7 — Verificación global final + reporte.**

## 7. REGLAS DURAS (sin excepción no documentada en el reporte)

1. Un Certificate por servicio; wildcard solo con excepción escrita.
2. CA interna → ConfigMap público. **Jamás Vault/ESO** (dependencia circular de arranque: ESO no arranca sin Vault, y ahora Vault no arrancaría sin ESO).
3. CNPG por `spec.certificates`, fuera de la wave manual.
4. Nunca cerrar plain antes de que TODOS sus clientes estén migrados y verificados. Un scrape que falla post-cierre falla **en silencio**: verifícalo en los targets activos, no en el deploy.
5. No reordenar las waves existentes.
6. Cero `0.0.0.0/0`, cero `toEntities: world`, puertos lo más estrechos posible.
7. Rotación de certs: lista por componente — ¿recarga en caliente o rolling restart? — y runbook en el reporte (precedente: RabbitMQ y su operador NO VERIFICADO en hot-reload; agenda la rotación como evento controlado).
8. Si un chart no soporta TLS con Secret existente: repórtalo **NO SOPORTADO** + propuesta (values alternativos, PR upstream, chart alternativo). No parches a mano dentro del pod.
9. Lo no verificable en el repo → **NO VERIFICADO**. Nada inventado.
10. El mesh se adopta SOLO como fase final, nunca en paralelo a la migración TLS: dos variables a la vez hacen los fallos inatribuibles (¿TLS de app o mesh?). Enrollment por namespace, nunca global de golpe.
11. `PeerAuthentication STRICT` solo cuando TODOS los namespaces con flujos entre sí estén enrollados: un STRICT prematuro corta el plaintext legítimo entre pods enrollados y no-enrollados. Antes de enrollar, el dataplane debe poder establecer HBONE `:15008` entre ztunnels (verifica la entidad/selector correcto en las CNPs).

## 8. MATRIZ DE FLUJOS (a confirmar/corregir en F0 con el estado real)

| Servidor (ns) | Certificate | Puertos TLS | Clientes | Cambio en servidor | Cambio en cliente |
|---|---|---|---|---|---|
| OpenSearch (monitoring) | `opensearch-node-tls` (YA EXISTE, mover a cert-manager) | 9200 / 9300 | opensearch-dashboards, fluent-bit (ambos en monitoring) | `opensearch-values.yaml`: secretMounts + `plugins.security.ssl.*` (bloques FASE 2 ya comentados en el archivo) | dashboards `certificateAuthorities`; fluent-bit `extraVolumes`+`extraVolumeMounts` + `tls.verify "true"` + `tls.ca` |
| PostgreSQL CNPG (data-services) | `spec.certificates` (nativo, serverTLSSecret emitido por cert-manager) | 5432 | gitlab, sonarqube, **nexus**, pgadmin, **postgres-app-init Job** | `spec.certificates` + `pg_hba` `hostssl` | `sslmode=verify-full` + CA (gitlab: Secret `platform-ca-secret`; resto: ConfigMap `platform-ca`) |
| RabbitMQ (data-services) | `rabbitmq-amqp-tls` (NUEVO) | 5671 / 15671 / 15692 | apps futuras (microservices), usuarios mgmt | `spec.tls.secretName` + `tls.disableNonTLSListeners`; ojo probes kubelet→5671 y mgmt pasa a HTTPS | `amqps://` + CA ConfigMap (cuando haya consumidores) |
| Redis (data-services) | `redis-tls` (solo si F0 confirma soporte — NO VERIFICADO chart OT 0.16.9) | 6379 | gitlab, **redis-insight** | `tls.enabled` + cert | `rediss://` + CA |
| Mailpit (notifications) | `mailpit-tls` (P2) | svc :25 → **1025** | **alertmanager** (AlertmanagerConfig smarthost, requireTLS:false) | chart TLS si lo soporta | `requireTLS: true` + tlsConfig CA, o excepción documentada |
| SonarQube (**devops-tools** — corrección F0, no repositories) | `sonarqube-tls` (P1, si F0 confirma soporte) | 9000 | jenkins controller + agents (devops-tools) | `sonar.web.httpsPort` + keystore PKCS12 en initContainer desde el Secret | scanner `https://` + CA ConfigMap |
| Prometheus server (monitoring) | `prometheus-server-tls` (P2, cert emitido — flip pendiente) | 9090 | grafana, **tempo remote-write**, self-scrape | `prometheusSpec.web.tlsConfig` | datasource `https://` + CA — **mismo sync que el server, todo o nada** |
| Tempo (monitoring) | `tempo-tls` (P2) | 3200 / 4317-4318 | grafana, apps futuras | TLS por endpoint en su config | datasource/OTLP `https://` + CA |
| Prometheus scraping | por-target (P2) | según exporter | prometheus | el exporter debe servir HTTPS — muchos NO soportan | ServiceMonitor: `scheme: https` + `tlsConfig` + `serverName` |

**Excepciones (chart sin soporte limpio → resueltas por el mesh en F6):**

| Servidor (ns) | Flujo interno | Por qué no TLS de app | Resolución |
|---|---|---|---|
| Jenkins (devops-tools) | sonarqube→:8080 webhook quality gate | El chart no expone HTTPS del controller limpiamente (diseñado para termination en ingress) | ns `devops-tools` enrollado en ambient → mTLS transparente; el edge humano lo da `istio-ingressgateway` (post-migración) |
| Nexus (**devops-tools** — corrección F0) | jenkins agents→:8081/:8082 push/pull artifacts + credenciales registry | El chart no ofrece TLS del servidor | Idem (ns `devops-tools` enrollado) |
| GitLab (repositories) | jenkins→git clone/push | El helm chart no ofrece TLS interno del webservice | Idem |

## 9. VERIFICACIÓN Y EVIDENCIAS OBLIGATORIAS (van en el reporte)

```bash
# 1. Certs emitidos
kubectl get certificate -A | grep -v True        # vacío = todo Ready

# 2. Handshake real (pod de debug con la CA montada)
openssl s_client -connect rabbitmq.data-services.svc.cluster.local:5671 \
  -CAfile /platform-ca/ca.crt -verify_return_error

# 3. Scrape vivo (targets activos, no el estado del deploy)
kubectl -n monitoring port-forward svc/<prometheus-svc> 9090
curl -s localhost:9090/api/v1/targets | jq '.data.activeTargets[] | select(.health!="up")'   # vacío

# 4. Postgres con verificación de CA desde un pod cliente
psql "host=postgres.<ns>.svc.cluster.local user=... sslmode=verify-full sslrootcert=/platform-ca/ca.crt"

# 5. Fluent Bit sin errores de handshake (logs)
kubectl -n <ns> logs ds/fluent-bit | grep -iE "ssl|tls|handshake"   # solo éxito

# 6. RabbitMQ
kubectl -n data-services exec <rabbitmq-pod> -- rabbitmq-diagnostics listeners

# 7. Cilium (sin Hubble): cilium-cli status + policy verdicts vía logs
# 8. Argo CD: Application cert-manager Healthy+Synced (los Certificates
#    viven dentro de ella; no hay app tls separada)
# 9. Service Mesh (tras F6):
istioctl ztunnel-config workloads -n istio-system    # workloads enrollados por el mesh
kubectl -n istio-system logs ds/ztunnel | grep -iE "mtls|hbone|error"   # handshakes ok, sin errores
istioctl x describe pod <pod> -n <ns>                # dataplane-mode: ambient
kubectl get ns -L istio.io/dataplane-mode            # qué ns están enrollados
```

**Definition of Done:** flujos P0-P2 por TLS (o excepción documentada) · todos los Certificate `Ready` · targets Prometheus sin down · apps Argo CD Healthy/Synced · Cilium sin drops de flujos legítimos · `config/opensearch` reducido a su contenido post-arranque · `config/platform-tls` retirado con Traefik · **mesh ambient con todos los namespaces enrollados y mTLS verificado (F6)** · **edge en `istio-ingressgateway` con todas las rutas migradas y Traefik desinstalado** · Kiali desplegado · reporte entregado.

## 10. ENTREGABLE

Informe `TLS-INTERNO-IMPLEMENTACION.md` en la ruta de informes del repo, con estas secciones:

1. **Resumen ejecutivo** — qué quedó TLS, qué no y por qué.
2. **Matriz ANTES/DESPUÉS** — servidor, ns, puerto TLS, cert, clientes, estado + estado del mesh (off → ambient enrollado/STRICT).
3. **Archivos creados/editados** — ruta exacta + propósito, uno por línea.
4. **Evidencias** — comando + salida resumida (las de la sección 9).
5. **Excepciones documentadas** — wildcard, plain vivo temporal, mailpit P2, componentes NO SOPORTADOS por su chart.
6. **Runbook de rotación** — por componente: hot-reload sí/no, ventana de rolling, quién lo dispara. Certs de workload del mesh: los rota istiod automáticamente (CA propia — DECIDIDO; istio-csr descartado salvo requisito futuro de raíz unificada).
7. **NO VERIFICADO** — todo lo que no pudiste confirmar, con el porqué.
8. **Próximos pasos** — Redis si quedó P1, mTLS de cliente en RabbitMQ, waypoints para authz L7 donde aporte, auth de Kiali (anonymous es lab-only), Hubble para veredictos de política.

## 11. ERRORES COMUNES A EVITAR (lecciones de este repo)

- ServiceMonitor sin `serverName`: el scrape falla **con la CA bien montada** y parece un problema de cert.
- Certificate creado en el ns equivocado → el Secret no existe donde el chart lo busca.
- Dejar `namespace: cert-manager` global en el kustomization → fuerza TODOS los Certificates al ns cert-manager y los Secrets no llegan a monitoring/data-services/istio-system.
- Meter el `TLSStore` en la wave de certs → es CRD de Traefik (wave ≥22): la app queda degraded. El TLSStore **muere con Traefik** en la migración de edge — no lo migres ni lo muevas.
- Asumir dual-listener universal: OpenSearch no lo tiene — su flip es coordinado servidor+clientes en el mismo cambio.
- RabbitMQ: activar `spec.tls` y olvidar que las probes del kubelet apuntan al listener (5672→5671 en `rabbitmq-server-zta`) y que la mgmt UI pasa a HTTPS en 15671 (IngressRoute + scrape + acceso de usuarios).
- Cerrar `:5672`/plain con clientes vivos → outage silencioso de horas.
- CA en Vault → deadlock de arranque en frío. CA en ConfigMap, una copia por ns consumidor.
- Labels inventados para ServiceMonitors/NetPols → selector vacío, cero targets. Reales verificados: SonarQube `app`+`release`; Jenkins `app.kubernetes.io/name=jenkins`; redis `app=redis`+`redis_setup_type=standalone`; CNPG `cnpg.io/cluster=postgres`; rabbitmq pods `app.kubernetes.io/name=rabbitmq`.
- Confiar en el mesh como excusa para no hacer TLS de app: el tier de datos lo exige por diseño (`pg_hba`, `plugins.security.ssl`, `amqps`) — y sin enrollment no hay mTLS.
- `PeerAuthentication STRICT` con namespaces aún no enrollados → corta flujos legítimos en claro. `PERMISSIVE` hasta completar enrollment.
- Enrollar el mesh olvidando el dataplane: si HBONE `:15008` no puede establecerse entre ztunnels (entidad host / reglas CNP), los pods enrollados quedan aislados. Verifícalo antes de etiquetar namespaces.
- Nombrado inconsistente: `platform-ca-issuer`, Secret `<servicio>-tls` (precedente real: `opensearch-node-tls`), ConfigMap `platform-ca`.
- Wave interna ≠ espera de emisión: `sync-wave` ordena el apply dentro de la app, pero la emisión del Secret por cert-manager es asíncrona — el health check nativo de `Certificate` es lo que garantiza `Ready` antes de abrir las waves siguientes.
