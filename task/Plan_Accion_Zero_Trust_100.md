# Plan de acción hacia una arquitectura 100% Zero Trust

**Plataforma:** microservices-platform (minikube single-node, Cilium + Hubble, Istio 1.32.1, ArgoCD)
**Base:** evaluación quirúrgica del estado actual (informe `Informe_Evaluacion_Quirurgica_K8s.md`)
**Puntuación de partida:** 2,7 / 5
**Fecha:** 20 de diciembre de 2026

---

## 1. Qué significa "100% Zero Trust" en esta plataforma

No es un producto ni un modulo que se instala. Es una propiedad verificable de cada flujo y de cada acceso. Para esta plataforma, "100%" significa que se cumplen simultáneamente estas seis condiciones:

1. **Identidad de workload verificable en el 100% de los flujos.** Cada paquete lleva una identidad de pod (Cilium) y, cuando cruza el mesh, una identidad SPIFFE. No existen puertas de nodo que eviten la evaluación de identidad, salvo una excepción de sonda inventariada y auditada.
2. **Cifrado verificado en el 100% de los flujos este-oeste.** mTLS entre workloads del mesh o TLS nativo con validación de CA cuando el destino no está en el mesh. Ningún flujo de aplicación viaja en claro.
3. **Postura de workload verificada antes y durante la ejecución.** Imagen firmada y escaneada, PSA restricted donde aplica, sin tokens de API innecesarios, con detección de runtime.
4. **Identidad de usuario centralizada.** Un IdP autohospedado (Keycloak, OIDC) con MFA para todas las UIs; sin contraseñas locales de admin; tokens de corta duración.
5. **Datos y secretos protegidos.** Cifrado en reposo, credenciales por cliente, sin superusuario compartido, auditoría de cada acceso a secretos.
6. **Gobernanza automática.** Las reglas se expresan como código, se validan en CI en cada PR y dejan evidencia verificable. Una regla que no se puede verificar no existe.

La condición 1 es la que hoy está más lejos: 35 reglas abren a `host`/`remote-node` y 24 están fuera del fichero de sondas.

---

## 2. Arquitectura objetivo

### 2.1 Plano de identidad

```
Usuario (Keycloak OIDC/MFA)
   │
   ▼
Gateway (istio-ingressgateway) ── mTLS/TLS ──► Sidecar (SPIFFE) ──► Workload
   │                                              │
   │                                              ├── Cilium identity (labels de pod)
   │                                              └── AuthorizationPolicy L4/L7
   ▼
Apiserver (entity kube-apiserver) ──► Admission (PSA + firmas) ──► Runtime (Tetragon)
```

- **Cilium identity** sigue siendo la identidad de red primaria: se evalúa en el dataplane y no depende del mesh.
- **SPIFFE** se añade como identidad de aplicación en los namespaces con sidecar; permite `AuthorizationPolicy` y mTLS.
- **La identidad de nodo** solo se usa para el kubelet (sondas) y para los agentes hostNetwork (Cilium, Hubble, node-exporter). Se declara explícitamente y se audita.
- **La identidad de usuario** se centraliza en Keycloak (autohospedado en el clúster, namespace `identity`) y se propaga al gateway y a las UIs mediante OIDC. Se eliminan los admin locales, salvo el break-glass documentado.

### 2.2 Plano de red

- Default-deny en **todos** los namespaces de plataforma, incluidos `kube-system` e `istio-system`, con reglas explícitas por componente.
- Una sola puerta host por namespace: la de sonda, con puertos inventariados.
- DNS L7 por componente, con `matchName` para cada `toFQDNs`; sin reglas `dns: []` que permitan todo.
- Egress por FQDN y por identidad; el gateway solo puede alcanzar los servicios que publica.
- El Gateway acepta rutas solo de namespaces con `part-of=microservices-platform` y valida la propiedad del hostname.

### 2.3 Plano de criptografía

- mTLS **STRICT** en los namespaces sin webhooks de admisión: `notifications`, `devops-tools`, `headlamp`, `kiali-operator`, `microservices`.
- mTLS **PERMISSIVE** solo donde el apiserver llama a un webhook: `cert-manager`, `security` (ESO), `secrets-manager` (VCO/injector), `monitoring` (prometheus-operator), `repositories` (webhook de cert-manager de GitLab) y `data-services` (operador CNPG). Para pasar a STRICT en estos tres últimos, primero hay que excluir los pods de webhook de la inyección (`sidecar.istio.io/inject: "false"`) y verificar que el apiserver los alcanza.
- `BackendTLSPolicy` para las 16 rutas del gateway, con validación de CA y hostname.
- TLS nativo en todos los servicios que exponen un listener: Vault, PostgreSQL, Redis, RabbitMQ, Prometheus, Grafana, Kiali, Jenkins, SonarQube, Nexus, GitLab, OpenSearch, Mailpit, Headlamp, Tempo.
- ServiceMonitors con `scheme: https` y CA de plataforma para todos los endpoints TLS.

