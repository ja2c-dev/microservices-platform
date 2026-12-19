# Evaluación quirúrgica del estado actual de la plataforma

**Objeto:** repositorio `k8s.rar` (versión vigente entregada el 20-12-2026)
**Alcance:** brechas de seguridad, validación de la implementación sidecar y aproximación a Zero Trust
**Método:** análisis estático del repositorio GitOps. No se ha utilizado ninguna memoria de versiones anteriores; solo el contenido del archivo adjunto. Todo lo que depende del clúster vivo se marca como **no verificable desde Git** y se convierte en verificación pendiente.
**Fecha:** 20 de diciembre de 2026

---

## 1. Resumen ejecutivo

La arquitectura objetivo del flip `ambient → sidecar` está **bien diseñada en Git**, pero **no es desplegable en el estado actual**. Existe un defecto de un carácter que bloquea toda la Application `config-ambient-enrollment`: en `platform/config/ambient-enrollment/00-probe-exceptions.yaml`, las 11 políticas de sonda declaran `fromEntities: ost]` en lugar de `fromEntities: [host]`. El valor `ost]` no es una entidad válida del CRD de Cilium, por lo que el API server rechaza el manifiesto; al estar en `sync-wave 0`, el fallo impide que ArgoCD aplique las olas 5 (labels `istio-injection=enabled`) y 6 (`PeerAuthentication`/`AuthorizationPolicy`). **El flip está escrito, pero no aplicado.**

El segundo bloque es de gobernanza: no existe `platform/ci/check-cnp-doors.py` ni el árbol `evidencia/` exigidos por el plan. Sin esos artefactos no se puede certificar el cierre de H-01/H-02 ni el cumplimiento de los invariantes I-01..I-09.

El tercer bloque es de identidad: 35 reglas abren tráfico a `host`/`remote-node` (24 fuera del fichero de sondas). Varias lo hacen sobre puertos de aplicación, no de sonda: RabbitMQ 5671/15671, GitLab 2222/8080/8181, Vault 8200/8201, PostgreSQL 5432 y Redis 6379. Esto contradice el invariante I-01 tal como está escrito y mantiene bypasses de identidad en el plano de red.

La implementación sidecar, medida sobre 22 artefactos verificables en Git, completa 11 (50%), deja 5 parciales (23%), 4 ausentes (18%), 1 bloqueado (5%) y 1 no verificable (5%). El diseño es correcto; la ejecución está incompleta y bloqueada.

La aproximación a Zero Trust es **2,7/5**: una segmentación de red avanzada con identidad de workload en transición, no una arquitectura 100% Zero Trust. Los tres bloqueos estructurales son: (1) puertas de nodo que evaden la identidad de pod; (2) mTLS PERMISSIVE con el apiserver fuera del mesh; (3) ausencia de identidad de usuario/SSO y de controles de admisión y runtime.

**Riesgo nº 1:** corregir el `[h` sin más sería peor que el bloqueo actual. El fichero, tal como está escrito, abre `host` a puertos de aplicación (5432, 6379, 5671, 15671, 8200, 8201) y a puertos que son a la vez de sonda y de servicio (9200, 9090, 9093, 3000, 20001). La corrección debe reducir cada namespace a los puertos de sonda **realmente inventariados en runtime**, no a los puertos de servicio.

---

## 2. Inventario real del repositorio

### 2.1 Volumen y composición

| Dimensión | Valor | Observación |
|---|---:|---|
| Archivos totales | 308 | 301 YAML, 4 MD, 2 SH, 1 YML |
| Políticas de red | 98 | 83 CNP + 12 NP + 3 CCNP |
| Ficheros con CNP | 51 | 11 de ellos en `00-probe-exceptions.yaml` |
| Namespaces con `istio-injection=enabled` | 11 | 0 con `istio.io/dataplane-mode` |
| HTTPRoute | 17 | 16 rutas de UI + 1 redirección HTTP→HTTPS |
| Gateway | 1 | `platform-gateway`, listener 80/443, `*.dev.lab` |
| BackendTLSPolicy | 2 | Vault y RabbitMQ |
| AuthorizationPolicy | 2 | Redis y RabbitMQ |
| PeerAuthentication | 1 | `default` en `istio-system`, PERMISSIVE |
| ServiceAccount declarados | 4 | kiali-ui-user, external-secrets-vault, headlamp-viewer, redis-insight |
| ValidatingAdmissionPolicy | 1 | Solo la del bundle de Gateway API |
| Ficheros en `platform/ci/` | 0 | No existe el directorio |
| Ficheros en `evidencia/` | 0 | No existe el árbol de evidencias |

El PROMPT-3 fijaba 123 políticas en el pico ambient. La eliminación de los 20 ficheros `*-required-from-enrollment` y de `ambient-dataplane-baseline-ccnp.yaml` está verificada: no queda ninguna referencia activa en el `kustomization` de `ambient-enrollment`, solo comentarios históricos.

### 2.2 Lo que el repositorio hace bien

Conviene reconocerlo antes de señalar los defectos, porque define la línea base sobre la que se construye el resto:

