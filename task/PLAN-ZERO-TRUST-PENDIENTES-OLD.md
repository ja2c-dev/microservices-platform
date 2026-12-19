# PLAN ZERO-TRUST — Tareas pendientes y siguientes pasos

| | |
|---|---|
| **Base de partida** | Escaneo quirúrgico integral del snapshot `k8s.rar` del **13-12-2026** (no hereda veredictos de pasadas anteriores: todo verificado de nuevo contra el snapshot) |
| **Volumen escaneado** | 293 manifiestos YAML · 122 documentos de política de red (3 CCNP + 107 CNP + 12 NP) · 13 namespaces · 17 HTTPRoutes · 6 certificados · bootstrap + components + config completo |
| **Método** | Parseo estructural de las 122 políticas (selectores, peers, puertos, L7) + lectura dirigida de values/certificados/rutas + cruces de referencias + diff quirúrgico contra el snapshot del 09-12 para delimitar qué cambió |
| **Referencia previa** | `Evaluacion_Seguridad_Plataforma_K8s.pdf` (informe del 10-12, snapshot 09-12) — usada solo como punto de comparación |
| **Clasificación** | Uso interno — GitOps repo `jantolino/microservices-platform` |

---

## PARTE I — Resultado del escaneo (estado al 13-12-2026)

### 1.1 Lo que esta iteración CORRIGIÓ (verificado, no heredado)

| Ítem | Evidencia | Estado |
|---|---|---|
| **Churn/reinicio en bucle del enrollment — RESUELTO** | `config/ambient-enrollment/` reestructurado: CCNP `ambient-dataplane-baseline` (sync-wave **-1**) + 20 CNP `*-required-from-enrollment` (wave -1) + labels (wave 0). El orden es correcto: **la política aterriza ANTES del label**, que era la causa de los reinicios (probes SNAT a 169.254.x y HBONE 15008 sin permitir). El propio archivo documenta verificación runtime con `cilium monitor --type drop` y `cilium endpoint get` (2026-12-12) | CORREGIDO |
| **Acoplamiento Istio↔netpols — RESUELTO** | Las 20 netpols de `config/` quedaron limpias: las stanzas "Fallback ambient" (host/remote-node sobre puertos de servicio) se extrajeron al layer `ambient-enrollment/`. `remote-node` aparece hoy en 21 archivos, **todos** dentro de `ambient-enrollment/`. Las netpols de componentes volvieron a ser agnósticas: quitar Istio = borrar 1 carpeta | CORREGIDO |
| **CCNP sin trampa de enforcement** | `ambient-dataplane-baseline` usa `enableDefaultDeny: {ingress: false, egress: false}` (puramente aditiva, patrón dns-allowlist) + selector por label de namespace `istio.io/dataplane-mode=ambient` — se auto-mantiene con la matriz de enrollment | VERIFICADO |
| **C1-02 — GitLab webservice 8080** | `config/gitlab/post-sync/gitlab-network-policy.yaml:46-55`: el intento de afilar dejó **2 selectores separados** en `fromEndpoints` (`- matchLabels` y `- matchExpressions` como elementos distintos = **OR**). Resultado: permite todo `devops-tools` O cualquier pod `jenkins`/`jenkins-agent` de cualquier namespace — **más permisivo que antes**. El AND exige ambas claves en UN solo selector | **REABIERTO → ver 1.2 y PROMPT 1 (C.5)** |
| **Scrape del mesh (istio-monitors)** | `config/prometheus-stack/istio-monitors.yaml`: ztunnel PodMonitor `:15020`, istiod ServiceMonitor `:15014`, gateway `:15090` — verificado contra el DS vivo; añade métricas `istio_tcp_*` L4 de ambient | MEJORADO |
| **Trivy Operator con auditoría continua** | `components/security/trivy/trivy-values.yaml`: modo AllNamespaces con `configAuditScannerEnabled`, `rbacScannerEnabled`, `complianceEnabled` (CIS/NSA) — pilar de auditoría continua presente | HALLAZGO POSITIVO |
| Higiene del repo | `bootstrap/parking/` creado y documentado (manifiestos no desplegables); `argocd-destination-rule.yaml` retirado (recurso mesh sin sentido para un namespace no-enrolado) | MEJORADO |

### 1.2 Brechas ABIERTAS (detalle con evidencia archivo:línea del snapshot actual)