### 2.4 Plano de datos y secretos

- Vault como único almacén de credenciales; ningún secreto en Git.
- Roles de PostgreSQL por cliente; el superusuario solo para el operador CNPG.
- ACL de Redis por cliente.
- Auditoría de Vault rotada y enviada a OpenSearch.
- Cifrado etcd en reposo.
- Copias de seguridad de Vault, PostgreSQL y etcd probadas.

### 2.5 Plano de postura y runtime

- PSA `restricted` en los namespaces sin pods hostNetwork ni privileged.
- Admisión de imágenes firmadas (cosign) o al menos verificación de digest y escaneo bloqueante.
- Tetragon o Falco para detectar exec, escalada de privilegios, escritura en `/etc`, egress anómalo.
- `automountServiceAccountToken: false` por defecto; excepciones documentadas.

### 2.6 Plano de visibilidad y gobernanza

- Política de auditoría de Kubernetes enviada a OpenSearch.
- Flujos de Hubble, métricas de drops y logs de acceso del mesh correlacionados.
- `check-cnp-doors.py` en CI, con fallo bloqueante.
- Evidencias E-01..E-42 adjuntas a cada PR.
- Revisión trimestral de Zero Trust con scorecard.

---

## 3. Workstreams y tareas

Cada tarea tiene identificador, acción, artefactos, verificación, evidencia, prioridad y esfuerzo estimado (S = menos de 1 día, M = 1-3 días, L = más de 3 días).

### WT1 — Identidad de workload y de nodo

| ID | Acción | Artefactos | Verificación | Evidencia | Pri. | Esfuerzo |
|---|---|---|---|---|---|---|
| ZT-01 | Corregir `fromEntities: ost]` → `[host]` en las 11 CNP de sonda y verificar bytes | `platform/config/ambient-enrollment/00-probe-exceptions.yaml` | `grep -c 'fromEntities: \[host\]'` = 11; `hexdump` de una línea; ArgoCD `Synced` | E-09 corregida | P0 | S |
| ZT-02 | Reconstruir las excepciones de sonda desde el inventario real (T-0.3): un puerto por sonda, no por servicio | `00-probe-exceptions.yaml` | Cada puerto tiene origen en E-03; 0 puertos de aplicación | E-03 + E-09 | P0 | M |
| ZT-03 | Centralizar todas las puertas host del repositorio en `00-probe-exceptions.yaml`; eliminar las duplicadas de las políticas base | 24 reglas en `platform/components/**` y `platform/config/**` | `check-cnp-doors.py` devuelve 0 puertas host fuera del fichero | E-09 + diff | P1 | M |
| ZT-04 | Unificar el acceso al apiserver: sustituir `toEntities: host` por `kube-apiserver` en `redis-operator` y verificar que la entidad matchea | `redis-operator-network-policy.yaml` | `cilium policy get`; prueba de conectividad | E-18 | P1 | S |
| ZT-05 | Censo de ServiceAccounts `default` y creación de SA dedicados donde falte | values de Jenkins, SonarQube, Nexus, GitLab, Trivy, OpenSearch | `kubectl get sa -n <ns>`; ningún Deployment usa `default` | E-33 | P1 | M |
| ZT-06 | Verificar y corregir los principals de las AP de Redis y RabbitMQ; añadir el principal del gateway o excluir 15671 | `02-mesh-security.yaml` | Prueba positiva GitLab→Redis y gateway→RabbitMQ UI; prueba negativa con pod de prueba | E-35 | P0 | S |
| ZT-07 | Declarar la identidad de nodo del kubelet como excepción auditada (sondas) y de los agentes hostNetwork (Cilium, Hubble, node-exporter) | `00-probe-exceptions.yaml`, `prometheus-scrape-network-policy.yaml` | `cilium endpoint get` de un pod de sonda; documentación en el fichero | E-09 | P1 | S |
| ZT-08 | Implantar Keycloak como IdP de plataforma (namespace `identity`, CNPG dedicado, realm `platform`, OTP obligatorio) e integrar OIDC/SSO en ArgoCD, Grafana, Kiali, Headlamp, Vault, GitLab, Jenkins, SonarQube, Nexus, pgAdmin, RabbitMQ y OpenSearch; diseño de referencia en 3.1 | `platform/components/identity/**`, `platform/config/identity/**`, `bootstrap/04-argocd/argocd-values.yaml`, values de cada componente | Login con Keycloak y OTP en cada UI; 0 admin locales salvo break-glass; access token ≤ 15 min | E-41 | P1 | L |
| ZT-09 | Desactivar `automountServiceAccountToken` por defecto y documentar excepciones | values de cada componente | `kubectl get pod -o jsonpath` sin token salvo excepción | E-33 | P2 | M |