- **TLS nativo en los cinco servicios materiales.** Vault (`tlsDisable: false`, listener 8200 con `tls_cert_file`), PostgreSQL (`sslmode=verify-full`), Redis (`rediss`), RabbitMQ (listener 5671/15671) y Prometheus (`web.tlsConfig`). La premisa antigua "Vault HTTP plano" quedó corregida en la cabecera de `01-namespaces-add-ambient-labels.yaml`.
- **Default-deny en 12 namespaces** (NetworkPolicy nativa) más políticas Cilium de identidad por componente.
- **DNS L7 anti-exfiltración** (`clusterwide-dns-allowlist.yaml`) con `matchPattern: **.cluster.local` y allowlists FQDN por componente (ArgoCD, Nexus y Trivy; Jenkins tiene la regla `toFQDNs` pero le falta la entrada DNS correspondiente, ver N-15).
- **Egress por FQDN** en los componentes que necesitan internet, con `toFQDNs` explícitos.
- **Inyección de sidecar compatible con PSA baseline:** `pilot.cni.enabled=true`, sin `istio-init`.
- **Exclusión de Jobs de la inyección** mediante `neverInjectSelector` sobre `batch.kubernetes.io/job-name`, que es más robusto que anotar cada plantilla de Job.
- **Cierre del peaje ambient:** 20 ficheros de enrollment y la CCNP de línea base eliminados.
- **Postura de mesh explícita:** `PeerAuthentication` PERMISSIVE documentada y dos `AuthorizationPolicy` L4 de defensa en profundidad.
- **Auditoría de Vault** con sidecar `audit-shipper` a stdout.
- **Credenciales por cliente** para GitLab, SonarQube y Nexus en PostgreSQL, y ACL por cliente en Redis.

---

## 3. Brechas de seguridad

### 3.1 Re-evaluación de los hallazgos H-01..H-13

| Hallazgo | Estado en Git | Evidencia | Riesgo residual |
|---|---|---|---|
| H-01 Identidad colapsada a host por ambient | Cerrado en diseño, no verificado en runtime | 11 namespaces con `istio-injection`; 0 con `dataplane-mode`; peaje eliminado | Si algún pod no se reinicia, conserva la redirección ztunnel de su creación y sigue originando como host. Exige censo 2/2 y `cilium endpoint get` |
| H-02 Apiserver sin política de red | Cerrado en diseño, no verificado | CNP por componente con `toEntities: kube-apiserver`; CCNP xDS para istiod:15012 | `redis-operator` usa `toEntities: host` hacia 443/6443/8443, lo que sugiere que la entidad `kube-apiserver` no siempre matchea. Hay que unificar el criterio |
| H-03 Servicios materiales con TLS pero red sin discriminación de origen | Parcial | Vault, PostgreSQL y Redis con CNP de identidad; RabbitMQ mantiene `host→5671/15671` | La puerta host de RabbitMQ deja el puerto AMQP accesible desde el nodo sin identidad de pod |
| H-04 Credenciales compartidas | Parcial | Roles `gitlab`, `sonarqube`, `nexus` y ACL Redis `gitlab`/`redis-insight` | `pgadmin` sigue leyendo `secret/data/platform/databases/postgres` (superusuario). Falta rol propio y prueba de acceso cruzado |
| H-05 Prometheus sin autenticación y remote-write abierto | Cerrado en Git | `prometheus-ingress-config` permite Grafana, Kiali y Tempo → 9090; `enableRemoteWriteReceiver: true` se conserva por necesidad de Tempo | El receptor sigue activo; la exposición queda acotada por identidad. Falta prueba negativa desde un pod no autorizado |
| H-06 Alertmanager y Mailpit sin autenticación | Cerrado en Git | Mailpit: 4 namespaces → 1025, gateway → 8080, Prometheus → 8025; Alertmanager con basic-auth nginx | Falta prueba negativa de SMTP y de POST a Alertmanager |
| H-07 Hubble UI sin CNP ni autenticación | Cerrado en Git | CNP `hubble-ui-allow-probe` (host→8081) y `hubble-relay-allow-ui` (solo UI→4245) | `kube-system` sigue sin default-deny; la CNP solo protege hubble-ui, no el resto de kube-system |
| H-08 Rutas del gateway sin control centralizado | Parcial | 16 rutas con CNP de identidad por backend | Sin SSO, sin rate-limit ni WAF; el Gateway acepta rutas de **cualquier** namespace (`allowedRoutes: from: All`) |
| H-09 Sin PeerAuthentication ni AuthorizationPolicy | Cerrado en Git | PA PERMISSIVE + 2 AP + `accessLogFile: /dev/stdout` | Solo dos servicios tienen AP; el resto no tiene autorización L7 |
| H-10 Identidad de CNP por labels; SA default | Parcial | VCO con SA `vault-config-operator-controller-manager`; redis-insight con SA propio | No hay censo de SA `default`; la mayoría de los charts usan el SA default del namespace |
| H-11 Trivy con ANY-PEER | Cerrado en Git | `toFQDNs` a `ghcr.io` y `pkg-containers.githubusercontent.com`; operador a `mirror.gcr.io` | Falta prueba de escaneo y de denegación a un dominio no listado |
| H-12 Comentarios obsoletos | Parcial | Cabecera corregida; conteo `~100` en `cilium-values.yaml` | El conteo exacto es 98; quedan referencias a `*-required-from-enrollment` en `00-probe-exceptions.yaml` y nombres `03/04` en el kustomization |
| H-13 Auditoría de Vault fuera del pipeline | Parcial | Sidecar `audit-shipper` con `tail -F` | Sin rotación: el PVC de 2 Gi puede llenarse y disparar el fail-closed de Vault |