| ID | Severidad | Ubicación | Brecha | Qué falta |
|---|---|---|---|---|
| **C2-01** | **ALTO** | `config/external-secrets/bootstrap-sync/external-secrets-and-vault-css.yaml:10` · `components/secrets-manager/vault-config-operator/values.yaml:5` | ESO y VCO hablan con Vault en **HTTP plano** (`http://vault.secrets-manager.svc.cluster.local:8200`). Es el flujo que transporta TODAS las credenciales de la plataforma; su único cifrado es el mTLS L4 de ztunnel | Ejecutar una de las dos: (a) TLS nativo de Vault + `caBundle` en ambos clientes, o (b) ADR formal de aceptación de la dependencia del mesh (hoy la decisión está implícita en un comentario del enrollment, no es un ADR firmado) |
| **T-01** | **MEDIO** | `bootstrap/00-foundation/namespaces/` (13 archivos) | **0 etiquetas PSA** (`pod-security.kubernetes.io`) — sin barrera de admisión contra pods privileged/hostPath. Nueva interacción: fluent-bit ahora monta `hostPath /var/lib/docker/containers` (`components/monitoring/fluent-bit/fluent-bit-collector-values.yaml:51-59`), que PSA **baseline bloquea** | Labels `enforce: baseline` en los 12 ns de plataforma + tratamiento del namespace de logging (excepción documentada o modo audit + control compensatorio) |
| **T-02** | ~~MEDIO~~ **CERRADO 15-12** | `config/prometheus-stack/*-ingress-route.yaml`, `config/mailpit/mailpit-ingress-route.yaml`, `config/kiali/` | ~~UIs expuestas sin autenticación~~ Resuelto con **basic-auth en sidecar nginx junto al backend** (patrón distinto al oauth2-proxy del PROMPT 2, mismo criterio): `prometheus-auth` (:9080), `alertmanager-auth`, `mailpit-auth` (:8080), `redis-insight` (:5540) — htpasswd bcrypt desde ExternalSecret/Vault (`secret/data/platform/tools/*`); acceso anónimo → 401 verificado en vivo. Kiali: `auth.strategy: token` en `kiali-operator-values.yaml:18-21` + SA `kiali-ui-user` (`config/kiali/kiali-ui-user.yaml`) | — |
| **C2-02** | MEDIO | `components/monitoring/prometheus-stack/prometheus-stack-values.yaml:42-48` | Certificado `prometheus-server-tls` emitido pero **sin cablear**: `:9090` sigue en HTTP. El flip está documentado como PENDIENTE en el propio values | Ejecutar el flip en UN solo sync (los 3 ajustes que enumera el comentario) |
| **C2-03** | MEDIO | `components/data-services/redis/standalone/redis-standalone-values.yaml:35-40` | Redis sin TLS de aplicación: la receta está escrita pero el **Certificate `redis-tls` no existe** (verificado: 0 apariciones) y el CR no lo referencia | Crear el Certificate + `TLS.secret.secretName: redis-tls` + clientes (GitLab) con CA |
| **C2-04** | MEDIO | `components/data-services/ddbb/postgres/postgresql/postgresql-values.yaml:54-55` | PG sirve TLS de servidor + `hostssl`, pero la línea `hostnossl all all all reject` (F4) sigue sin añadirse: un cliente mal configurado aún conecta en claro | Cerrar F4 cuando todos los clientes verifiquen TLS (GitLab ya con `verify-full`) |
| **C2-05** | MEDIO | `components/data-services/rabbitmq/rabbitmq-cluster.yaml:16` | `disableNonTLSListeners` sigue comentado: `5672` y `15672` sirven en claro junto a los TLS (F2/F3 deliberado) | Ejecutar F4 + retirar 5672/15672 de las CNP en el mismo cambio (C1-04) |
| **C1-02** | MEDIO | `config/gitlab/post-sync/gitlab-network-policy.yaml:46-55` | Pseudo-fix defectuoso: `fromEndpoints` con 2 selectores separados (OR). Permite cualquier pod de `devops-tools` O cualquier `jenkins`/`jenkins-agent` de cualquier ns hacia webservice:8080 — alcance **mayor** que el estado previo | Unir `matchLabels` (ns devops-tools) + `matchExpressions` (name In jenkins/jenkins-agent) en **un solo** selector |
| **C3-01** | **MEDIO** | Todo el repo: **0** PeerAuthentication, **0** AuthorizationPolicy, **0** waypoints | El mesh cifra y da identidad L4 en modo PERMISSIVE, pero **no existe autorización L7**. Consecuencia estructural (documentada con la verificación runtime del CCNP): tras HBONE, la identidad de origen queda invisible para Cilium — la allowlist por identidad degenera a puerto para el tráfico meshed. Es ahora **la brecha central del modelo** | Waypoints + AuthorizationPolicy por componente, empezando por ESO→Vault:8200 y clientes→PostgreSQL/Redis |
| **C1-01** | MEDIO (asumido) | 21 archivos en `config/ambient-enrollment/` (patrón `host`/`remote-node` sobre puertos de servicio) | Cualquier pod host-network del nodo alcanza el puerto del servicio enrolado, saltándose la allowlist por identidad. Trade-off documentado y verificado en runtime; hoy sin L7 que lo compense | Mitigación definitiva = C3-01 (autorización L7). Documentar como trade-off asumido mientras tanto |
| **C2-06** | BAJO | `components/util/notifications/mailpit/mailpit-values.yaml:45-50` | SMTP sin STARTTLS (marcado NO VERIFICADO contra el chart) | Habilitar STARTTLS o dejar la excepción documentada (herramienta de desarrollo) |
| **C2-07** | BAJO | `config/argocd/argocd-ingress-route.yaml:24-27` + `bootstrap/02-argocd/argocd-values.yaml:66` | gateway→`argocd-server:80` es el único flujo de UI 100% en claro dentro del clúster (argocd fuera del mesh por diseño, `--insecure`) | ADR de aceptación (single-node) o TLS en argocd-server si el clúster crece a multi-nodo |
| **C1-03** | BAJO | `config/mailpit/mailpit-network-policy.yaml:44-53` | SMTP `1025` acepta desde 4 namespaces completos (repositories, devops-tools, microservices, monitoring) | Afilar a los deployments que realmente envían correo |
| **T-03** | BAJO | `bootstrap/02-argocd/argocd-values.yaml` | Argo CD con admin auto-generada, sin SSO ni política de credenciales | Deshabilitar admin tras crear usuarios, o integrar SSO |
| **T-04** | BAJO | `components/secrets-manager/vault/vault-values.yaml` | Unseal de Vault sin estrategia en GitOps (runbook) | Documentar runbook o evaluar auto-unseal del entorno |

**Estado CORREGIDO en esta iteración:** churn del enrollment (CCNP + orden de waves), acoplamiento netpols↔Istio (extraction al layer enrollment), C3-02 parcial (la entrega gateway→backends vía ztunnel quedó evidenciada por los comentarios con `cilium monitor`; confirmación final con logs de ztunnel sigue siendo buena práctica).

### 1.3 Fortalezas verificadas (nuevamente, contra este snapshot)

- Default-deny (ingress+egress) en los 12 namespaces de plataforma, embebido en sus manifiestos de foundation; istio-system exento por ADR (pods host-network no seleccionables por Cilium).
- Cero reglas `0.0.0.0/0` y cero entidades `world` en todo el árbol (solo comentarios): el egress exterior se resuelve al 100% con `toFQDNs` (Jenkins: updates.jenkins.io/archives; Nexus: Maven/npm/PyPI; Trivy: ghcr.io/mirror.gcr.io; ArgoCD: GitHub + blob.istio.io).
- DNS restringido a nivel clúster (CCNP `dns-allowlist-clusterwide` + `coredns-ingress-protection`), con `**.cluster.local` en las allowlists.
- PKI interna completa: `platform-ca` (10 años) → `platform-ca-issuer` → 6 certificados; OpenSearch como referencia de TLS de aplicación completo (transporte, HTTP, dashboards, Fluent Bit con verificación de CA).
- Credenciales fuera de Git (ExternalSecrets + Vault); Redis Insight con basicAuth sembrada desde Vault.
- Cero imágenes `latest`, cero `privileged`, cero `hostNetwork` en componentes (único hostPath: fluent-bit, justificado y documentado).
- Mesh: 11 namespaces enrolados; argocd e istio-system fuera con motivo documentado en el propio archivo de labels; guardarraíl `Prune=false` + regla STRICT permanente documentada (jamás PeerAuthentication STRICT en namespaces con webhooks que el apiserver llame).
- Recursos acotados: ResourceQuota + LimitRange por namespace.

### 1.4 No verificable desde el repositorio (requiere clúster vivo)

1. **C3-02** — Salto gateway→backends: la evidencia runtime documentada en el CCNP indica entrega vía ztunnel; confirmar con `kubectl -n istio-system logs ds/ztunnel` (ver HBONE hacia backends).
2. **Kiali** — estrategia de autenticación efectiva (el CR no está en el repo).
3. **Vault unseal** — comportamiento tras reinicio del nodo; existencia de runbook.
4. **Rotación de certificados** — que los 6 Certificate renueven (`renewBefore`) y los consumidores recarguen sin reinicio.
5. **Verdicts Cilium en vivo** — los flujos ESO→Vault:8200 y prometheus→targets deben mostrar ALLOWED post-enrollment (evidencia parcial existente: comentarios con `cilium monitor` del 2026-12-12).

---

## PARTE II — ¿Qué falta para 100% zero-trust?

Mapa de pilares zero-trust contra el estado real del snapshot:

| Pilar ZT | Estado hoy | Qué falta |
|---|---|---|
| **1. Identidad verificable (workload + humano)** | Workload: mTLS L4 con identidad por pod en 11 namespaces (PERMISSIVE, sin enforcement). Humano: logins propios + basic-auth sidecar en las UIs de herramientas (T-02 CERRADO 15-12) | AuthorizationPolicy (L7), PeerAuthentication selectivo a futuro, decisión SSO Argo CD |
| **2. Cifrado en tránsito** | L4 mTLS cubierto por ambient. Aplicación: OpenSearch, PG, RabbitMQ, Redis, Prometheus y Vault con TLS nativo verificado; ESO/VCO→Vault ya por HTTPS + CA de plataforma (C2-01 CERRADO). 1 flujo de UI plano (argocd — ADR pendiente) | Restos: C2-06 (Mailpit STARTTLS, opcional) y C2-07 (ADR argocd). Regla: el mesh cifra el cable; el zero-trust exige que la **aplicación** también cifre lo que transporta credenciales/datos — hoy cumplido en todos los flujos de credenciales/datos |
| **3. Least privilege (red + permisos + admisión)** | Red: allowlist por identidad + FQDN egress (degradada a puerto para tráfico meshed — C1-01/C3-01). Admisión: PSA baseline en los 12 ns (CERRADO; monitoring con excepción audit/warn documentada para fluent-bit). RBAC: auditado por Trivy pero sin hardening declarado | Autorización L7 que restaure la identidad que HBONE enmascara, afilado C1-03 |
| **4. Monitoreo y auditoría continua** | Trivy (config + RBAC + CIS/NSA), Prometheus con métricas del mesh incl. `istio_tcp_*` L4. **Hubble deshabilitado por decisión de proyecto** (`bootstrap/01-cilium/cilium-values.yaml:22-24`) | Flow-visibility (revisar la decisión Hubble o alternativa), alertas específicas de seguridad (picos de DROP, expiración de certificados) |
| **5. Minimizar radio de impacto** | Default-deny + quotas + LimitRange; clúster single-node | PSA como barrera de admisión; multi-nodo obligará a revisar C2-07 y C3-02 |

**La brecha que define el camino (síntesis, actualizada 14-12-2026):** la plataforma ya resolvió "cifrar" en L4 **y en aplicación** (C2-01 cerrado: ESO/VCO→Vault ahora va por HTTPS nativo con CA de plataforma). La brecha que queda es "autorizar y verificar identidad en L7": la allowlist por identidad de Cilium sigue degradada a puerto para el tráfico que viaja por HBONE (C1-01), sin política L7 que la sustituya (C3-01). Junto a ella, la superficie de UIs sin autenticación en el edge (T-02/T-03). Mientras C3-01 no cierre, el modelo es "zero-trust de transporte y datos", aún sin autorización de aplicación.

---

## PARTE III — Tareas pendientes (checklist priorizada)

### P0 — Credenciales y barrera de admisión (materia alta) — **CERRADO 13-14/12/2026**

- [x] **T1 (C2-01)** — **CERRADO**: TLS nativo de Vault implementado. Evidencia: `components/cert-manager/identity-management/vault-tls.yaml` (Certificate `vault-tls`, platform-ca-issuer); `vault-values.yaml` con listener TLS; `external-secrets-and-vault-css.yaml` y VCO values apuntan a `https://vault...` con CA de plataforma. `rg "http://vault" platform/` → 0 resultados activos (solo README histórico).
- [x] **T2 (T-01)** — **CERRADO**: labels `pod-security.kubernetes.io/*` presentes en los 12 manifests de `bootstrap/00-foundation/namespaces/` (enforce: baseline); `monitoring` con el tratamiento de excepción documentado para el hostPath de fluent-bit.

### P1 — Cerrar los flips ya documentados — **CERRADO 13-14/12/2026**

- [x] **T3 (C2-02)** — **CERRADO**: `prometheus-server-tls` cableado; `:9090` solo HTTPS. Verificado en vivo: self-scrape HTTPS, Tempo remote-write, Grafana datasource y Kiali→Prometheus con verificación estricta (`kiali-cabundle` + `additional-ca-bundle.pem`, `config/kiali/`). Fixes operativos asociados: quota data-services 2800m→3400m, `tempo-values.yaml` (extraVolumes a raíz — SyncError), Readiness flap de Redis Insight (CPU starvation nginx).
- [x] **T4 (C2-03)** — **CERRADO**: `Certificate redis-tls` + listeners TLS; clientes con CA: GitLab (`global.redis` TLS), Redis Insight (`rediss://`).
- [x] **T5 (C2-04)** — **CERRADO**: `hostnossl all all all reject` presente en `postgresql-values.yaml:59` (tras `hostssl all all all scram-sha-256`).
- [x] **T6 (C2-05)** — **CERRADO**: `disableNonTLSListeners: true` activo en `rabbitmq-cluster.yaml:16`; solo AMQPS :5671 + mgmt HTTPS :15671; CNPs ajustadas.
- [x] **T-extra (C1-02)** — **CERRADO**: `config/gitlab/post-sync/gitlab-network-policy.yaml:48-56` ya une `matchLabels`+`matchExpressions` en UN selector (AND): solo jenkins/jenkins-agent de devops-tools → webservice:8080.

### P2 — Identidad humana y acceso a las UIs

- [x] **T7 (T-02)** — **CERRADO 15-12**: autenticación per-UI como basic-auth en sidecar nginx junto a cada backend (prometheus, alertmanager, mailpit, redis-insight). htpasswd bcrypt vía ExternalSecret→Vault; anónimo → 401 verificado en vivo por dominio y port-forward en los 4 componentes.
- [x] **T8 (T-02)** — **CERRADO 15-12**: `auth.strategy: token` versionado en `kiali-operator-values.yaml:18-21` + SA `kiali-ui-user` en `config/kiali/`; acceso con `kubectl -n monitoring create token kiali-ui-user --duration=8h`. Verificado en vivo.
- [ ] **T9 (T-03)** — Argo CD: deshabilitar admin tras crear usuarios o integrar SSO. **Criterio:** login admin imposible con la contraseña inicial.
- [ ] **T10 (T-04)** — Runbook de unseal de Vault en el repo (o auto-unseal del entorno). **Criterio:** documento con los pasos tras reinicio de nodo.

### P3 — Autorización L7 (la que cierra el zero-trust)

- [ ] **T11 (C3-01)** — Waypoint + AuthorizationPolicy por flujo, fase 1: ESO→Vault:8200 y clientes→PostgreSQL/Redis. Los waypoints se enrollan por namespace/service con `istio.io/use-waypoint`. **Criterio:** un pod meshed sin identidad autorizada no alcanza el servicio aunque la CNP permita el puerto.
- [ ] **T12 (C1-03)** — Afilar el SMTP de Mailpit a los deployments reales emisores.
- [ ] **T13** — Revisar la decisión "sin Hubble" (`cilium-values.yaml:22`) o alternativa de flow-visibility + alertas de seguridad (DROPs anómalos, expiración de certificados).
- [ ] **T14 (C2-06)** — Mailpit STARTTLS (opcional, herramienta de desarrollo).
- [ ] **T15 (C2-07)** — ADR de aceptación del flujo plain-HTTP de Argo CD (válido single-node) con nota de revisión para multi-nodo.