### WT2 — Segmentación de red

| ID | Acción | Artefactos | Verificación | Evidencia | Pri. | Esfuerzo |
|---|---|---|---|---|---|---|
| ZT-10 | Default-deny en `istio-system` con reglas explícitas para xDS (15012), webhook (15017), gateway (80/443/15021) y ztunnel (15020) | nuevo `platform/config/istio/istio-system-network-policy.yaml` | `cilium endpoint get`; prueba negativa | E-20 | P1 | M |
| ZT-11 | Proteger `kube-system` con una CNP de default-deny y reglas para Cilium, Hubble, CoreDNS y kubelet | nuevo `platform/config/cilium/kube-system-network-policy.yaml` | Prueba negativa desde un pod del scope | E-21 | P1 | M |
| ZT-12 | Cambiar `allowedRoutes` del Gateway de `All` a `Selector` con `part-of: microservices-platform`; validar hostname por namespace | `platform/components/service-mesh/istio/gateway.yaml` | Una HTTPRoute de un namespace no etiquetado no se acepta | E-22 | P1 | S |
| ZT-13 | Completar las allowlists DNS de `toFQDNs` (Jenkins, GitLab, SonarQube, Nexus, Trivy, ArgoCD) y eliminar reglas `dns: []` | `jenkins-network-policy.yaml`, `gitlab-network-policy.yaml`, etc. | `dig` desde cada pod; `hubble observe` de DNS | E-23 | P1 | S |
| ZT-14 | Egress del gateway restringido a los servicios publicados; egress de istiod restringido a los sidecars | `istio-system-network-policy.yaml` | `hubble observe`; prueba negativa | E-20 | P1 | M |
| ZT-15 | Acotar `remote-node` de CoreDNS a los CIDR de nodo o documentar la excepción | `coredns-ingress-protection.yaml` | `cilium policy get`; documentación | E-09 | P2 | S |
| ZT-16 | Verificar que no quedan `ANY-PEER`, `169.254.0.0/16`, puertos 15001/15008 ni `toEntities: cluster` | todo el repo | `check-cnp-doors.py` en verde | E-40 | P0 | S |

### WT3 — Criptografía

| ID | Acción | Artefactos | Verificación | Evidencia | Pri. | Esfuerzo |
|---|---|---|---|---|---|---|
| ZT-17 | Pilot de mTLS STRICT por namespace en `notifications`, `devops-tools`, `headlamp`, `kiali-operator` y `microservices`; en `monitoring`, `repositories` y `data-services`, excluir antes los pods de webhook (`sidecar.istio.io/inject: "false"`) o mantener PERMISSIVE | `PeerAuthentication` por namespace | `istioctl authn tls-check`; prueba positiva y negativa | E-36 | P1 | M |
| ZT-18 | `BackendTLSPolicy` para las 16 rutas del gateway, con CA de plataforma y hostname | `platform/config/**/*-backend-tls-policy.yaml` | `curl` desde el gateway; código HTTP válido | E-37 | P1 | M |
| ZT-19 | Inventario de listener TLS de todos los servicios y corrección de los que faltan (Tempo, GitLab, Jenkins, Headlamp, SonarQube, Kiali, Mailpit) | values de cada componente | `openssl s_client` o `curl -k` según el servicio | E-38 | P1 | L |
| ZT-20 | ServiceMonitors con `scheme: https` y CA para todos los endpoints TLS | `platform/config/**/*-service-monitor.yaml` | Prometheus targets UP | E-39 | P1 | S |
| ZT-21 | Rotación y ciclo de vida de certificados; prueba de renovación | cert-manager, Vault PKI | Renovación sin caída | E-38 | P2 | M |
| ZT-22 | mTLS de cliente para Vault y PostgreSQL donde el chart lo soporte | `vault-values.yaml`, CNPG | `vault read` con certificado de cliente | E-38 | P2 | M |

### WT4 — Datos y secretos