### 3.2 Hallazgos nuevos

| ID | Severidad | Hallazgo | Evidencia | Impacto | Corrección |
|---|---|---|---|---|---|
| N-01 | **Crítico / bloqueante** | `fromEntities: ost]` en las 11 CNP de sonda | `platform/config/ambient-enrollment/00-probe-exceptions.yaml`, líneas 50, 72, 110, 152, 176, 202, 224, 250, 274, 294, 314 | El CRD rechaza el valor; la Application no sincroniza; las olas 5 y 6 no se aplican; el flip no se despliega | Sustituir por `fromEntities: [host]` verificando bytes (el terminal puede tragarse `[h`); reducir puertos antes de sincronizar |
| N-02 | **Crítico** | Excepciones de sonda sobre puertos de aplicación | `probe-exception-data-services`: host→5432, 6379, 5671, 15671, 4369, 25672, 9187, 9121, 15692; `probe-exception-secrets-manager`: host→8200/8201; `probe-exception-devops-tools`: host→50000 | Cualquier proceso del nodo alcanza Vault, PostgreSQL, Redis y RabbitMQ sin identidad de pod | Reconstruir el fichero desde el inventario real de sondas (T-0.3): un puerto por sonda, no por servicio |
| N-03 | **Alto** | 35 reglas abren a host/remote-node; 24 fuera del fichero de sondas | Ver tabla del Anexo A | Bypass de identidad en el plano de red; contradice I-01 | Centralizar en `00-probe-exceptions.yaml` y restringir a puertos de sonda; documentar las excepciones de nodo (CoreDNS, kubelet, métricas) |
| N-04 | **Alto** | No existe `platform/ci/check-cnp-doors.py` | `platform/` solo contiene `components/` y `config/` | I-01..I-09 no se ejecutan automáticamente; una puerta host nueva puede entrar sin que nadie la detecte | Implementar el script y la puerta de CI antes del siguiente cambio de red |
| N-05 | **Alto** | No existe el árbol `evidencia/` | Sin E-01..E-42 | No se puede certificar el cierre de H-01/H-02 ni el cumplimiento de las compuertas | Crear la estructura y adjuntar salidas a cada PR |
| N-06 | **Alto** | `microservices` no tiene workloads en GitOps | Solo existe `bootstrap/03-foundation/namespaces/microservices.yaml`; los puertos de sonda se derivan de `application.yml` y están marcados `[?]` | I-10 (recreación desde cero) no se cumple para el namespace central de la plataforma | Incorporar los manifiestos a ArgoCD o documentar la excepción y el procedimiento de despliegue |
| N-07 | **Alto** | La ResourceQuota de `microservices` no absorbe el sidecar | `requests.cpu: 700m`, `pods: 10`; sidecar 50m por pod; `LimitRange` con `defaultRequest` 100m | Si la aplicación usa el request por defecto, 5 pods consumen 5 × (100m + 50m) = 750m > 700m y quedan `Pending` | Ampliar la cuota a ~1200m/2,5 Gi o bajar el proxy a 25m/32Mi y reverificar |
| N-08 | **Alto** | Principals de las AP sin verificar y conflicto con el gateway | `02-mesh-security.yaml`: `redis-operator`, `rabbitmq-cluster-operator`, `rabbitmq-server` marcados como pendientes; la AP de RabbitMQ no incluye al gateway | Si el SA no existe, GitLab→Redis o el cluster RabbitMQ se deniega; si el gateway no tiene principal, la UI 15671 deja de responder | Verificar `kubectl get sa -n <ns>`, corregir principals y añadir el principal del gateway o excluir 15671 de la AP |
| N-09 | **Medio** | Auditoría de Vault sin rotación | `vault-values.yaml`: sidecar `tail -F` sobre `/vault/audit/audit.log`; PVC 2 Gi | El log crece hasta llenar el PVC; Vault es fail-closed y deja de atender | Añadir logrotate copytruncate (256M, 7 copias) o un CronJob de rotación; probar el fail-closed |
| N-10 | **Medio** | pgAdmin sigue usando el superusuario | `pgadmin-es.yaml` lee `secret/data/platform/databases/postgres` | Credencial de superusuario en una UI web; viola H-04 | Crear rol `pgadmin` con privilegios mínimos y su propia ruta KV |
| N-11 | **Medio** | El Gateway acepta rutas de cualquier namespace | `gateway.yaml`: `allowedRoutes: namespaces: from: All` | Un namespace comprometido puede publicar una HTTPRoute y capturar un hostname | Cambiar a `from: Selector` con `part-of: microservices-platform` y validar la propiedad del hostname |
| N-12 | **Medio** | `kube-system` e `istio-system` sin default-deny | Solo hubble-ui y hubble-relay tienen CNP; istiod, ztunnel, istio-cni y el gateway no tienen política | Un pod comprometido puede alcanzar puertos de control del nodo y del mesh | CNP de default-deny en `istio-system` con reglas explícitas para xDS, webhook y gateway; CNP de protección en `kube-system` |
| N-13 | **Medio** | Sin identidad de usuario centralizada | ArgoCD con secreto inicial de admin; Grafana, Kiali, Headlamp y el resto con autenticación propia o basic-auth | Sin SSO, sin MFA, sin ciclo de vida central; credenciales estáticas | Integrar OIDC con Keycloak autohospedado (diseño de referencia en ZT-08 y sección 3.1 del plan de acción); tokens de corta duración |
| N-14 | **Medio** | PSA baseline, no restricted | 11 namespaces con `enforce: baseline`; `monitoring` solo audit/warn | Se permiten contenedores root y capacidades no necesarias | Migrar a `restricted` donde no haya hostNetwork ni privileged; mantener baseline solo donde esté justificado |
| N-15 | **Bajo** | Allowlist DNS incompleta para `toFQDNs` | `jenkins-network-policy.yaml` solo permite `**.cluster.local` pero tiene `toFQDNs` a `updates.jenkins.io` | Las actualizaciones de plugins de Jenkins no resuelven el nombre y fallan | Añadir `matchName` por cada FQDN usado; revisar el resto de políticas con `toFQDNs` |
| N-16 | **Bajo** | `automountServiceAccountToken` activo por defecto | Solo `redis-insight-service-account.yaml` lo pone en `false` | Todo pod recibe un token de API que no necesita | Desactivarlo por namespace/workload o imponerlo por admisión |
| N-17 | **Bajo** | Comentarios y nombres desalineados | `00-probe-exceptions.yaml` cita `*-required-from-enrollment`; el kustomization cita `03-probe-exceptions` y `04-mesh-security`; `cilium-values.yaml` habla de `~100` políticas | Confusión operativa y auditoría con cifras incorrectas | Corregir nombres y fijar el conteo real (98) |
| N-18 | **Medio** | `toEntities: host` como sustituto del apiserver | `redis-operator-network-policy.yaml` permite 443/6443/8443 a `host` | Puerta de nodo hacia el apiserver; inconsistente con el resto de políticas | Usar `kube-apiserver` y verificar que la entidad matchea en runtime |
| N-19 | **Bajo** | `remote-node` en CoreDNS | `coredns-ingress-protection.yaml` permite `host` y `remote-node` a 53 | Cualquier nodo del clúster puede consultar DNS; es aceptable para node-local DNS pero debe estar documentado | Documentar la excepción o acotarla a los CIDR de nodo |
| N-20 | **Medio** | Sin control de admisión de imágenes | Trivy escanea después del despliegue; no hay verificación de firma ni bloqueo en admisión | Una imagen maliciosa o no firmada puede desplegarse | Cosign/ Kyverno/ VAP para exigir firma y digest; Trivy como puerta, no solo como reporte |
| N-21 | **Medio** | El flip no es automático en un recreate | Las Applications de componentes tienen `sync-wave` 06-122; `config-ambient-enrollment` tiene `sync-wave` 200; no hay hook `PostSync` que reinicie los workloads | En un clúster recreado, los pods nacen antes de la label `istio-injection` y quedan sin sidecar hasta un `rollout restart` manual; I-10 depende de ejecutar el runbook | Añadir un hook `PostSync` (o Job) que reinicie por lotes tras la wave 200 y verificar `2/2`; documentar el runbook como paso obligatorio |