### Verificaciones runtime pendientes (capítulo 1.4)

- [~] **V1** — Parcial: logs de ztunnel inspeccionados 15-12 durante el incidente prometheus-stack (flujos outbound visibles, passthrough al apiserver identificado); falta la confirmación explícita HBONE gateway→backends con backend sano (C3-02).
- [x] **V2** — Kiali: `auth.strategy: token` verificado en vivo (15-12) — login vía `kubectl -n monitoring create token kiali-ui-user`. Cierra T8 junto al values versionado.
- [ ] **V3** — Rotación de los 6 Certificate (renewBefore) sin reinicio.
- [~] **V4** — Parcial: ESO→Vault operativo vía HTTPS (ExternalSecrets Ready ⇒ verdict ALLOWED implícito); falta `cilium monitor`/`targets?state=down` formal para prometheus→targets.

### Operativa — incidente prometheus-stack 14-15/12/2026 (pilar de admisión y recuperación)

- [x] **O1** — **argocd-application-controller OOMKilled** (exit 137, ~20 restarts): causa raíz de los syncs colgados en `Running` → `Operation terminated`. El render de los CRDs de kube-prometheus-stack pica >768Mi. `bootstrap/02-argocd/argocd-values.yaml` → controller `limits.memory: 1Gi`. **Límite duro**: el LimitRange del ns argocd capa en 1Gi/cont y la quota en 3584Mi — subir más exige tocar antes `bootstrap/00-foundation/namespaces/argocd.yaml`.
- [x] **O2** — **LimitRange de monitoring (mín 50m/cont)** rechazaba los pods: los sidecars `auth-proxy` de Prometheus y Alertmanager pedían 20m → requests a 50m en `prometheus-stack-values.yaml`.
- [x] **O3** — **ztunnel con forwarding viciado al apiserver** tras el borrado masivo del stack (`deadline elapsed` a `192.168.49.2:8443`, 0 bytes): el prometheus-operator quedaba CrashLoopBackOff sin poder crear los STS. Fix: `kubectl rollout restart ds/ztunnel -n istio-system`. Flake post-churn — si reaparece, mismo comando.
- [x] **O4** — **generatorURL interno** (botón Source de Alertmanager → Service inalcanzable desde el browser): `prometheusSpec.externalUrl: https://prometheus.dev.lab` añadido al values.
- [x] **O5** — Redis Insight ~5 min de carga: sidecar throttled en su límite 200m sirviendo ~200 assets del SPA → limit 500m + request 50m; nginx `proxy_max_temp_file_size 0` (los chunks multi-MB se bufferizaban a disco del nodo y se releían).
- [ ] **O6** — **Push pendiente** de cambios locales: `externalUrl` y cualquier fix de redis-insight/argocd-values no subido aún. `argocd-values.yaml` solo se aplica vía `bootstrap.sh` (helm directo), no vía Application.

---

## PARTE IV — PROMPTS para los siguientes pasos (listos para ejecutar)

> Formato: un prompt por bloque de trabajo coherente, en orden de prioridad. Cada uno es autocontenido (el executor no necesita este documento).

---

### PROMPT 1 — Cierre P0+P1: TLS de aplicación y barrera de admisión

```text
CONTEXTO
Repositorio GitOps (jantolino/microservices-platform) sobre K8s con Cilium (default-deny
en 12 namespaces, egress 100% via toFQDNs), Istio ambient (11 namespaces enrolados, sin
PeerAuthentication/AuthorizationPolicy) y PKI interna (CA platform-ca 10 años →
ClusterIssuer platform-ca-issuer → 6 certificados). Escaneo del 13-12-2026 con estas
brechas ABIERTAS y verificadas con archivo:línea:

  C2-01 ALTO  config/external-secrets/bootstrap-sync/external-secrets-and-vault-css.yaml:10
              y components/secrets-manager/vault-config-operator/values.yaml:5
              → ESO y VCO hablan con Vault en HTTP plano. Único cifrado: mTLS L4 de ztunnel.
  T-01 MEDIO  bootstrap/00-foundation/namespaces/ (0 labels pod-security.kubernetes.io)
              → sin barrera de admisión. OJO: fluent-bit-collector-values.yaml:51-59 monta
              hostPath /var/lib/docker/containers (PSA baseline lo bloquea).
  C2-02 MEDIO components/monitoring/prometheus-stack/prometheus-stack-values.yaml:42-48
              → cert prometheus-server-tls emitido pero sin cablear; el propio values
              documenta el flip PENDIENTE y sus 3 ajustes.
  C2-03 MEDIO components/data-services/redis/standalone/redis-standalone-values.yaml:35-40
              → receta TLS escrita pero el Certificate redis-tls NO existe (0 apariciones).
  C2-04 MEDIO components/data-services/ddbb/postgres/postgresql/postgresql-values.yaml:54-55
              → falta la línea F4 `hostnossl all all all reject` en pg_hba.
  C2-05 MEDIO components/data-services/rabbitmq/rabbitmq-cluster.yaml:16
              → disableNonTLSListeners comentado: 5672/15672 siguen en claro.
  C1-02 MEDIO config/gitlab/post-sync/gitlab-network-policy.yaml:46-55
              → pseudo-fix con OR accidental: 2 selectores en fromEndpoints
              permiten todo devops-tools O cualquier jenkins del cluster.

OBJETIVO
Ejecutar en UNA rama por ítem, en este orden, sin tocar nada más:

FASE A — C2-01 (decisión binaria, material ALTA: es el flujo de TODAS las credenciales):
  A.1 Levanta TLS nativo de Vault:
      - Certificate `vault-tls` (DNS: vault, vault.secrets-manager, vault.secrets-manager.svc,
        vault.secrets-manager.svc.cluster.local) firmado por platform-ca-issuer, en
        components/cert-manager/identity-management/.
      - vault-values: listener tcp tls_cert_file/tls_key_file/tls_client_ca_file apuntando
        al secret, verify 1 solo si hay un motivo (por defecto no exigir mTLS cliente).
      - ClusterSecretStore (external-secrets-and-vault-css.yaml) y values del VCO:
        server https://vault...:8200 + caBundle (o caProvider) con la CA de plataforma.
  A.2 (alternativa si el chart de Vault lo complica): documenta el ADR
      docs/adr/000X-vault-mesh-dependence.md aceptando explícitamente que el único
      cifrado del flujo ESO/VCO→Vault es el mTLS L4 de ztunnel, con el riesgo y su
      mitigación (CNP egress restringida de ESO/VCO a vault:8200 ya vigente).
  NO dejar la decisión implícita: A o B, con evidencia en el repo.

FASE B — T-01 (PSA baseline):
  B.1 Añade a los 12 manifests de bootstrap/00-foundation/namespaces/ (todos menos
      istio-system):
        pod-security.kubernetes.io/enforce: baseline
        pod-security.kubernetes.io/enforce-version: latest
  B.2 Namespace `monitoring` (donde corre fluent-bit-collector, que REQUIERE el
      hostPath de logs del nodo): no le pongas enforce todavía; usa audit + warn y
      documenta la excepción con fecha en el propio manifiesto. Alternativa más
      limpia a evaluar: mover el collector a un namespace `logging` dedicado en
      audit y dejar `monitoring` con enforce (PSA es por namespace: no hay
      excepciones por pod).
  B.3 Verifica que ningún chart de la plataforma viola baseline ANTES de aplicar
      enforce (los DaemonSets coleccionistas de logs son los sospechosos habituales).

FASE C — flips P1 (uno por PR, un solo sync cada uno):
  C.1 C2-02: cablea prometheus-server-tls con los 3 ajustes que enumera el propio
      values (tls cert/keySecret + scheme https en probes/ServiceMonitor propios).
  C.2 C2-03: crea Certificate redis-tls + TLS.secret.secretName en el CR de Redis +
      cliente GitLab con CA (campo global.redis TLS — verificar contra helm show values
      del chart antes de escribir). OJO con redis-insight: su conexión persiste en
      emptyDir (se pierde al reiniciar a propósito) — pasará a rediss:// en la
      próxima reconfiguración; documentarlo en el PR.
  C.3 C2-04: añade la línea `hostnossl all all all reject` en el pg_hba del values
      (comprobando antes que GitLab/usuarios usan TLS: verify-full ya activo).
  C.4 C2-05: descomenta disableNonTLSListeners: true Y retira los puertos 5672/15672
      de TODAS las CNP que los mencionan (components, config y ambient-enrollment:
      busca "5672" y "15672" en platform/). Un mismo cambio de PR.
  C.5 C1-02: en gitlab-network-policy.yaml une matchLabels (ns devops-tools) y
      matchExpressions (name In jenkins/jenkins-agent) en UN solo selector de
      fromEndpoints (AND). Hoy el OR amplía el alcance; tras el fix solo Jenkins
      (controller+agents) de devops-tools debe alcanzar webservice:8080.

RESTRICCIONES
- No modificar las 122 políticas de red más allá de lo que exigen C.4 y C.5.
- No tocar config/ambient-enrollment/ salvo C.4 y lo que indique el propio comentario.
- Cada fase desplegable de forma independiente (sync-wave coherente).

CRITERIOS DE ACEPTACIÓN (verificar y reportar)
  rg "http://vault" platform/ → 0 resultados activos (o ADR existente)
  kubectl get ns -L pod-security.kubernetes.io/enforce → baseline en 11/12 + audit en logging
  curl -k https://prometheus.<ns>.svc...:9090 → responde; el puerto plano rechazado
  redis-cli --tls y psql sslmode=verify-full operativos; sslmode=disable rechazado
  5672/15672 cerrados; AMQPS 5671 + HTTPS 15671 operativos; 0 referencias a 5672/15672 en CNP
  GitLab:8080 rechaza un pod devops-tools no-jenkins; jenkins/jenkins-agent de devops-tools OK
  Pods de la plataforma 0 CrashLoop tras cada sync; sin eventos Policy en Argo.
```