| ID | Acción | Artefactos | Verificación | Evidencia | Pri. | Esfuerzo |
|---|---|---|---|---|---|---|
| ZT-23 | Rol propio para pgAdmin; eliminar el superusuario de su ExternalSecret | `pgadmin-es.yaml`, `postgres-app-init-job.yaml` | Login de pgAdmin; acceso denegado a otras DB | E-30 | P1 | S |
| ZT-24 | Retirar el superusuario de todos los clientes; rotarlo y dejarlo solo para CNPG | `postgres-es.yaml`, clientes | `\c` denegado entre DB | E-30 | P1 | M |
| ZT-25 | Rotación del log de auditoría de Vault (logrotate copytruncate o CronJob) y prueba del fail-closed — **DESCARTADA (decisión del usuario, 19-dic-2026):** plataforma de lab efímera que no corre 6 meses continua; el PVC `audit` de 2Gi basta. Si algún día se llenara, el síntoma es fail-closed evidente y se reactivaría esta tarea | `vault-values.yaml` | Tamaño acotado; Vault healthy | E-31 | P1 | S |
| ZT-26 | Cifrado etcd en reposo (KMS o secret box) | configuración del apiserver de minikube | `etcdctl` no muestra secretos en claro | E-32 | P2 | M |
| ZT-27 | Censo de secretos en Git y migración a Vault/ESO | todo el repo | `grep` de contraseñas; 0 secretos en claro | E-32 | P2 | M |
| ZT-28 | Copias de seguridad y restauración probadas de Vault, PostgreSQL y etcd | runbook | Restauración en un clúster de prueba | E-42 | P2 | L |

### WT5 — Postura y runtime

| ID | Acción | Artefactos | Verificación | Evidencia | Pri. | Esfuerzo |
|---|---|---|---|---|---|---|
| ZT-29 | PSA `restricted` en los namespaces sin hostNetwork ni privileged; mantener baseline donde corresponda | `bootstrap/03-foundation/namespaces/*.yaml` | `kubectl apply --dry-run=server` de un pod no conforme | E-41 | P2 | M |
| ZT-30 | Admisión de imágenes firmadas (cosign) o verificación de digest + escaneo bloqueante | Kyverno/VAP, Trivy | Pod con imagen no firmada rechazado | E-41 | P2 | L |
| ZT-31 | Tetragon o Falco con reglas de exec, escalada y egress anómalo | `platform/components/security/tetragon/` | Eventos en OpenSearch; alerta | E-42 | P2 | L |
| ZT-32 | Auditoría de `automountServiceAccountToken` y eliminación de tokens innecesarios | values | `kubectl get pod -o jsonpath` | E-33 | P2 | S |
| ZT-33 | Network policy para Jobs: verificar que conservan identidad de pod sin sidecar | `00-probe-exceptions.yaml`, CNP de Jobs | `cilium endpoint get` de un Job | E-12 | P1 | S |
| ZT-34 | Revisión de Pod Security Standards y corrección de violaciones | namespaces | `kubectl label --dry-run` | E-41 | P2 | M |

### WT6 — Observabilidad y auditoría

| ID | Acción | Artefactos | Verificación | Evidencia | Pri. | Esfuerzo |
|---|---|---|---|---|---|---|
| ZT-35 | Política de auditoría de Kubernetes y envío a OpenSearch | flags del apiserver de minikube | Eventos de auditoría en el índice | E-42 | P2 | M |
| ZT-36 | Retención y correlación de flujos, drops y logs de acceso del mesh | OpenSearch, Prometheus | Dashboard operativo | E-42 | P2 | M |
| ZT-37 | Alertas de drops, denegaciones de AP y accesos a Vault | PrometheusRule | Alerta de prueba | E-40 | P2 | S |
| ZT-38 | Runbooks de respuesta a incidentes de identidad y red | docs | Simulacro | E-42 | P3 | M |
| ZT-39 | Estructura de evidencias `evidencia/prompt3/fase<N>/E-<nn>-<slug>.txt` | nuevo árbol | E-01..E-42 completas | E-01..E-42 | P0 | S |

### WT7 — Gobernanza y automatización

| ID | Acción | Artefactos | Verificación | Evidencia | Pri. | Esfuerzo |
|---|---|---|---|---|---|---|
| ZT-40 | Implementar `platform/ci/check-cnp-doors.py`: fallo si hay puertas host fuera del fichero de sondas, `169.254`, 15001/15008, `ANY-PEER`, `toEntities: cluster` o ficheros `*-required-from-enrollment` | nuevo script | Ejecución local y en CI | E-40 | P0 | M |
| ZT-41 | Pipeline de CI: `kubectl diff`, validación de CRDs, `check-cnp-doors.py`, tests de políticas y scorecard | `.github/workflows/` o equivalente | PR bloqueado si falla | E-40 | P1 | M |
| ZT-42 | Regla de nacimiento en el README: toda CNP nueva nace con su excepción de sonda y sin puertas host | `README.md` | Revisión de PR | E-42 | P1 | S |
| ZT-43 | Plantillas de evidencia por compuerta y por hallazgo | `evidencia/` | E-01..E-42 | E-01..E-42 | P0 | S |
| ZT-44 | Revisión trimestral de Zero Trust con scorecard y planes de acción | docs | Acta y scorecard | E-42 | P3 | S |