---

## 4. Validación de la implementación sidecar

### 4.1 Matriz de cumplimiento

| Tarea del plan | Artefacto en el repo | Estado | Observación |
|---|---|---|---|
| T-1.1 `istiod-values` | `platform/components/service-mesh/istio/istiod-values.yaml` | **Hecho** | `pilot.cni.enabled: true`; `accessLogFile: /dev/stdout`; `holdApplicationUntilProxyStarts: true`; proxy global 50m/64Mi, límites 500m/128Mi; `profile: ambient` se conserva por diseño |
| T-1.2 Sizing por workload | Anotaciones `sidecar.istio.io/proxyCPU` | **Ausente** | No hay ninguna anotación en el repo; solo el sizing global. El plan exigía parchear los 10 workloads de mayor memoria |
| T-1.3 CCNP xDS | `00-istiod-xds-allow-ccnp.yaml` | **Hecho** | Selector por label de namespace, `toEndpoints` istiod:15012. Falta `enableDefaultDeny` explícito y verificación runtime de la label del pod de istiod |
| T-1.4 Excepciones de sonda | `00-probe-exceptions.yaml` | **Bloqueado** | 11 CNP con `fromEntities: ost]`; puertos sobre-apertura; sin inventario E-03 |
| T-1.5 Labels | `01-namespaces-add-ambient-labels.yaml` | **Hecho** | 11 namespaces con `istio-injection: enabled`; `Prune=false`; `sync-wave: 5` |
| T-1.6 Cabecera H-12 | Misma cabecera | **Hecho** | Premisa de Vault corregida; TLS nativo documentado |
| T-1.7 Commits 1a/1b | Historia Git | **No verificable** | El archivo no incluye `.git`; no se pueden validar los commits |
| T-4.1 Borrado del peaje | Kustomization de `ambient-enrollment` | **Hecho** | 20 ficheros y la CCNP de línea base eliminados |
| T-4.4 Conteo H-12 | `bootstrap/00-cilium/cilium-values.yaml` | **Parcial** | Dice `~100`; el conteo real es 98 |
| T-5.1 Prometheus | `prometheus-ingress-config-zero-trust` | **Hecho** | Kiali, Grafana y Tempo → 9090 |
| T-5.2 Mailpit | `mailpit-config-zero-trust` | **Hecho** | 4 namespaces → 1025; gateway → 8080; Prometheus → 8025 |
| T-5.3 Hubble UI | `hubble-network-policy.yaml` | **Hecho** | host→8081 y relay solo desde hubble-ui |
| T-5.4 Mesh security | `02-mesh-security.yaml` | **Hecho** | PA PERMISSIVE + AP Redis + AP RabbitMQ. Con las salvedades de N-08 |
| T-5.5 Trivy | `trivy-network-policy.yaml` | **Hecho** | `toFQDNs` a `ghcr.io` y `pkg-containers.githubusercontent.com` |
| T-5.6 SA de VCO | `values.yaml` + 4 ficheros de bootstrap-sync | **Parcial** | SA `vault-config-operator-controller-manager` correcto; falta el censo de SA `default` del resto de workloads |
| T-6.1 Roles PostgreSQL | `postgres-app-init-job.yaml` + 4 ExternalSecrets | **Parcial** | GitLab, SonarQube y Nexus con rol propio; pgAdmin sigue con superusuario |
| T-6.2 ACL Redis | `redis-standalone-values.yaml` + `redis-acl-es.yaml` | **Hecho** | `acl.secret` con `user.acl`; GitLab usa `user: gitlab` |
| T-6.3 Auditoría Vault | `vault-values.yaml` | **Parcial** | Sidecar `audit-shipper` presente; sin rotación |
| T-6.4 Documentación H-12 | Varios | **Parcial** | Cabecera corregida; quedan comentarios y nombres obsoletos |
| T-7.1 Matriz de aceptación | — | **Ausente** | No hay E-40 ni informe por hallazgo |
| T-7.2 `check-cnp-doors.py` | — | **Ausente** | No existe `platform/ci/` |
| T-7.3 PR y evidencia | — | **Ausente** | No hay `evidencia/` |