---

### PROMPT 2 — Autenticación de UIs y gestión de identidad (P2)

```text
CONTEXTO
Plataforma K8s con gateway Istio (TLS comodín *.dev.lab, redirección HTTP→HTTPS) que
publica 17 HTTPRoutes. Escaneo del 13-12-2026: Prometheus, Alertmanager y Mailpit se
exponen en el edge SIN autenticación alguna; el CR de Kiali no está en el repo
(estrategia de auth desconocida); Argo CD usa admin auto-generada (argocd-values.yaml:66
--insecure); Vault sin runbook de unseal. La CNP de Prometheus ya solo acepta el flujo
del gateway (prometheus-scrape-network-policy) — la autenticación debe ir en el edge,
no en la red.

OBJETIVO (rama por ítem)

1. AUTENTICACIÓN PER-UI EN EL EDGE (elige patrón único y aplícalo a las 3):
   a) oauth2-proxy (deployment + ExternalSecret para el client secret + ServiceAccount)
      con header X-Forwarded-* al upstream, o
   b) AuthorizationPolicy Istio en el gateway (action: DENY para request without
      authorization header válido — requiere JWT/OIDC ya disponible).
   Aplica a: prometheus.dev.lab, alertmanager.dev.lab, mailpit.dev.lab.
   Los usuarios/credenciales SIEMPRE via ExternalSecret→Vault (nada en Git).

2. KIALI EN EL REPO: crea config/kiali/kiali-cr.yaml con auth.strategy declarada
   (token u openidconnect; PROHIBIDO anonymous) versionado en Git. Si hoy existe un CR
   fuera del repo, adóptalo (import) antes de modificarlo.

3. ARGO CD (T-03): tras crear usuarios no-admin (argocd-cm + argocd-rbac-cm),
   deshabilita la admin initial (argocd-cm: admin.enabled=false). El usuario admin
   queda como break-glass documentado (secret argocd-initial-admin-secret).

4. VAULT UNSEAL (T-04): docs/runbooks/vault-unseal.md con el paso a paso tras
   reinicio del nodo (kubectl -n secrets-manager exec ... operator unseal) y la
   comprobación de quórum. Referencialo desde el README de secrets-manager.

RESTRICCIONES
- No cambiar las HTTPRoutes existentes más allá de añadir el filtro/auth del punto 1
  (hostnames y backendRefs intactos).
- No introducir un IdP externo si no existe ya: para las 3 UIs basta oauth2-proxy con
  usuarios sembrados en Vault.
- Zero credenciales en Git (todo ExternalSecret).

CRITERIOS DE ACEPTACIÓN
  curl -s https://prometheus.dev.lab/ -o /dev/null -w "%{http_code}" → 302/401 (no 200)
  Igual para alertmanager y mailpit.
  kubectl -n kiali-operator get kiali -o jsonpath='{.items[*].spec.auth.strategy}' → no vacío
  Login admin de Argo CD imposible con la contraseña inicial.
  Runbook de unseal presente y enlazado.
```

---

# PROMPT 2.5 — Hubble (T13)

> Insertar en PARTE IV entre PROMPT 2 y PROMPT 3. Autocontenido: el executor no necesita el resto del documento.

### PROMPT 2.5 — Hubble (T13): revertir la decisión "sin Hubble", evidencia continua de flujos y contención de relay

