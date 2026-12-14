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
| **T-02** | **MEDIO** | `config/prometheus-stack/prometheus-ingress-route.yaml`, `alert-manager-ingress-route.yaml`, `config/mailpit/mailpit-ingress-route.yaml`, `config/kiali/kiali-ingress-route.yaml` | UIs expuestas en el edge **sin autenticación**: Prometheus, Alertmanager y Mailpit sin login; la estrategia de Kiali no está definida (su CR no está en el repo). 16 HTTPRoutes publicados; ningún mecanismo basicAuth/oauth2/JWT en ninguno | Autenticación per-UI (oauth2-proxy o AuthorizationPolicy con JWT en el gateway) + Kiali CR en el repo con `auth.strategy` declarada |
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
| **1. Identidad verificable (workload + humano)** | Workload: mTLS L4 con identidad por pod en 11 namespaces (PERMISSIVE, sin enforcement). Humano: logins propios en 13 de 16 UIs | AuthorizationPolicy (L7), PeerAuthentication selectivo a futuro, autenticación para Prometheus/Alertmanager/Mailpit/Kiali, decisión SSO Argo CD |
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

- [ ] **T7 (T-02)** — Autenticación para Prometheus, Alertmanager y Mailpit (oauth2-proxy detrás del gateway o AuthorizationPolicy con JWT; evaluar `forwardAuth` del gateway API). **Criterio:** acceso anónimo desde el edge rechazado.
- [ ] **T8 (T-02)** — Kiali CR dentro del repo con `auth.strategy` declarada (token u openidconnect; anonymous prohibido). **Criterio:** el CR versionado en `config/kiali/`.
- [ ] **T9 (T-03)** — Argo CD: deshabilitar admin tras crear usuarios o integrar SSO. **Criterio:** login admin imposible con la contraseña inicial.
- [ ] **T10 (T-04)** — Runbook de unseal de Vault en el repo (o auto-unseal del entorno). **Criterio:** documento con los pasos tras reinicio de nodo.

### P3 — Autorización L7 (la que cierra el zero-trust)

- [ ] **T11 (C3-01)** — Waypoint + AuthorizationPolicy por flujo, fase 1: ESO→Vault:8200 y clientes→PostgreSQL/Redis. Los waypoints se enrollan por namespace/service con `istio.io/use-waypoint`. **Criterio:** un pod meshed sin identidad autorizada no alcanza el servicio aunque la CNP permita el puerto.
- [ ] **T12 (C1-03)** — Afilar el SMTP de Mailpit a los deployments reales emisores.
- [ ] **T13** — Revisar la decisión "sin Hubble" (`cilium-values.yaml:22`) o alternativa de flow-visibility + alertas de seguridad (DROPs anómalos, expiración de certificados).
- [ ] **T14 (C2-06)** — Mailpit STARTTLS (opcional, herramienta de desarrollo).
- [ ] **T15 (C2-07)** — ADR de aceptación del flujo plain-HTTP de Argo CD (válido single-node) con nota de revisión para multi-nodo.

### Verificaciones runtime pendientes (capítulo 1.4)

- [ ] **V1** — Logs de ztunnel: confirmar HBONE gateway→backends (C3-02).
- [x] **V2** — Kiali: `auth.strategy: anonymous` confirmado en vivo (14-12). Alimenta T8: el CR debe entrar al repo con token/u openidconnect.
- [ ] **V3** — Rotación de los 6 Certificate (renewBefore) sin reinicio.
- [~] **V4** — Parcial: ESO→Vault operativo vía HTTPS (ExternalSecrets Ready ⇒ verdict ALLOWED implícito); falta `cilium monitor`/`targets?state=down` formal para prometheus→targets.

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

### PROMPT 3 — Autorización L7 fase 1 (P3): restaurar la identidad que HBONE enmascara

```text
CONTEXTO
Istio ambient con ztunnel L4 (PERMISSIVE) en 11 namespaces. Escaneo del 13-12-2026:
0 PeerAuthentication, 0 AuthorizationPolicy, 0 waypoints en todo el repo. Consecuencia
estructural verificada en runtime (config/ambient-enrollment/ambient-dataplane-baseline-
ccnp.yaml, comentarios con cilium monitor 2026-12-12): el tráfico meshed llega por
HBONE (dst pod:15008) y la identidad de origen queda INVISIBLE para Cilium — la
allowlist por identidad degenera a puerto (trade-off C1-01: cualquier pod host-network
del nodo alcanza puertos de servicio). El 100% zero-trust exige autorización L7.

OBJETIVO — fase 1 quirúrgica, SOLO dos flujos (los de mayor materialidad):
  1. ESO/VCO → Vault:8200 (el flujo de credenciales)
  2. clientes → PostgreSQL:5432 y Redis:6379 (los flujos de datos)

DISEÑO
  a) Crea un waypoint proxy POR NAMESPACE para los namespaces implicados
     (secrets-manager, data-services), anuncia los servicios afectados con el label
     istio.io/use-waypoint. NO waypoints "de todo el namespace": solo los servicios
     vault, postgres y redis.
  b) AuthorizationPolicy sobre cada servicio anunciado, source principals EXACTOS
     (identidades SPIFFE de los service accounts reales de ESO, VCO, GitLab, etc.).
  c) Verifica el efecto en las métricas: los contadores istio_tcp_* deben distinguir
     ahora allowed/denied por identidad en ztunnel/waypoint.
  d) La capa CNP NO se toca en esta fase (sigue siendo la barrera de puerto/red).

RESTRICCIONES CRÍTICAS
  - PROHIBIDO PeerAuthentication STRICT (regla permanente documentada en
    namespaces-add-ambient-labels.yaml:32-35: el apiserver no está meshed y rompe
    los webhooks de admission de cert-manager y security).
  - El waypoint añade un salto L7: haz rollout canary de UN servicio (vault) primero,
    verifica ESO/VCO operativos (los ExternalSecrets pasan a Ready), luego continua.
  - Nada de esto puede romper el plano de recuperación: argocd e istio-system
    permanecen fuera de cualquier cambio.

CRITERIOS DE ACEPTACIÓN
  Un pod de prueba con SA NO autorizado en secrets-manager NO alcanza vault:8200
  (connection reset / authorization denied en logs del waypoint), aunque la CNP
  permita el puerto.
  ESO/VCO → Vault: ExternalSecrets en estado Ready; VCO reconcile sin errores.
  clientes→PG/Redis: GitLab operativo (verify-full / TLS según fase P1).
  kubectl get istio -n istio-system (o equivalentes) muestra waypoints healthy.
```

---

### Orden de ejecución recomendado

```
PROMPT 1 (P0+P1: C2-01 → PSA → flips TLS)     ← la brecha ALTA + lo ya documentado
        ↓
PROMPT 2 (P2: auth de UIs + Kiali + Argo CD + unseal)
        ↓
PROMPT 3 (P3: waypoints + AuthorizationPolicy fase 1)
        ↓
re-escaneo (este mismo documento se regenera: se espera C2-01..05, T-01..04 → CERRADOS
y C3-01 → EN PROGRESO; C1-01 queda compensado por L7 en los flujos de datos)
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