**Resumen:** 11 hechos, 5 parciales, 4 ausentes, 1 bloqueado, 1 no verificable.

### 4.2 Validación técnica de `istiod-values.yaml`

Los cuatro campos clave están presentes y con el tipo correcto:

```yaml
pilot:
  cni:
    enabled: true
meshConfig:
  accessLogFile: /dev/stdout
  defaultConfig:
    holdApplicationUntilProxyStarts: true
global:
  proxy:
    resources:
      requests: { cpu: 50m, memory: 64Mi }
      limits:   { cpu: 500m, memory: 128Mi }
```

- **`pilot.cni.enabled: true`** es la condición para que la redirección la haga `istio-cni` y no `istio-init`. Es coherente con PSA baseline: el pod inyectado no necesita `NET_ADMIN` ni `NET_RAW`.
- **`holdApplicationUntilProxyStarts: true`** evita la ventana en la que la aplicación arranca sin redirección. Es correcto, pero exige que el proxy arranque antes; si el proxy falla, el pod no pasa a `Running`.
- **`accessLogFile: /dev/stdout`** cumple H-09 y permite que Fluent Bit recoja los accesos del mesh por `/var/log/containers`.
- **Sizing global 50m/64Mi** es coherente con el cálculo de capacidad del plan. Ojo: el sizing global no sustituye a las anotaciones por workload; si un workload necesita más, hay que anotarlo.
- **`profile: ambient`** se conserva. No impide la inyección de sidecars: el perfil configura el soporte ambient de istiod, pero el dataplane por pod lo decide la label del namespace. Es una decisión defendible, aunque debe quedar documentada para que no se interprete como un retorno a ambient.
- **`neverInjectSelector` sobre `batch.kubernetes.io/job-name`** excluye a todos los Jobs de la inyección de una sola vez. Es una implementación mejor que la del plan (anotación por plantilla), porque no depende de que cada chart exponga el pod template.

### 4.3 El defecto bloqueante

El fichero `00-probe-exceptions.yaml` contiene once veces el literal:

```yaml
    - fromEntities: ost]
```

El valor esperado es `[host]`. El prefijo `[h` se perdió, probablemente al copiar desde un terminal que interpreta `[h` como secuencia de control. El archivo tiene finales de línea CRLF y el byte `0x5B` (`[`) no aparece en ninguna de las once ocurrencias.

Consecuencia encadenada:

1. El API server valida el CRD `CiliumNetworkPolicy` y rechaza `ost]` por no ser una entidad del enum (`host`, `cluster`, `kube-apiserver`, `remote-node`, `world`...).
2. ArgoCD marca la Application `config-ambient-enrollment` como `SyncFailed`/`OutOfSync`.
3. El recurso está en `sync-wave: 0`. Las olas 5 (labels) y 6 (mesh security) no se aplican.
4. Los namespaces no reciben `istio-injection=enabled`; los pods no se recrean con sidecar.
5. **El flip no está operativo.** El repositorio lo declara, el clúster no lo aplica.

La corrección no es solo escribir `[host]`. Hay que reducir los puertos antes de sincronizar, porque el fichero abre puertos de aplicación (N-02). La secuencia correcta es:

1. Obtener el inventario real de sondas en runtime (`kubectl get pods -n <ns> -o json` y clasificar `httpGet`/`tcpSocket`).
2. Escribir una CNP por namespace solo con los puertos de sonda verificados.
3. Verificar los bytes del fichero (`[host]` completo) antes del commit.
4. Sincronizar y comprobar que la Application queda `Synced` y `Healthy`.
5. Reiniciar los workloads por lotes y verificar `2/2` y `cilium endpoint get`.

### 4.4 Lo que no se puede validar desde Git

El archivo no contiene el clúster ni su historia Git. Quedan fuera de este análisis:

- Las compuertas C-1..C-4 del canary (inyección sin `istio-init`, sondas, identidad de pod, xDS).
- Las evidencias E-02..E-42.
- El censo de pods `2/2` y la identidad de Cilium (`cilium endpoint get`).
- Los flujos de Hubble con identidad de pod.
- La prueba negativa `nettest → vault:8200`, `apiserver`, `alertmanager`, `redis`, `hubble-ui`.
- La verificación de que los principals de las AP existen.
- El estado real de los pods tras el flip.

Sin esas evidencias, la certificación de H-01/H-02 es una hipótesis de diseño, no un hecho comprobado.

### 4.5 Veredicto de la implementación sidecar

**El diseño es correcto y la dirección es la adecuada.** El sidecar restaura la identidad de pod para Cilium (el tráfico sale del pod, no del host) y añade SPIFFE como segunda identidad. La arquitectura no cae en el problema de ambient: no hay colapso pod→node en el plano de red.

**La ejecución está incompleta y bloqueada.** El flip no se puede desplegar por el defecto de `00-probe-exceptions.yaml`; faltan el sizing por workload, la matriz de aceptación, el script de gobernanza y las evidencias. La implementación es apta para continuar, no para certificar.

**Respuesta directa a la pregunta de identidad:** el sidecar **no** reproduce el fallo de ambient. En ambient, el ztunnel re-originaba el tráfico desde el host y Cilium perdía la identidad de pod; en sidecar, el tráfico sale del propio pod y Cilium la conserva, además de añadir SPIFFE. Lo que sí puede reproducir el efecto de "pérdida de identidad" es dejar abiertas las puertas `host` sobre puertos de aplicación (N-02/N-03), porque el nodo actúa como origen sin identidad de pod. El diseño es correcto; la implementación debe cerrar esas puertas para que la conclusión se cumpla.

---

## 5. Aproximación a una arquitectura 100% Zero Trust

### 5.1 Modelo de evaluación

Se usan seis pilares adaptados de NIST 800-207 al contexto de esta plataforma:

1. **Identidad:** identidad de workload verificable, identidad de nodo acotada e identidad de usuario centralizada.
2. **Red:** default-deny, segmentación, control de egress y DNS, sin puertas de nodo no justificadas.
3. **Postura:** admisión, firmas de imagen, PSA, contexto de seguridad y detección de runtime.
4. **Datos:** cifrado en tránsito y en reposo, secretos de corta duración, auditoría.
5. **Visibilidad:** logs, flujos, trazas, métricas y correlación.
6. **Gobernanza:** policy as code, CI, evidencia y revisión periódica.

Cada pilar se puntúa de 0 a 5, donde 5 es "verificado y automático" y 0 es "ausente".

### 5.2 Scorecard

| Pilar | Puntuación | Evidencia | Brecha principal |
|---|---:|---|---|
| 1. Identidad | **2,5** | Cilium identity por labels de pod; SPIFFE en 11 namespaces; SA dedicados en VCO y redis-insight; Kiali y Headlamp con SA de solo lectura | 35 puertas host/remote-node; sondas sin identidad de nodo; apiserver con criterio inconsistente; sin IdP de usuario; SA default en la mayoría de charts |
| 2. Red | **3,0** | 98 políticas; default-deny en 12 namespaces; DNS L7; egress FQDN; 2 BackendTLSPolicy | `kube-system` e `istio-system` sin default-deny; puertas host; mTLS PERMISSIVE; Gateway `allowedRoutes: All`; rutas gateway→backend en claro |
| 3. Postura | **1,5** | PSA baseline en 11 namespaces; Trivy; imágenes fijadas en su mayoría; algunos `securityContext` | Sin PSA restricted; sin admisión de firmas; sin detección de runtime; tags mutables; `automountServiceAccountToken` activo |
| 4. Datos | **3,0** | Vault; TLS nativo en 5 servicios; CA de plataforma; sidecar de auditoría | pgAdmin con superusuario; sin cifrado etcd; auditoría sin rotación; mTLS de cliente opcional; credenciales basic-auth estáticas |
| 5. Visibilidad | **3,5** | Hubble; Prometheus; OpenSearch; Tempo; auditoría de Vault | Sin política de auditoría de Kubernetes; sin correlación SIEM; sin eventos de runtime; evidencias ausentes |
| 6. Gobernanza | **2,5** | GitOps; 98 políticas; comentarios; plan de 8 fases | Sin CI gate (`check-cnp-doors.py`); sin evidencias; sin conformidad continua; comentarios obsoletos |
| **Global** | **2,7 / 5** | Segmentación de red avanzada con identidad de workload en transición | No es 100% Zero Trust; es una buena base de red con identidad parcial |

### 5.3 Los tres bloqueos estructurales