```text
CONTEXTO
Repositorio GitOps (jantolino/microservices-platform) sobre K8s single-node local que se
recrea con frecuencia para pruebas (apiserver 192.168.49.2:8443). Cilium es el CNI nativo
instalado en el bootstrap (bootstrap/01-cilium/cilium-values.yaml) con Hubble DESHABILITADO
por decisión de proyecto (líneas 22-24). Istio ambient: 11 namespaces enrolados, ztunnel L4
PERMISSIVE — el tráfico meshed llega por HBONE a :15008 y la identidad de origen queda
invisible para Cilium (limitación conocida y documentada; su solución — waypoints L7 — es
el prompt SIGUIENTE, no este). 122 políticas de red (3 CCNP + 107 CNP + 12 NP) con
default-deny en 12 namespaces de plataforma; kube-system (donde corren los agentes de Cilium
y correrán hubble-relay/hubble-ui) NO está entre ellos ni tiene labels PSA. Monitorización
con kube-prometheus-stack; patrón existente para métricas de red: config/prometheus-stack/
istio-monitors.yaml (PodMonitor ztunnel :15020, ServiceMonitor istiod :15014, gateway
:15090); el egress de Prometheus hacia sus targets está sujeto a su CNP (default-deny
egress en monitoring). Single-node con historial sensible de recursos (OOM del controller
de Argo CD, throttling de sidecars). La reversión de esta decisión es la tarea T13:
flow-visibility + alertas de seguridad.

PIEZA SENSIBLE: relay es el objetivo real, no la UI. Corre en kube-system (sin default-deny),
NO autentica a sus clientes y cualquiera que alcance hubble-relay:4245 streamea TODOS los
flujos del clúster (DNS, identidades, drops, mapa de dependencias — la información que no
se publica en la UI, disponible por otra puerta). Los 12 ns gobernados ya lo bloquean por
su egress default-deny; el hueco son los ns SIN gobernar: istio-system (exento por ADR),
kube-system mismo, o cualquier ns futuro que se cree sin las reglas de foundation.

ORDEN DE ARRANQUE DEL CLÚSTER: Cilium y Argo CD son bootstrap (helm directo, antes que
nada); cert-manager y la PKI de plataforma (platform-ca → platform-ca-issuer → 6
certificados) llegan DESPUÉS, vía orquestación de Argo CD. Consecuencia estructural: el TLS
de Hubble, si se activa, debe ser autosuficiente en t=0 — no puede depender de cert-manager
(ver FASE E).

HECHO clave: Hubble es un observador pasivo — el servidor Hubble corre embebido en el
propio agente de Cilium y observa desde los programas eBPF ya cargados. NI UNA regla de red
cambia por el flip. Relay necesita alcanzar a los agentes por TCP :4244 (interno al
DaemonSet, en kube-system, sin default-deny que lo afecte).

OBJETIVO

FASE A — El flip (bootstrap/01-cilium/cilium-values.yaml: único archivo existente de
        plataforma que se toca, salvo las excepciones B.2 y FASE E sobre el mismo archivo):
  A.1 Eliminar el bloque de deshabilitación (:22-24) y añadir — verificando antes contra
      `helm show values` de la versión del chart que usa el bootstrap:
        hubble:
          enabled: true
          relay:
            enabled: true
          ui:
            enabled: true
          metrics:
            enabled: ["flow", "dns", "drop", "tcp"]
            port: 9965
  A.2 Reemplazar el comentario de decisión por la reversión, con fecha (15-12-2026) y
      motivación: evidencia continua (verdicts de las 122 políticas, DNS, drops anómalos) y
      base de evidencia para el canary de waypoints del prompt siguiente.
  A.3 Aplicar por el mismo mecanismo que hoy instala Cilium en el bootstrap (idempotente:
      válido como upgrade en clúster vivo y en el próximo recreate).

FASE B — Métricas en el stack existente (archivos NUEVOS en config/prometheus-stack/):
  B.1 hubble-monitors.yaml siguiendo el patrón de istio-monitors.yaml: ServiceMonitor para
      el servicio de métricas de Hubble (:9965) y del agente (:9962) si aún no se scrapea.
      Verificar en el clúster el nombre real de los Services que crea el chart
      (kubectl get svc -n kube-system) antes de escribir los selectores.
  B.2 ÚNICO caso permitido de tocar una política existente: si la CNP de egress de
      Prometheus no cubre kube-system:9962/9965, añadir SOLO esas entradas a esa CNP
      (cambio mínimo, documentado en el propio archivo). Si ya existe regla intra-clúster
      que lo permite, no tocar nada.
  B.3 Si el provisioning de dashboards de Grafana está versionado en Git, importar los
      oficiales de Cilium/Hubble; si no lo está, dejar anotado (no inventar estructura).

FASE C — Alerta básica de DROPs (pilar 4 ZT):
  C.1 PrometheusRule (archivo nuevo) con alerta de picos de DROP sobre hubble_drop_total y
      hubble_flows_processed_total{verdict="DROPPED"} (verificar nombres contra /metrics
      antes de escribir la regla): rate sobre umbral durante 10m, severity warning, al
      Alertmanager existente. La alerta de expiración de certificados queda FUERA de este
      prompt (otro scope).

FASE D — Contención de relay (OBLIGATORIA — "hacer ya": 1 archivo nuevo, quirúrgico,
        kube-system, cero riesgo para Cilium porque selecciona SOLO el pod de relay):
  D.1 CNP de ingress sobre relay que permite :4245 únicamente desde la identidad del
      backend de hubble-ui. Verificar los labels/SA reales contra el pod vivo antes de
      escribir los selectores. Esbozo:
        apiVersion: cilium.io/v2
        kind: CiliumNetworkPolicy
        metadata:
          name: hubble-relay-allow-ui-only
          namespace: kube-system
        spec:
          endpointSelector:
            matchLabels:
              k8s-app: hubble-relay          # verificar contra el pod vivo
          ingress:
            - fromEndpoints:
                - matchLabels:
                    k8s:io.kubernetes.pod.namespace: kube-system
                    k8s-app: hubble-ui        # verificar identidad real del backend
              toPorts:
                - ports:
                    - port: "4245"
                      protocol: TCP
      Ubicación: archivo nuevo (p.ej. config/cilium/hubble-relay-network-policy.yaml),
      desplegado por el mismo mecanismo que el resto de config/. Da igual que relay venga
      del bootstrap: la CNP solo necesita que existan los labels del pod.
  D.2 Solo ingress. El egress de relay (agentes :4244 host-network, DNS) queda fuera:
      restringirlo exige tocar entidades host/remote-node (familia C1-01) y no compensa.
  D.3 Efecto colateral DECIDIDO: el port-forward directo del operador a relay llega como
      tráfico del nodo y queda cortado. Ruta del operador = kubectl exec -n kube-system
      ds/cilium -- hubble observe (socket local, confianza RBAC). NO añadir remote-node
      a la allowlist: reabriría la puerta estilo C1-01.
  D.4 Tras aplicar: verificar que las probes del kubelet a relay siguen pasando (mismo
      comportamiento que el resto de componentes con CNP vigentes; si la versión de Cilium
      no exime las probes del kubelet, añadir y documentar la excepción mínima).

FASE E — TLS del canal relay↔UI (OPCIONAL — "hacer cuando toque": multi-nodo, o antes si
        se quiere consistencia total del pilar 2). Diseño A — autosuficiente,
        bootstrap-compatible desde t=0, sin dependencia de cert-manager:
  E.1 En el mismo cilium-values.yaml de la FASE A:
        hubble:
          tls:
            auto:
              enabled: true
              method: cronJob       # genera en install + renueva via CronJob: cero deps
              certValidityDuration: 1095
          relay:
            tls:
              server:
                enabled: true       # el gRPC de relay también con TLS
      Con method: cronJob el chart crea además el secret de certificados cliente para la
      UI (hubble-ui-client-certs, desde Cilium 1.16) — verificar contra `helm show values`
      de la versión usada + kubectl get secret -n kube-system.
      Es un cambio de values puro: aplicable POST-INSTALL (helm upgrade del release) o en
      el próximo recreate — nada queda grabado en la instalación inicial.
  E.2 Notas operativas del TLS:
      - Quien consulte relay por gRPC (UI, o hubble --server via port-forward) necesita
        sus certificados cliente (el secret que crea el chart).
      - La ruta del operador (kubectl exec ds/cilium -- hubble observe, socket unix local)
        NO se ve afectada: confianza local gated por RBAC, sin TLS.
      - La CNP de relay (FASE D) es ORTOGONAL al TLS: una es control de red por identidad;
        la otra, cifrado + autenticación del canal. Conviven; ambas son post-install.
  E.3 Alternativa documentada (NO ejecutar en este prompt): Diseño B — PKI de plataforma,
      flip futuro a method: certmanager con certManagerIssuerRef → platform-ca-issuer
      (uniformidad de rotación: los "6 Certificate" pasarían a 7-8 en un solo punto de
      monitoreo, V3). Restricción estructural: cert-manager no existe cuando Cilium se
      instala, así que ese estado final NO puede vivir en los values del bootstrap
      (two-phase con ventana sin TLS en cada recreate). Dejarlo anotado como mejora
      futura; el flip es otro upgrade de values, sin lock-in.

ACCESO A LA UI: en esta fase SOLO port-forward (cilium hubble ui, o kubectl -n kube-system
port-forward svc/hubble-ui 12000:80). hubble-ui NO trae autenticación propia y la
información que gestiona es sensible: queda DESCARTADA su publicación por gateway. Si
algún día cambiara la decisión, es obligatorio el patrón basic-auth sidecar (como T-02) —
no hacerlo en este prompt.

DECISIONES (documentar en el PR con fecha):
  Hacer ya:            FASE D — CNP de relay (quirúrgica, 1 archivo, kube-system, cero
                       riesgo para Cilium: selecciona solo el pod de relay).
  Hacer cuando toque:  FASE E — mTLS UI↔relay (multi-nodo, o antes por consistencia del
                       pilar 2).
  Descartado:          namespace propio para la UI y toda la parte de gateway/publicación.

FACTORES DE OPERACIÓN (Cilium + Hubble premium) — tener en cuenta sin ampliar el scope:
  1. Flujos = ring buffer en memoria del agente: Hubble NO da histórico. Persistencia
     (p.ej. export a Loki) sería un prompt propio.
  2. La métrica `flow` es la más cara en cardinalidad (series por pod/verdict). Si el
     single-node la nota (agente o Prometheus), retirar `flow` y quedarse con dns/drop/tcp.
  3. Memoria del agente: con flow-metrics activo sube algo; knob de ajuste si hay presión:
     hubble.eventBufferCapacity (nodo con historial OOM — vigilar tras el sync).
  4. Residual asumido (familia C1-01): el :4244 de los agentes es host-network → no
     seleccionable por CNP. Documentar como trade-off, igual que los existentes.
  5. relay Service se queda SIEMPRE en ClusterIP (nunca NodePort/LB/Ingress).
  6. kubeProxyReplacement sigue ORTOGONAL a Hubble y fuera de este prompt: si se decide, es
     un cambio de recreate separado (borrar kube-proxy ANTES del bootstrap de componentes,
     k8sServiceHost 192.168.49.2, k8sServicePort 8443, socketLB.hostNamespaceOnly: true
     por ztunnel).

RESTRICCIONES
- Archivos que pueden cambiar: bootstrap/01-cilium/cilium-values.yaml + NUEVOS en
  config/prometheus-stack/ y config/cilium/ (la CNP de relay). Excepción única sobre
  archivos existentes: la entrada egress de B.2 si no existe.
- NO tocar config/ambient-enrollment/ ni ninguna otra CNP/NP/CCNP existente.
- NO habilitar Cilium L7 (proxy) ni kubeProxyReplacement en este cambio.
- Nada manual en el clúster que no quede en Git: el cambio debe sobrevivir al próximo
  recreate del clúster.
- NO intentar resolver desde Hubble la identidad enmascarada por HBONE: es el trabajo de
  los waypoints (prompt siguiente).

CRITERIOS DE ACEPTACIÓN (verificar y reportar)
  kubectl -n kube-system get pods | grep hubble → relay y ui Running, 0 restarts
  kubectl exec -n kube-system ds/cilium -- hubble status → OK, flujos activos
  kubectl exec -n kube-system ds/cilium -- hubble observe --verdict DROPPED --since 5m
    → drops con la política culpable (generar un flujo bloqueado conocido para probar)
  Flujos de referencia visibles y ALLOWED: ESO→Vault:8200 (ExternalSecrets siguen Ready)
    y consultas DNS de los toFQDNs del egress
  git diff --stat → cilium-values.yaml + solo archivos nuevos (+ B.2 si aplicó,
    documentado)
  Prom targets: métricas de Hubble UP; regla de DROPs presente y evaluando (FASE B/C)
  FASE D: un pod de prueba en un ns sin gobernar (p.ej. default) NO alcanza relay:4245 —
    drop visible en el propio Hubble: kubectl exec -n kube-system ds/cilium -- hubble
    observe --verdict DROPPED --to-pod kube-system/hubble-relay; la UI sigue streameando
    (identidad permitida); probes de relay OK
  FASE E (si se ejecutó): secret hubble-ui-client-certs presente; UI streameando flujos
    por canal TLS; la ruta exec (hubble observe via ds/cilium) sigue operativa sin certs
  Nodo estable: cilium agents sin OOM ni restarts; 0 CrashLoop en la plataforma tras sync
```