### WT8 — Operación y ruptura de emergencia

| ID | Acción | Artefactos | Verificación | Evidencia | Pri. | Esfuerzo |
|---|---|---|---|---|---|---|
| ZT-45 | Procedimiento de break-glass: unseal de Vault, admin de ArgoCD, restauración de etcd | runbook | Simulacro | E-42 | P1 | S |
| ZT-46 | SLOs y presupuesto de errores para los servicios de plataforma | docs | Revisión mensual | E-42 | P3 | S |
| ZT-47 | Rollback documentado de STRICT, PA y AP | runbook | Prueba en clúster de validación | E-42 | P1 | S |
| ZT-48 | Formación del equipo en identidad, políticas y respuesta a incidentes | docs | Asistencia | E-42 | P3 | S |
| ZT-49 | Automatizar el reinicio post-sync del flip (hook `PostSync` o Job por lotes) y verificar `2/2` tras un recreate | `200-config-ambient-enrollment.yaml`, runbook | Recreate de prueba; censo `2/2`; `cilium endpoint get` | E-12 | P1 | M |

### 3.1 Diseño de referencia: Keycloak como IdP de plataforma (ZT-08)

**Decisión.** No hay un IdP corporativo disponible, así que el IdP se autohospeda como un componente más de la plataforma (GitOps, CNP, backups, evidencias). Se elige **Keycloak** y se descarta **Dex**: Dex es un federador, no un gestor de identidades (no ofrece MFA propio ni consola de administración); Keycloak aporta usuarios locales, OTP, políticas de contraseña y federación futura (GitHub, LDAP) sin cambiar de producto. Authelia o Zitadel son alternativas más ligeras si más adelante interesa reducir huella. La opción de transición (mantener una autenticación por herramienta y documentar la brecha) queda descartada con esta decisión.

**Alcance por niveles:**

- **Nivel A (comprometido, ZT-08):** SSO + MFA para las UIs y backends con soporte OIDC. No toca el apiserver y es lo que cierra N-13.
- **Nivel B (opcional, Fase 4):** identidad para `kubectl` ligando el RBAC del clúster a los grupos del IdP. Requiere recrear minikube con `--extra-config=apiserver.oidc-issuer-url`, `--oidc-username-claim`, `--oidc-groups-claim` y `--oidc-ca-file`, y usar `kubectl oidc-login` en los clientes. No es requisito del 100% ZT si el nivel A está completo.

**Topología.**

| Elemento | Decisión |
|---|---|
| Namespace | `identity`, con default-deny y sidecar Istio; se añade a la lista de STRICT de ZT-17 |
| Despliegue | Application de ArgoCD (`platform-keycloak`), ordenada detrás de CNPG y cert-manager; manifests o chart en Git (el operador oficial es opcional si se quiere realm-import como CR) |
| Base de datos | clúster CNPG `keycloak` dedicado, una instancia pequeña con backups activados; nunca compartir instancia con las aplicaciones. **⚠ DESCARTADO por decisión del usuario (lab efímero): se usa la base `keycloak` del cluster CNPG compartido `postgres` en data-services — rol+credencial vía postgres-app-init-job + ESO; en producción volver al dedicado** |
| Exposición | Gateway de Istio existente; hostname tipo `keycloak.<ip-de-nodo>.nip.io` con certificado de cert-manager y la CA de plataforma; TLS termina en el gateway y dentro del mesh viaja mTLS |
| Runtime | 1 réplica; requests 250m/512Mi, limits 500m/1Gi; hostname estricto y proxy headers según versión (en 26.x, `KC_PROXY_HEADERS`) |
| Realm | `platform`; el realm `master` queda exclusivamente como break-glass |
| Grupos | `platform-admins`, `developers`, `viewers`; claim `groups` mapeado en todos los clientes |
| MFA y sesión | OTP (TOTP) como required action obligatorio; detección de fuerza bruta; política de contraseña (longitud ≥ 12, historial, sin pista) |
| Tokens | access token 15 min; refresh token con rotación y revocación por reuso |

**Matriz de integración (nivel A).**