**Bloque 1: identidad de nodo en las sondas.**
El kubelet debe alcanzar los puertos de sonda y llega como `host`. Eso es correcto y necesario, pero hoy la excepción se reparte en 24 reglas fuera del fichero de sondas y varias abren puertos de aplicación. El resultado es que el nodo —y cualquier proceso que se apropie de su identidad— puede hablar con Vault, PostgreSQL, Redis, RabbitMQ y las UIs sin identidad de pod. Zero Trust exige que la excepción sea mínima, inventariada y auditada.

**Bloque 2: mTLS PERMISSIVE con el apiserver fuera del mesh.**
El apiserver no está en el mesh, por lo que no puede presentar un certificado SPIFFE. Eso obliga a PERMISSIVE en los namespaces con webhooks (cert-manager, ESO, VCO). PERMISSIVE acepta texto claro, de modo que un atacante dentro del cluster puede hablar con un sidecar sin mTLS y sin principal. La salida no es "STRICT global" (rompería los webhooks), sino STRICT por namespace donde no haya webhooks, y una identidad explícita del apiserver (entity `kube-apiserver`) para los que sí.

**Bloque 3: sin identidad de usuario ni control de admisión/runtime.**
Hoy la identidad humana es una credencial por aplicación (basic-auth nginx, admin de ArgoCD, token de Kiali, etc.). No hay SSO, no hay MFA, no hay ciclo de vida central. Y del lado de los workloads no hay admisión de firmas ni detección de runtime: Trivy reporta, pero no bloquea. Zero Trust requiere saber **quién** (usuario), **qué** (workload firmado) y **cómo** (runtime) en cada acceso.

### 5.4 Veredicto

La plataforma es un **Zero Trust de red parcial**, no una arquitectura 100% Zero Trust. Tiene una base sólida: default-deny, TLS nativo, Vault, GitOps y políticas de identidad. Le faltan los tres planos que convierten la segmentación en Zero Trust: identidad de usuario, postura de workload y aplicación automática de las reglas.

---

## 6. Priorización

### P0 — Bloqueantes (antes de cualquier otro cambio)

1. **N-01:** corregir `fromEntities: ost]` y verificar bytes.
2. **N-02:** reducir las excepciones de sonda a puertos reales; eliminar 5432, 6379, 5671, 15671, 8200, 8201, 9200, 50000 y los puertos de métricas.
3. **N-03:** centralizar las puertas host y dejar fuera solo las de nodo justificadas (CoreDNS, kubelet, métricas).
4. **N-04/N-05:** implementar `check-cnp-doors.py` y el árbol de evidencias.
5. **N-07:** ampliar la cuota de `microservices` o bajar el proxy a 25m/32Mi.
6. **N-08:** verificar los principals de las AP y el acceso del gateway a RabbitMQ 15671.

### P1 — Antes de declarar el flip operativo

7. **N-06:** incorporar `microservices` a GitOps o documentar la excepción.
8. **N-09:** rotación del log de auditoría de Vault.
9. **N-10:** rol propio para pgAdmin.
10. **N-11:** `allowedRoutes` del Gateway por selector.
11. **N-12:** default-deny en `istio-system` y protección de `kube-system`.
12. **N-18:** unificar `kube-apiserver` frente a `host`.
13. **N-15:** completar las allowlists DNS de `toFQDNs`.

### P2 — Endurecimiento

14. **N-13:** OIDC/SSO y MFA.
15. **N-14:** PSA restricted donde sea posible.
16. **N-16:** desactivar `automountServiceAccountToken`.
17. **N-19/N-20:** documentar `remote-node` y añadir admisión de imágenes.
18. **N-17:** corregir comentarios y nombres.

---

## Anexo A. Puertas a host/remote-node (35 reglas)