---

## Actualizar también el "Orden de ejecución recomendado"

```
PROMPT 1 (P0+P1: C2-01 → PSA → flips TLS)     ← CERRADO
        ↓
PROMPT 2 (P2: auth de UIs + Kiali + Argo CD + unseal)   ← CERRADO
        ↓
PROMPT 2.5 (T13: flip Hubble + métricas + alerta DROPs + CNP de relay
            [+ TLS del canal relay↔UI])   ← CERRADO (values de 00-cilium +
            config/cilium/: hubble-monitors, drop-alerts, CNP de relay)
        ↓
PROMPT 3 (P3: waypoints + AuthorizationPolicy fase 1)   ← ACTUALIZADO 15-12:
            baseline CCNP ya cubre HBONE para los pods del waypoint, Hubble ya
            activo (evidencia del canary), numeración bootstrap nueva
        ↓
re-escaneo (pilar 3: AuthorizationPolicy + waypoints en el inventario →
C3-01 CERRADO si los criterios se cumplen)
```


---

### PROMPT 3 — Autorización L7 fase 1 (P3): restaurar la identidad que HBONE enmascara

```text
CONTEXTO
Istio ambient con ztunnel L4 (PERMISSIVE) en 11 namespaces (matriz en
config/ambient-enrollment/namespaces-add-ambient-labels.yaml). Estado actual:
0 PeerAuthentication, 0 AuthorizationPolicy, 0 waypoints en todo el repo — sigue
siendo la brecha central (C3-01). Consecuencia estructural verificada en runtime
(config/ambient-enrollment/ambient-dataplane-baseline-ccnp.yaml, comentarios con
cilium monitor 2026-12-12): el tráfico meshed llega por HBONE (dst pod:15008) y
la identidad de origen queda INVISIBLE para Cilium — la allowlist por identidad
degenera a puerto (trade-off C1-01).
YA DISPONIBLE (PROMPT 2.5 ejecutado): Hubble activo con métricas
flow/dns/drop/tcp/port-distribution/icmp (:9965), relay/UI operativos, CNP de
contención de relay y alerta de DROPs en config/cilium/; métricas istio_tcp_* ya
scrapeadas (config/istio/istio-monitors.yaml). TLS de aplicación vigente
(PROMPT 1): Vault HTTPS+CA, PG hostssl, Redis TLS — el waypoint no los termina
(policy TCP sobre principals+puertos; el TLS de app sigue end-to-end).

OBJETIVO — fase 1 quirúrgica, SOLO dos flujos (los de mayor materialidad):
  1. ESO/VCO → Vault:8200 (el flujo de credenciales)
  2. clientes → PostgreSQL:5432 y Redis:6379 (los flujos de datos)

DISEÑO
  a) Waypoint proxy POR NAMESPACE en secrets-manager y data-services:
     - Gateway API: kind Gateway, gatewayClassName istio-waypoint, label
       istio.io/waypoint-for: service — istiod despliega el pod del waypoint
       dentro del namespace. Verificar gatewayClassName real contra el clúster
       (kubectl get gatewayclass) antes de escribir el recurso.
     - Label istio.io/use-waypoint: <nombre> SOLO en los Services vault,
       postgres y redis. NO waypoints "de todo el namespace".
  b) AuthorizationPolicy por flujo, targetRefs al Gateway del waypoint, source
     principals SPIFFE EXACTOS (cluster.local/ns/<ns>/sa/<sa>). Verificar el
     trustDomain real y los serviceAccounts vivos de ESO, VCO y los clientes de
     datos (GitLab, microservicios) ANTES de escribirlos — OJO: el VCO usa el SA
     default de secrets-manager (ver vault_seed_auth de bootstrap.sh).
  c) El pod del waypoint es un workload NUEVO en un namespace con default-deny.
     La CCNP ambient-dataplane-baseline (selector = label del namespace) ya le
     cubre probes del kubelet, HBONE :15008 y captura :15001 → no necesita CNP
     para el dataplane. SOLO si no arranca (xDS/SDS a istiod:15012 o DNS
     rechazados — verificar con `kubectl exec -n kube-system ds/cilium --
     hubble observe --verdict DROPPED`): archivo NUEVO
     config/ambient-enrollment/waypoints-*-network-policy.yaml con el egress
     mínimo documentado. PROHIBIDO tocar las CNPs existentes.
  d) Ubicación GitOps: config/istio/ (añadir a su kustomization) o carpeta
     nueva con su wrapper Application en bootstrap/05-platform-orchestration/
     siguiendo el patrón NN-config-*.yaml (verificar el wrapper de config-istio
     existente y su sync-wave).
  e) El denied de un waypoint NO aparece como drop de Cilium (la pierna HBONE
     sí está ALLOWED): se ve en los logs del pod waypoint y en las métricas
     istio_tcp_* (allowed/denied por destination principal). Hubble sirve para
     confirmar que el flujo llega al waypoint y no directo al backend.
  f) PSA: el pod del waypoint lo crea istiod dentro del namespace (enforce:
     baseline) — verificar que arranca sin violaciones PSA en eventos.

RESTRICCIONES CRÍTICAS
  - PROHIBIDO PeerAuthentication STRICT (regla permanente documentada en
    namespaces-add-ambient-labels.yaml:32-35: el apiserver no está meshed y
    rompe los webhooks de admission de cert-manager y security).
  - El waypoint añade un salto L7: canary de UN servicio (vault) primero,
    verifica ESO/VCO operativos (los ExternalSecrets pasan a Ready), luego
    continúa con postgres y redis.
  - No tocar CNPs/NPs/CCNP existentes ni config/ambient-enrollment/ salvo la
    excepción documentada del punto c).
  - Nada de esto puede romper el plano de recuperación: argocd e istio-system
    permanecen fuera de cualquier cambio.
  - Todo en Git (App of Apps): cero recursos aplicados a mano.

CRITERIOS DE ACEPTACIÓN
  Un pod de prueba con SA NO autorizado en secrets-manager NO alcanza
  vault:8200 (connection reset / denied en logs del waypoint), aunque la CNP
  permita el puerto.
  ESO/VCO → Vault: ExternalSecrets Ready; VCO reconcile sin errores.
  clientes→PG/Redis: GitLab operativo (verify-full / TLS según P1).
  kubectl get gateway -A → waypoints PROGRAMMED; pods Running, 0 violaciones PSA.
  hubble observe confirma que el flujo llega al waypoint (no directo al backend);
  istio_tcp_* distingue allowed/denied por principal.
```