| Herramienta | Mecanismo | Nota de aceptación |
|---|---|---|
| ArgoCD | `oidc.config` en `argocd-cm` + RBAC por grupos en `policy.csv` | admin local solo como break-glass por port-forward (ZT-45) |
| Grafana | `auth.generic_oauth`, roles por grupos | admin local de emergencia documentado |
| Vault | auth method `oidc` (JWT) | para humanos (las máquinas siguen con AppRole); reduce tokens de larga vida (enlaza con ZT-22) |
| Kiali | `auth: openid` | mapear grupos a los ServiceAccounts de Kiali |
| Headlamp | OIDC propio | el RBAC efectivo sobre el API del clúster requiere el nivel B |
| GitLab | OmniAuth OIDC | bloquear el sign-up local tras migrar usuarios |
| Jenkins | plugin de OIDC (p. ej. `oic-auth`) | desactivar la base de usuarios propia |
| SonarQube | OIDC según edición; en Community, oauth2-proxy delante | verificar la edición instalada antes de planificar |
| Nexus | OSS sin OIDC nativo: oauth2-proxy o basic-auth actual como capa | mismo patrón de puerta en el gateway |
| pgAdmin | `OAUTH2_*` nativo | junto con el rol propio de BD (ZT-23) |
| RabbitMQ | plugin OAuth 2.0 (JWT en API y UI) | revisar el principal del gateway (ZT-06) al cambiar el acceso a 15671 |
| OpenSearch Dashboards | security plugin con OIDC | roles desde el claim `groups` |

**Puertas Cilium de `identity`.**

- Default-deny de entrada y salida.
- Entrada a `keycloak:8080` desde `istio-system` (gateway) y desde cada namespace con cliente OIDC: `argocd` (ArgoCD), `monitoring` (Grafana), `secrets-manager` (Vault), `headlamp`, `kiali-operator` (Kiali), `repositories` (GitLab), `devops-tools` (Jenkins, SonarQube, Nexus), `data-services` (pgAdmin, RabbitMQ), el namespace de OpenSearch y el de oauth2-proxy si se usa. Backchannel mínimo: `token`, `certs` (JWKS), `userinfo`, `logout`.
- Entrada al PostgreSQL de Keycloak: solo desde el propio Keycloak.
- Salida: PostgreSQL (5432), DNS (53) y, si se activa la recuperación por correo, Mailpit (SMTP). Cero egreso a Internet.

**Orden de implantación.**

1. Clúster CNPG `keycloak` y certificado.
2. Keycloak con bootstrap declarativo del realm; admin temporal deshabilitado al terminar.
3. Clientes y mappers (`argocd`, `grafana`, `vault`, ...).
4. Integraciones herramienta a herramienta; criterio de salida por herramienta: login con Keycloak + OTP verificado + admin local desactivado o documentado como break-glass.
5. Endurecimiento: OTP obligatorio, fuerza bruta, política de contraseña.
6. Backup CNPG + export del realm a Git como evidencia (E-41) y simulacro de restauración.

**Riesgos propios del IdP.** (1) Pasa a ser dependencia Tier-0: si cae, no hay logins nuevos; el break-glass de ArgoCD y el admin de `master` mantienen la operación. (2) La configuración hecha en la UI deriva de Git: export periódico del realm. (3) El nodo single-node ya está justo de presupuesto (N-07): medir antes de desplegar y subir `--cpus`/`--memory` de minikube si es necesario. (4) Sin SMTP real no hay autorecuperación de contraseña: en demo la restablece un admin; Mailpit permite probar el flujo.

---

## 4. Hoja de ruta

### Fase 0 — Desbloqueo y evidencia (días 0-7)

Objetivo: que el flip se pueda aplicar y que exista evidencia.

- ZT-01, ZT-02, ZT-06, ZT-07, ZT-16, ZT-39, ZT-40, ZT-43, ZT-45.
- Compuerta G0: ArgoCD `Synced` + `Healthy`; `check-cnp-doors.py` en verde; E-01..E-09 completas.

### Fase 1 — Identidad y red (días 8-30)

Objetivo: cerrar los bypasses de identidad y segmentar el mesh y el sistema.

- ZT-03, ZT-04, ZT-05, ZT-09, ZT-10, ZT-11, ZT-12, ZT-13, ZT-14, ZT-23, ZT-25, ZT-33, ZT-42, ZT-49.
- Compuerta G1: 0 puertas host fuera del fichero de sondas; `istio-system` y `kube-system` con default-deny; pgAdmin con rol propio; auditoría de Vault rotada (excluida — ZT-25 descartada por decisión del usuario); recreate de prueba con censo `2/2`.

### Fase 2 — Criptografía, datos y admisión (días 31-90)

Objetivo: cifrado verificable y postura de workload.