| Fichero | Política | Entidad | Puertos | Tipo |
|---|---|---|---|---|
| `bootstrap/03-foundation/network-policies/coredns-ingress-protection.yaml` | coredns-ingress-protection | host | 8080/8181 | Sonda |
| ídem | ídem | host + remote-node | 53 | DNS de nodo |
| `platform/components/cert-manager/cert-manager-network-policy.yaml` | cert-manager-zero-trust | host | 6080/8080 | Sonda/métricas |
| `platform/components/cert-manager/trust-manager-network-policy.yaml` | trust-manager-zero-trust | host | 6060 | Sonda |
| `platform/components/data-services/rabbitmq/rabbitmq-network-policy.yaml` | rabbitmq-operator-zero-trust | host | 8081 | Sonda |
| ídem | ídem | host | 9443 | Webhook |
| ídem | rabbitmq-server-zero-trust | host | 5671/15671 | **Puerto de servicio** |
| `platform/components/data-services/redis/operator/redis-operator-network-policy.yaml` | redis-operator-zero-trust | toEntities host | 443/6443/8443 | Apiserver (workaround) |
| `platform/components/devops-tools/jenkins/jenkins-network-policy.yaml` | jenkins-zero-trust | host | 8080 | Sonda |
| `platform/components/devops-tools/sonarqube/sonarqube-network-policy.yaml` | sonarqube-zero-trust | host | 9000 | Sonda |
| `platform/components/monitoring/fluent-bit/fluent-bit-network-policy.yaml` | fluent-bit-collector-zero-trust | host | 2020 | Sonda |
| `platform/components/monitoring/opensearch/opensearch-network-policy.yaml` | opensearch-dashboards-zero-trust | host | 5601 | Sonda |
| `platform/components/monitoring/tempo/tempo-network-policy.yaml` | tempo-zero-trust | host | 3200 | Sonda |
| `platform/components/secrets-manager/vault-config-operator/vco-network-policy.yaml` | vco-zero-trust | host | 8081/9443 | Sonda/webhook |
| `platform/components/secrets-manager/vault/vault-network-policy.yaml` | vault-agent-injector-zero-trust | host | 8080 | Sonda/webhook |
| `platform/components/security/external-secrets/external-secret-network-policy.yaml` | eso-zero-trust | host | 8080/8081 | Sonda/webhook |
| `platform/components/util/kiali/kiali-network-policy.yaml` | kiali-zero-trust | host | 20001 | Sonda |
| `platform/components/util/notifications/mailpit/mailpit-network-policy.yaml` | mailpit-zero-trust | host | 8025 | Sonda |
| `platform/config/cilium/hubble-network-policy.yaml` | hubble-ui-allow-probe-zero-trust | host | 8081 | Sonda/port-forward |
| `platform/config/gitlab/pre-sync/gitlab-network-policy.yaml` | gitlab-certmanager-webhook-config-presync-zero-trust | host | 6080 | Sonda |
| ídem | gitlab-config-presync-zero-trust | host | 8181/8080/8075/2222 | **Puertos de servicio** |
| ídem | gitlab-modern-subcharts-config-presync-zero-trust | host | 8181/8080/8075/2222 | **Puertos de servicio** |
| `platform/config/prometheus-stack/prometheus-scrape-network-policy.yaml` | prometheus-scrape-config-zero-trust | toEntities host | 10250/9962/9965 | Kubelet/métricas |
| `platform/config/trivy/trivy-network-policy.yaml` | trivy-config-zero-trust | host | 9090 | Sonda |
| `platform/config/ambient-enrollment/00-probe-exceptions.yaml` | probe-exception-cert-manager | host | 6060/6080/8080 | Sonda |
| ídem | probe-exception-data-services | host | 80/4369/5432/5671/6379/8000/8080/9121/9187/15671/15692/25672 | **Mezcla de sonda y servicio** |
| ídem | probe-exception-devops-tools | host | 8080/8081/9000/50000 | **Mezcla** |
| ídem | probe-exception-headlamp | host | 4466 | Sonda |
| ídem | probe-exception-kiali-operator | host | 8081 | Sonda |
| ídem | probe-exception-microservices | host | 8080/8761/8888 | **No verificado** |
| ídem | probe-exception-monitoring | host | 2020/3000/3200/5601/8080/9080/9090/9093/9200/20001 | Sonda |
| ídem | probe-exception-notifications | host | 8025/8080 | Sonda |
| ídem | probe-exception-repositories | host | 8080/8181 | Sonda |
| ídem | probe-exception-secrets-manager | host | 8080/8081/8200/8201 | **Mezcla** |
| ídem | probe-exception-security | host | 8080/8081/9090 | Sonda |

## Anexo B. Políticas por namespace

| Namespace | CNP | NP | Default-deny | Observación |
|---|---:|---:|---|---|
| argocd | 7 | 1 | Sí | Incluye `default-deny-all` |
| cert-manager | 4 | 1 | Sí | Probe exception incluida |
| data-services | 15 | 1 | Sí | La de mayor superficie |
| devops-tools | 9 | 1 | Sí | |
| headlamp | 3 | 1 | Sí | |
| kiali-operator | 2 | 1 | Sí | |
| kube-system | 2 | 0 | **No** | Solo hubble |
| microservices | 1 | 1 | Sí | Sin workloads GitOps |
| monitoring | 19 | 1 | Sí | |
| notifications | 3 | 1 | Sí | |
| repositories | 5 | 1 | Sí | |
| secrets-manager | 6 | 1 | Sí | |
| security | 7 | 1 | Sí | |
| istio-system | 0 | 0 | **No** | Sin política alguna |
| Cluster-wide | 3 CCNP | — | — | DNS, CoreDNS, xDS |
| **Total** | **83 CNP** | **12 NP** | — | **98 políticas** |

## Anexo C. Metodología y límites

- Se parsearon los 301 ficheros YAML con un lector seguro; no hubo errores de sintaxis YAML.
- Se construyó un mapa de reglas por política (selectores, entidades, endpoints, puertos, L7).
- Se contaron las entidades `host`, `remote-node`, `cluster`, `world`, los `fromCIDR`/`toCIDR`, los puertos 15001/15008 y la cadena `ANY-PEER`.
- No se detectó ninguna regla `fromCIDR: 169.254.0.0/16`, ningún `toPorts` 15001/15008, ninguna cadena `ANY-PEER` y ningún `toEntities: cluster`. Es un buen resultado: los invariantes I-02 e I-04 se cumplen en lo literal.
- Las afirmaciones sobre comportamiento del CRD y de ArgoCD se basan en la semántica documentada de Cilium y de sync-waves; la verificación final exige un clúster.
- Las afirmaciones sobre el chart de Istio se basan en los `values` del repo; la validación campo a campo con `helm show values` sigue pendiente.