---

### Orden de ejecución recomendado

```
PROMPT 1 (P0+P1: C2-01 → PSA → flips TLS)     ← CERRADO
        ↓
PROMPT 2 (P2: auth de UIs + Kiali + Argo CD + unseal)   ← CERRADO
        ↓
PROMPT 2.5 (T13: flip Hubble + métricas + alerta DROPs)   ← CERRADO
        ↓
PROMPT 3 (P3: waypoints + AuthorizationPolicy fase 1)   ← ACTUALIZADO 15-12
        ↓
re-escaneo (pilar 3 "autorización L7" cierra C3-01; T13 ya CERRADO: Hubble
activo, sin la nota "deshabilitado por decisión de proyecto")
```

---

## Notas de reproducción del escaneo

```bash
# Inventario de políticas (122 documentos esperados)
grep -rn '^kind: CiliumNetworkPolicy\|^kind: NetworkPolicy\|^kind: CiliumClusterwideNetworkPolicy' \
  k8s --include='*.yaml' | wc -l

# Reglas prohibidas (esperado: solo comentarios)
grep -rn '0\.0\.0\.0/0\|namespaceSelector: {}' k8s --include='*.yaml'

# Aislamiento del acoplamiento Istio (esperado: solo dentro de config/ambient-enrollment/)
grep -rln 'remote-node' k8s/platform --include='*.yaml'

# Flujo de credenciales (C2-01 — esperado tras PROMPT 1: 0 activos)
grep -rn 'http://vault' k8s/platform --include='*.yaml'

# PSA (esperado tras PROMPT 1: labels en los manifests de foundation)
grep -rn 'pod-security.kubernetes.io' k8s/bootstrap --include='*.yaml'
```