- ZT-17, ZT-18, ZT-19, ZT-20, ZT-21, ZT-24, ZT-26, ZT-27, ZT-29, ZT-30, ZT-32, ZT-34, ZT-35, ZT-36.
- Opcional: adelantar el despliegue de Keycloak (primera mitad de ZT-08) a esta fase, para que las integraciones de Fase 3 no dependan del aprovisionamiento.
- Compuerta G2: STRICT en los namespaces sin webhooks; 16 rutas con BackendTLSPolicy; 0 superusuario compartido; PSA restricted donde aplica.

### Fase 3 — Usuario, runtime y correlación (días 91-180)

Objetivo: identidad humana y detección.

- ZT-08, ZT-22, ZT-28, ZT-31, ZT-37, ZT-38, ZT-41, ZT-47.
- Compuerta G3: SSO/MFA vía Keycloak en las UIs del alcance; simulacro de IdP caído superado; Tetragon/Falco activo; auditoría de Kubernetes correlacionada; CI bloqueante.

### Fase 4 — Certificación y mejora continua (días 181-365)

Objetivo: demostrar el 100% y mantenerlo.

- ZT-44, ZT-46, ZT-48 y revisión de los DoD.
- Compuerta G4: scorecard ≥ 4/5 en los seis pilares; recreación desde cero sin pasos manuales; revisión trimestral.

---

## 5. Definition of Done: 100% Zero Trust

El 100% se certifica cuando se cumplen **todas** estas condiciones, con evidencia:

1. `check-cnp-doors.py` devuelve 0 puertas host fuera de `00-probe-exceptions.yaml`, 0 `169.254`, 0 puertos 15001/15008, 0 `ANY-PEER`, 0 `toEntities: cluster` y 0 ficheros `*-required-from-enrollment`.
2. El 100% de los pods del scope tiene 2 contenedores (`2/2`) o una excepción documentada (hostNetwork, Job, webhook).
3. `cilium endpoint get` muestra identidad de pod, no `host`, en Vault, PostgreSQL, Redis, RabbitMQ y ExternalSecrets.
4. mTLS STRICT en todos los namespaces sin webhooks; PERMISSIVE solo donde el apiserver llama a un webhook, con justificación escrita.
5. Las 16 rutas del gateway tienen `BackendTLSPolicy` o mTLS verificado.
6. Todos los servicios con listener TLS usan la CA de plataforma y sus ServiceMonitors usan `scheme: https`.
7. Ningún workload usa el SA `default`; `automountServiceAccountToken` está en `false` salvo excepción documentada.
8. SSO/MFA vía Keycloak en todas las UIs del alcance; 0 admin locales (solo break-glass documentado); access tokens de 15 min o menos; simulacro de IdP caído superado.
9. 0 superusuario compartido; credenciales por cliente; pgAdmin con rol propio.
10. Auditoría de Kubernetes, Vault y flujos de red enviada a OpenSearch y correlacionada.
11. Admisión de imágenes firmadas y PSA restricted en los namespaces elegibles.
12. Tetragon/Falco activo con alertas de exec, escalada y egress anómalo.
13. CI bloqueante en cada PR con `check-cnp-doors.py` y tests de políticas.
14. Evidencias E-01..E-42 completas y adjuntas a los PR.
15. Recreación del clúster desde cero sin pasos manuales no documentados (I-10).
16. Break-glass probado y documentado.
17. etcd cifrado en reposo.
18. Copias de seguridad y restauración probadas.
19. Conteo de políticas documentado y coincidente con el inventario real.
20. Scorecard ≥ 4/5 en los seis pilares, revisado trimestralmente.

---

## 6. Riesgos y contrapartidas

| Riesgo | Impacto | Mitigación |
|---|---|---|
| Activar STRICT global rompe los webhooks de cert-manager, ESO y VCO | Caída de admisión y de sincronización | STRICT solo por namespace sin webhooks; PERMISSIVE documentado en el resto |
| Quitar puertas host rompe las sondas y deja pods `NotReady` | Caída de disponibilidad | Inventariar sondas en runtime antes; un puerto por sonda; probar en canary |
| Reducir puertos de sonda puede dejar fuera un puerto real | Pods `NotReady` | E-03 completo; `cilium monitor --type drop` durante 5 min por lote |
| El sidecar consume CPU y memoria y excede la cuota de `microservices` | Pods `Pending` | Ampliar cuota o bajar el proxy a 25m/32Mi; medir antes del lote L7 |
| Los principals de las AP no existen o están mal nombrados | GitLab→Redis o RabbitMQ dejan de funcionar | `kubectl get sa -n <ns>`; prueba positiva antes de aplicar |
| El gateway no presenta principal SPIFFE y la AP de RabbitMQ deniega la UI | La consola 15671 deja de responder | Añadir principal del gateway o excluir 15671 de la AP |
| Sin inventario de sondas, la excepción se queda corta o ancha | Bypass de identidad o caída | E-03 obligatoria; revisión por pares |
| La auditoría de Vault llena el PVC | Vault fail-closed | Rotación y alerta de tamaño |
| La admisión de firmas bloquea imágenes no firmadas | Despliegues fallidos | Firmar primero; modo audit antes de enforce |
| Keycloak se convierte en dependencia Tier-0: si cae, no hay logins nuevos | Bloqueo operativo | Break-glass de ArgoCD y admin de `master` por port-forward; monitorización del IdP; recursos garantizados |
| El realm se configura en la UI y deriva de Git | Identidad no reproducible | Bootstrap declarativo + export periódico del realm a evidencia |
| Keycloak + su PostgreSQL no caben en el nodo single-node | Pods `Pending` | Medir presupuesto (N-07); 250m/512Mi + 250m/256Mi; subir `--cpus`/`--memory` si hace falta |

---

## 7. Qué no hacer

- **No activar PeerAuthentication STRICT global.** Rompe los webhooks de admisión porque el apiserver no está en el mesh.
- **No eliminar las puertas host sin sustituirlas por la excepción de sonda exacta.** Los pods quedarían `NotReady`.
- **No abrir `host` a puertos de aplicación** (5432, 6379, 5671, 8200) para "que funcionen las sondas". Es exactamente el bypass que se quiere cerrar.
- **No re-enrolar namespaces en ambient ni crear waypoints.** La decisión es sidecar.
- **No borrar ztunnel ni tocar su configuración.** Queda desplegado e inactivo por diseño.
- **No compartir el superusuario de PostgreSQL** "para simplificar". Es la brecha H-04.
- **No dejar la gobernanza para el final.** Sin `check-cnp-doors.py` y sin evidencias, el 100% no es demostrable.
- **No usar el realm `master` de Keycloak para los usuarios de plataforma.** Master es solo la llave de emergencia; los usuarios viven en el realm `platform`.
- **No exponer Keycloak por NodePort directo.** Siempre a través del Gateway, con TLS de la CA de plataforma y hostname fijo: el issuer de los tokens depende de ese hostname.

---

## 8. Victorias rápidas (7 días)

1. Corregir `fromEntities: ost]` y verificar bytes (ZT-01).
2. Reducir los puertos de `probe-exception-data-services` y `probe-exception-secrets-manager` a los de sonda reales (ZT-02).
3. Verificar los principals de Redis y RabbitMQ y el acceso del gateway a 15671 (ZT-06).
4. Crear `platform/ci/check-cnp-doors.py` y ejecutarlo (ZT-40).
5. Crear el árbol `evidencia/` y las plantillas (ZT-39, ZT-43).
6. Ampliar la cuota de `microservices` o bajar el proxy a 25m/32Mi (N-07).
7. Añadir rotación al log de auditoría de Vault (ZT-25).

---

## 9. Métricas de seguimiento

| Métrica | Objetivo | Fuente |
|---|---|---|
| Puertas host fuera del fichero de sondas | 0 | `check-cnp-doors.py` |
| Pods del scope con `2/2` | 100% salvo excepciones | `kubectl get pods` |
| Flujos con identidad de pod | 100% | `hubble observe` |
| Namespaces con default-deny | 100% | inventario de políticas |
| Namespaces con mTLS STRICT | Todos los elegibles | `istioctl authn tls-check` |
| Rutas con BackendTLSPolicy | 16/16 | inventario de Gateway API |
| Workloads con SA `default` | 0 | censo de SA |
| Secretos en Git | 0 | `grep` + revisión |
| Hallazgos H-01..H-13 cerrados con doble prueba | 13/13 | matriz de aceptación |
| Evidencias E-01..E-42 | 42/42 | árbol `evidencia/` |
| UIs con login vía Keycloak (OIDC+MFA) | 100% del alcance | inventario de herramientas |
| Scorecard Zero Trust | ≥ 4/5 por pilar | revisión trimestral |

---

## 10. Conclusión

La plataforma no necesita rehacer su arquitectura para llegar a Zero Trust. Necesita **terminar lo que ya empezó**: cerrar las puertas de nodo, verificar la identidad de cada flujo, cifrar lo que aún viaja en claro, centralizar la identidad de usuario y automatizar la gobernanza. El flip a sidecar es el paso correcto; el defecto de `00-probe-exceptions.yaml` es un bloqueo de implementación, no un error de diseño.

Si se ejecutan las fases 0 y 1, la plataforma pasa de 2,7 a aproximadamente 3,8/5 y queda en condiciones de certificar H-01/H-02. Las fases 2 y 3 son las que convierten la segmentación en Zero Trust de verdad.
