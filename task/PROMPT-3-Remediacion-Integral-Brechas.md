
### PROMPT 3 — Remedación integral: identidad estricta de Cilium en todo el clúster y cierre de los 13 hallazgos

```text
CONTEXTO
Repositorio GitOps (jantolino/microservices-platform) sobre K8s single-node local recreable
(apiserver 192.168.49.2:8443). Cilium CNI + Hubble. Istio 1.32.1 en ambient (istiod profile
ambient, istio-cni encadenado en el directorio CNI, ztunnel, istio-ingressgateway). 11
namespaces enrolados en ambient; 123 políticas de red (108 CNP + 12 NP default-deny + 3
CCNP); 20 ficheros *-required-from-enrollment; 16 HTTPRoute en el edge.
Los objetivos/tareas implementados por este prompt deberan ser actualizado en [Plan_Trabajo_Ejecucion_Remediacion_K8s.md](Plan_Trabajo_Ejecucion_Remediacion_K8s.md).
Tambien deberas obtener el mayor contexto de los puntos a trabar de [Plan_Trabajo_Ejecucion_Remediacion_K8s.md](Plan_Trabajo_Ejecucion_Remediacion_K8s.md)

Hechos verificados en Git que este prompt asume (no re-derivar, verificar en runtime):
- H-01 (CRÍTICO): la captura ambient redirige el tráfico saliente del pod al ztunnel del nodo
  (:15001) y lo re-origina desde el host. Cilium ve identidad host/cluster y las reglas
  fromEndpoints/toEndpoints de las CNP de identidad NO se evalúan. Las 20 CNP de enrollment
  abren los puertos de aplicación a host/remote-node y a 169.254.0.0/16 (inventario exacto en
  la tabla 2 de la evaluación: vault 8200/8201, VCO 8081/8443/9443, postgres 5432/8000/9187,
  redis 6379/9121, rabbitmq 5671/15671/15692/4369/25672, prometheus 9090/9080, alertmanager
  9093/9080, grafana 3000, kube-state-metrics 8080, opensearch 9200/9300, dashboards 5601,
  fluent-bit 2020, tempo 3200, kiali 20001, headlamp 4466, jenkins 8080/50000, sonar 9000,
  nexus 8081, gitlab 8080/8181, mailpit 8025/1025/8080, cert-manager 9402/6443/6080/8080,
  trust-manager 6443/6060, trivy 9090/8080, external-secrets 8080/8081/10250,
  vault-agent-injector 8080).
- H-02 (IMPORTANTE): el apiserver no está gobernado por ninguna política de red; el tráfico
  de un pod ambient hacia el apiserver se captura y re-origina desde el host. RBAC es la única
  barrera.
- H-03/H-04: Vault, PostgreSQL, Redis y RabbitMQ sirven TLS nativo y exigen autenticación de
  aplicación; la capa de red no discrimina orígenes (puertas de host abiertas).
- H-05: Prometheus :9090 con TLS pero sin autenticación; receptor remote-write habilitado
  (enableRemoteWriteReceiver: true); el basic-auth solo protege la UI en :9080.
- H-06: Alertmanager :9093 sin autenticación; Mailpit SMTP :1025 sin autenticación y su CNP
  permite cuatro namespaces en CUALQUIER puerto.
- H-07: hubble-ui no tiene CNP ni autenticación (kube-system sin default-deny); la CNP de
  hubble-relay solo permite hubble-ui:4245.
- H-09: 0 PeerAuthentication, 0 AuthorizationPolicy, accessLogFile desactivado.
- H-10: identidad de CNP por labels de pod; solo 4 ServiceAccounts declarados; Vault Config
  Operator autentica con el SA `default` de secrets-manager.
- H-11: la CNP de Trivy permite ANY-PEER → 443.
- H-12: comentarios obsoletos (Vault "HTTP plano"; conteo 122 vs 123).
- H-13: la auditoría de Vault escribe en /vault/audit/audit.log (PVC) fuera del pipeline de
  Fluent Bit.
- PSA: los 11 namespaces enrolados tienen enforce baseline (monitoring solo audit/warn). El
  init container istio-init (NET_ADMIN/NET_RAW) es INCOMPATIBLE con baseline: la inyección de
  sidecars exige la redirección vía istio-cni con `pilot.cni.enabled=true` en istiod (el
  plugin ya está instalado y encadenado en el clúster).

DECISIÓN ARQUITECTÓNICA (OBLIGATORIA EN ESTE PROMPT: OPCIÓN C — FLIP COMPLETO A SIDECAR)
Se elige la única opción que cierra H-01 y H-02 en TODO el clúster y hace estrictas las 123
políticas de Cilium: el dataplane pasa de ambient a sidecar en los 11 namespaces.
Justificación de cierre (por qué las alternativas son insuficientes):
- A (AuthorizationPolicy L4 en ztunnel): enforcementa identidad en ztunnel, pero la CNP de
  Cilium nunca es estricta y el apiserver sigue alcanzable (H-02 abierto).
- B (isla sidecar): cierra solo los flujos de la isla; el resto queda degradado (H-01 abierto).
- D (des-enrollment): cierra solo los namespaces des-enrolados; la degradación persiste en
  los ambient restantes (H-01 abierto).
- El cierre es transitivo: todo destino con puerta de host debe salir de ambient junto con
  TODOS sus llamadores y con el scraper (Prometheus) y los lectores de Prometheus (Grafana,
  Kiali, Tempo), lo que converge en el clúster completo.
Consecuencias que el executor debe asumir y verificar:
- ambient queda sin namespaces enrolados; ztunnel permanece desplegado pero inactivo (no
  borrarlo, no tocar su configuración).
- El plan de waypoints queda obsoleto; PROHIBIDO re-introducir waypoints o re-enrolar
  namespaces en ambient en este prompt.
- Istio se conserva: mTLS entre workloads, telemetría del mesh y autorización L4/L7 nativa
  mediante AuthorizationPolicy sobre sidecars.
- PSA baseline sigue vigente: la redirección se hace con istio-cni (pilot.cni.enabled=true),
  NO con istio-init.

INVARIANTES (SE VERIFICAN EN CADA FASE; SU VIOLACIÓN ES BLOQUEANTE)
I-01 Ninguna CNP/CCNP nueva o modificada puede abrir puertos de aplicación a
     `fromEntities: [host|remote-node|cluster]`. La única regla host permitida es la excepción
     de sondas del kubelet, acotada a `fromEntities: [host]` + `toPorts: [<puerto de sonda>]`.
I-02 Queda PROHIBIDO `fromCIDR: 169.254.0.0/16`, `toPorts` 15001/15008 y cualquier regla
     `toEntities: [cluster]` en políticas de workload.
I-03 PROHIBIDO PeerAuthentication STRICT (rompe los webhooks de admisión: el apiserver no está
     en el mesh). El mesh se declara PERMISSIVE de forma explícita y documentada.
I-04 PROHIBIDO ANY-PEER en cualquier política de red. Toda regla debe expresar identidad,
     entidad nombrada o FQDN.
I-05 PROHIBIDO re-enrolar namespaces en ambient, crear waypoints o usar el SA `default` en
     workloads del plano material (secrets-manager, data-services, security).
I-06 Los Jobs NO se inyectan (`sidecar.istio.io/inject: "false"` en su plantilla) salvo que
     se verifique que completan con sidecar. Los webhooks de admisión SÍ pueden inyectarse
     (PERMISSIVE + TCP passthrough), pero se verifican en el canary.
I-07 Todo cambio de red se hace en Git (ArgoCD) y se verifica en runtime con evidencia
     (cilium monitor, hubble observe, cilium endpoint get). Nada manual que no quede en Git.
I-08 No se modifica ninguna regla de identidad existente salvo para AÑADIR la excepción de
     sonda o para restringir (nunca ampliar) puertos.
I-09 El conteo de políticas se recalcula y se actualiza en los comentarios del repo (H-12).
I-10 El repositorio debe quedar desplegable desde cero (recreate del clúster) sin pasos
     manuales no documentados.

==============================================================================
FASE 0 — PRE-FLIGHT Y LÍNEA BASE (no cambia nada en Git)
==============================================================================
0.1 Etiquetar el estado actual: `git tag pre-prompt3-<fecha>` y registrar el SHA.
0.2 Línea base de identidad (evidencia del problema, necesaria para el contraste):
      cilium endpoint get -l app.kubernetes.io/name=vault -o jsonpath='{range .[*]}{.ID}{"\t"}{.Status.Identity.Labels}{"\n"}{end}'
      cilium endpoint get -l app.kubernetes.io/name=external-secrets -o jsonpath='...'
      hubble observe --since 2m --verdict ALLOWED | head -50
    Guardar la salida en la evidencia del PR.
0.3 Inventario de sondas por workload (insumo de la Fase 2):
      kubectl get pods -n <ns> -o json | jq -r '.items[] | .metadata.name + " " +
        ((.spec.containers[] | select(.readinessProbe or .livenessProbe or .startupProbe) |
        (.name + ":" + ((.readinessProbe.httpGet.port // .readinessProbe.tcpSocket.port //
        .readinessProbe.exec.command // "exec") | tostring))) | join(","))'
    Ejecutar en los 11 namespaces. Las sondas `exec` no generan tráfico de red (no necesitan
    regla); las sondas httpGet/tcpSocket necesitan la excepción host→puerto de la Fase 2.
0.4 Capacidad: `kubectl describe node | grep -A8 "Allocated resources"` y
    `kubectl get pods -A -o json | jq '.items[].spec.containers[].resources'`.
    Computar el overhead del flip: nº de pods a inyectar × (requests del proxy definidas en
    1.1). REQUISITO: requests totales ≤ 80% del allocatable. Si no se cumple, bajar el sizing
    del proxy (mínimo 25m/32Mi) y repetir el cálculo. Registrar el número en la evidencia.
0.5 Verificar la compatibilidad PSA↔inyección: confirmar que istio-cni está Ready en el nodo
    (`kubectl -n istio-system get ds istio-cni` o el nombre real del DaemonSet) y que el
    chart de istiod soporta `pilot.cni.enabled` (`helm show values istio/istiod --version
    1.32.1 | grep -n -B2 -A2 "cni"`). Si el chart no soporta el campo, NO continuar: subir el
    hallazgo como bloqueante.

==============================================================================
FASE 1 — HABILITAR EL DATAPLANE SIDECAR (Git)
==============================================================================
1.1 `platform/components/service-mesh/istio/istiod-values.yaml` — añadir, verificando cada
    campo contra `helm show values` de la versión instalada:
      pilot:
        cni:
          enabled: true          # redirección vía istio-cni; elimina istio-init (PSA baseline)
      meshConfig:
        accessLogFile: /dev/stdout        # H-09: logs de acceso del mesh
        defaultConfig:
          holdApplicationUntilProxyStarts: true   # el app no arranca antes que el proxy
    Sizing global del proxy (verificar el campo exacto en el chart; si no existe, usar las
    anotaciones por workload de 1.2): requests 50m/64Mi, limits 500m/128Mi.
1.2 Anotaciones de sizing por workload (patrón determinista, aplicable vía kustomize patch en
    cada Deployment/StatefulSet del scope; si el chart no permite patchear el pod template,
    registrar el workload en la lista de excepciones y justificar):
      sidecar.istio.io/proxyCPU: "50m"
      sidecar.istio.io/proxyMemory: "64Mi"
      sidecar.istio.io/proxyCPULimit: "500m"
      sidecar.istio.io/proxyMemoryLimit: "128Mi"
    OBLIGATORIO: si se fija proxyCPU, fijar también proxyCPULimit (si no, el límite queda
    ilimitado). Aplicar primero a los 10 workloads de mayor memoria; el resto usa el default
    global.
1.3 Nuevo recurso `platform/config/ambient-enrollment/02-istiod-xds-allow-ccnp.yaml`
    (CCNP aditiva, patrón de las existentes; sync-wave 0):
      apiVersion: cilium.io/v2
      kind: CiliumClusterwideNetworkPolicy
      metadata:
        name: istiod-xds-allow
      spec:
        endpointSelector:
          matchExpressions:
            - key: io.cilium.k8s.namespace.labels.istio-injection
              operator: In
              values: ["enabled"]
        enableDefaultDeny: { ingress: false, egress: false }
        egress:
          - toEndpoints:
              - matchLabels:
                  k8s:io.kubernetes.pod.namespace: istio-system
                  app: istiod        # verificar la label real del pod de istiod
            toPorts:
              - ports: [{ port: "15012", protocol: TCP }]
    Verificar en runtime que el pod de istiod expone esa label y ese puerto (xDS).
1.4 Nuevas excepciones de sonda (un solo fichero:
    `platform/config/ambient-enrollment/03-probe-exceptions.yaml`, sync-wave 0). Por cada
    namespace del scope, una CNP que seleccione los pods del namespace y permita ÚNICAMENTE
    `fromEntities: [host]` hacia los puertos de sonda inventariados en 0.3 (httpGet/tcpSocket;
    las exec no van). Plantilla:
      apiVersion: cilium.io/v2
      kind: CiliumNetworkPolicy
      metadata:
        name: probe-exception-<ns>
        namespace: <ns>
      spec:
        endpointSelector:
          matchLabels:
            k8s:io.kubernetes.pod.namespace: <ns>
        ingress:
          - fromEntities: [host]
            toPorts:
              - ports:
                  - { port: "<puerto-de-sonda>", protocol: TCP }
    La lista de puertos por namespace sale de 0.3 y se documenta en el propio fichero. Si un
    puerto de sonda coincide con un puerto de API (p. ej. opensearch 9200), la regla es
    correcta igualmente: `host` solo lo puede originar el nodo (kubelet, port-forward), no un
    pod.
1.5 Transición de labels (MISMO fichero y mismo field manager que hoy posee el campo, para
    poder retirarlo con ServerSideApply):
    `platform/config/ambient-enrollment/namespaces-add-ambient-labels.yaml` — en cada uno de
    los 11 documentos Namespace:
      labels:
        istio-injection: enabled
        istio.io/dataplane-mode: null     # retira el label ambient vía SSA
    Mantener `argocd.argoproj.io/sync-options: Prune=false` y sync-wave 5 (DESPUÉS de 1.3 y
    1.4). Verificar tras el sync que el label ambient desaparece:
      kubectl get ns <ns> -o jsonpath='{.metadata.labels}'
    Si SSA no retira el key con null, aplicar el Namespace completo con el mapa de labels sin
    la clave (SSA merge) y re-verificar; dejar el procedimiento empleado en la evidencia.
1.6 Actualizar la cabecera del fichero de labels (H-12): sustituir la premisa obsoleta
    ("Vault sin TLS nativo… el mesh cifra el flujo") por el estado real: Vault, PostgreSQL,
    Redis, RabbitMQ y Prometheus sirven TLS nativo; el mesh aporta mTLS e identidad, no
    confidencialidad sobre esos puertos.
1.7 Commit 1 (canary): incluir SOLO el cambio de label del namespace `notifications` (el
    documento del resto queda con los dos labels pero SIN sync; para el canary, aplicar solo
    su documento y mantener los demás fuera del commit o comentados). Alternativa más simple
    y recomendada: dos commits — commit 1a con el label de notifications; commit 1b con los
    otros 10.

==============================================================================
FASE 2 — CANARY (notifications) Y COMPUERTAS
==============================================================================
2.1 Sync de commit 1a. Reiniciar los workloads de notifications:
      kubectl -n notifications rollout restart deployment
    (y StatefulSet/DaemonSet si existen; los pods hostNetwork no se inyectan).
2.2 COMPUERTA C-1 (inyección bajo PSA baseline):
      kubectl -n notifications get pods -o jsonpath='{range .items[*]}{.metadata.name}{"\t"}{.spec.containers[*].name}{"\n"}{end}'
    - Debe haber 2 contenedores (app + istio-proxy) y el pod Running 2/2.
    - NO debe existir un init container `istio-init` (la redirección es CNI). Si existe
      istio-init y el pod es rechazado por PSA, NO continuar: verificar `pilot.cni.enabled`
      y el encadenamiento de istio-cni; si persiste, detener y escalar.
2.3 COMPUERTA C-2 (sondas): todos los pods de notifications Ready; sin denegaciones de sonda
    en `cilium monitor --type drop` durante 5 minutos.
2.4 COMPUERTA C-3 (flujos): mailpit recibe el flujo legítimo (alertmanager→mailpit si
    monitoring ya está flipado; en el canary, verificar desde un pod del propio namespace que
    mailpit:1025 responde al handshake SMTP) y `hubble observe` muestra identidad de pod, no
    host. Si el flujo cruzado aún no está flipado, diferir esta compuerta a la Fase 3.
2.5 COMPUERTA C-4 (xDS): el sidecar del canary está Ready y conectado a istiod:
      kubectl -n notifications logs <pod> -c istio-proxy | grep -i "xds\|ads" | head
2.6 Si C-1..C-4 pasan, commit 1b (labels de los 10 namespaces restantes) y sync.

==============================================================================
FASE 3 — FLIP POR LOTES Y REINICIO DE WORKLOADS
==============================================================================
Orden obligatorio (de menor a mayor criticidad; entre lotes, verificar 3.4):
  L1 notifications (ya en canary)
  L2 monitoring
  L3 data-services
  L4 security + secrets-manager
  L5 repositories + devops-tools
  L6 cert-manager
  L7 headlamp + kiali-operator + microservices
3.1 Por cada namespace del lote:
      kubectl -n <ns> rollout restart deployment
      kubectl -n <ns> rollout restart statefulset
      kubectl -n <ns> rollout restart daemonset
    Excepciones documentadas:
      - Pods hostNetwork (fluent-bit-collector, node-exporter, cilium) NO se inyectan y NO
        necesitan restart por el label.
      - StatefulSets gestionados por operadores (CNPG instances, redis del ot-operator):
        borrar los pods de uno en uno y dejar que el operador los recree; verificar que el
        operador no entra en conflicto con el rollout.
      - Jobs: los ya completados no se tocan. Los futuros Jobs del scope deben llevar
        `sidecar.istio.io/inject: "false"` en su plantilla (ver 3.3).
3.2 COMPUERTA por lote (obligatoria antes del siguiente):
      a) Todos los pods 2/2 Running y Ready.
      b) `cilium endpoint get` de 3 pods del lote: identidad con labels del pod (NO host).
      c) `hubble observe --since 2m --namespace <ns>`: flujos con identidad de pod.
      d) Sin drops anómalos en `cilium monitor --type drop` durante 5 min.
      e) Flujos positivos del lote (ver tabla de la Fase 6).
3.3 Jobs y webhooks:
      - Jobs del scope (postgres-app-init, nexus config job, prometheus admission jobs,
        trivy scan jobs): añadir `sidecar.istio.io/inject: "false"` a la plantilla del Job.
        Para los Jobs generados por operadores (trivy), verificar si el operador permite
        anotar el Job (`helm show values aquasecurity/trivy-operator --version <v> | grep -i
        annotation`); si no, dejar documentado el workaround de parada del proxy
        (`kubectl exec <job-pod> -c istio-proxy -- pilot-agent request POST
        15020/quitquitquit`) y comprobar que el Job completa.
      - Webhooks de admisión (cert-manager webhook, ESO webhook, vault-agent-injector,
        trust-manager si aplica): pueden quedarse inyectados (PERMISSIVE + TCP passthrough).
        Verificar en el lote correspondiente que el apiserver los alcanza
        (`kubectl get validatingwebhookconfigurations`, `kubectl get pods` Ready) y que un
        recurso de prueba se admite. Si alguno falla, anotar su Deployment con
        `sidecar.istio.io/inject: "false"` (la identidad de Cilium se conserva igualmente
        porque el pod no está capturado) y documentarlo.
3.4 Al terminar los lotes: `kubectl get pods -A -o json | jq` para confirmar que ningún pod
    del scope tiene 1 solo contenedor salvo las excepciones documentadas (hostNetwork, Jobs,
    webhooks exceptuados).

==============================================================================
FASE 4 — CIERRE DEL PEAJE (Git, segundo commit)
==============================================================================
4.1 Eliminar del kustomization y borrar los 20 ficheros:
      platform/config/ambient-enrollment/*-network-policy-required-from-enrollment.yaml
    y el fichero `ambient-dataplane-baseline-ccnp.yaml`. Eliminar también sus entradas en
    `platform/config/ambient-enrollment/kustomization.yaml`.
4.2 Verificar en runtime que las puertas de host desaparecen:
      cilium endpoint get -l app.kubernetes.io/name=vault -o jsonpath='...Status.Policy' (o
      `cilium policy get`) → ninguna regla host→8200; solo la excepción de sonda y las reglas
      de identidad.
4.3 Verificar que no queda ninguna regla 15001/15008 ni 169.254.0.0/16 en el clúster:
      kubectl get cnp,ccnp -A -o yaml | grep -n "15008\|15001\|169.254" → vacío.
4.4 Recalcular el inventario de políticas y actualizar el comentario de
    `bootstrap/00-cilium/cilium-values.yaml` (conteo y referencia al flip) — H-12.

==============================================================================
FASE 5 — ENDURECIMIENTO DE POLÍTICAS (Git)
==============================================================================
5.1 H-05 Prometheus — `platform/config/prometheus-stack/prometheus-scrape-network-policy.yaml`,
    CNP `prometheus-ingress-config-zero-trust`: AÑADIR (no restringir aún) las reglas que
    faltaban y estaban marcadas NO VERIFICADO en el repo:
      - fromEndpoints monitoring/grafana → 9090 (datasource).
      - fromEndpoints monitoring/tempo → 9090 (remote-write del metrics-generator).
    Mantener kiali→9090 y gateway→9080. Tras el flip, la identidad se evalúa: verificar que
    la UI de Grafana consulta y que Tempo escribe (métricas RED presentes en Prometheus).
    NO deshabilitar el receptor remote-write (Tempo lo necesita); su exposición queda
    acotada por identidad a Tempo/Grafana/Kiali.
5.2 H-06 Mailpit — `platform/config/mailpit/mailpit-network-policy.yaml`: sustituir la regla
    "cuatro namespaces → ANY-PORT" por reglas acotadas:
      - repositories, devops-tools, microservices, monitoring → toPorts 1025 (SMTP).
      - istio-ingressgateway → 8025 (UI).
      - prometheus → 8025 (métricas MP_ENABLE_PROMETHEUS).
    Verificar: alertmanager→mailpit entrega; el resto de puertos denegado.
5.3 H-07 Hubble UI — nuevo `platform/config/cilium/hubble-ui-network-policy.yaml`:
      endpointSelector k8s-app=hubble-ui (kube-system); ingress ÚNICAMENTE
      `fromEntities: [host]` → puerto real de la UI (verificar con
      `kubectl -n kube-system get svc hubble-ui -o yaml`). El acceso del operador sigue
      siendo port-forward (llega como host). NO añadir remote-node ni cluster.
      Verificar: port-forward funciona; desde un pod del scope, hubble-ui:80 denegado.
5.4 H-09 Mesh — nuevos recursos en `platform/config/ambient-enrollment/04-mesh-security.yaml`
    (sync-wave 0):
      a) PeerAuthentication `default` en istio-system con `mtls.mode: PERMISSIVE` (postura
         explícita y documentada; PROHIBIDO STRICT por I-03).
      b) AuthorizationPolicy L4 de defensa en profundidad SOLO donde todos los llamadores
         están meshed (sidecar) y no hay Jobs ni llamadores no-meshed:
           - redis-authz: selector app=redis,redis_setup_type=standalone; ALLOW
             from.principals = SAs de gitlab, redis-insight y redis-operator → 6379.
           - rabbitmq-authz: selector app=rabbitmq; ALLOW principals = SA del operador y SA
             de Prometheus → 5671/15671/15692 (los puertos internos 4369/25672 solo entre
             pods rabbitmq).
         NO crear AuthorizationPolicy sobre vault (el gateway llega en claro y sería
         denegado) ni sobre postgres (el Job de inicialización no está inyectado). Dejarlo
         documentado en el fichero.
         Construir los principals enumerando los SA reales:
           kubectl get sa -n <ns> -o name
           principal = cluster.local/ns/<ns>/sa/<sa>
         Verificar cada AP con prueba positiva (flujo legítimo) y negativa (pod de prueba).
5.5 H-11 Trivy — `platform/components/security/trivy/trivy-network-policy.yaml`: sustituir
    las dos reglas `ANY-PEER → 443` por:
      - toFQDNs: [{matchName: "ghcr.io"}, {matchName: "registry.k8s.io"}] → 443
        (toFQDNs exige la regla DNS L7, ya presente en la CCNP dns-allowlist-clusterwide).
        Ampliar la lista SOLO con los FQDNs que el escáner realmente use, verificados en
        runtime (logs del Job de escaneo y `cilium monitor`); dejar la lista final en el
        fichero.
    Verificar: un escaneo descarga la DB de vulnerabilidades; desde un pod de prueba, la
    salida a 443 hacia un dominio no listado denegada.
5.6 H-10 Identidad — `platform/components/secrets-manager/vault-config-operator/values.yaml`:
      serviceAccount: { create: true, name: vault-config-operator }
    y en los 4 ficheros de `platform/config/vault-config-operator/bootstrap-sync/`
    (policy.yaml, kubernetes-auth-role.yaml, secret-engine-mount.yaml, vault-audit.yaml):
      authentication.serviceAccount.name: vault-config-operator
    Verificar el rol de Vault (`vault read auth/kubernetes/role/vault-config-operator`): debe
    vincular el SA nuevo; si vincula `default`, re-vincularlo y verificar que VCO reconcilia.
    Auditar el resto de workloads del plano material: ningún Deployment/StatefulSet del scope
    usa el SA `default` (crear SA dedicado vía values del chart donde exista); dejar la lista
    de workloads y SAs en la evidencia.

==============================================================================
FASE 6 — ENDURECIMIENTO DE CREDENCIALES Y AUDITORÍA (Git)
==============================================================================
6.1 H-04 PostgreSQL — credenciales por cliente (hoy el superusuario se comparte entre
    GitLab, SonarQube, Nexus y pgAdmin):
      - Nuevas rutas KV en Vault: secret/data/platform/databases/postgres-gitlab,
        -sonarqube, -nexus, -pgadmin (contraseñas distintas).
      - ExternalSecrets nuevos en repositories, devops-tools y data-services (patrón de
        postgres-es.yaml) y actualización de la configuración de cada cliente para usar su
        propio usuario (verificar el campo exacto de cada chart; GitLab: conexión de BD;
        SonarQube: sonar.jdbc.username; Nexus: NEXUS_DATASTORE_NEXUS_USERNAME; pgAdmin: su
        ES de credenciales).
      - Job de creación de roles (psql): crear roles gitlab/sonarqube/nexus/pgadmin con
        contraseñas desde Vault y privilegios limitados a su base (GRANT sólo sobre su DB;
        sin SUPERUSER; sin CREATEDB). El superusuario queda SOLO para el operador CNPG.
      - Verificar: cada cliente conecta con su rol; un cliente no puede leer la DB de otro
        (`\c` denegado); el Job de inicialización sigue funcionando.
6.2 H-04 Redis — separar credenciales por cliente si el chart lo soporta:
      - externalConfig del standalone con usuarios ACL (gitlab, redis-insight) y patrones de
        claves limitados; nuevas rutas KV platform/databases/redis-gitlab,
        redis-insight; actualizar GitLab y redis-insight.
      - Verificar el soporte de usuario ACL en cada cliente (chart/values); si un cliente no
        soporta usuario+contraseña, NO romper el flujo: mantener la credencial única,
        rotarla desde Vault y documentar la excepción en el fichero.
6.3 H-13 Auditoría de Vault — `platform/components/secrets-manager/vault/vault-values.yaml`:
      añadir un sidecar `audit-forwarder` (imagen alpine:3.20) que:
        - monta el volumen de auditoría (verificar el nombre real del volumen del StatefulSet:
          `kubectl -n secrets-manager get sts vault -o jsonpath='{.spec.volumeClaimTemplates}'`)
          en /vault/audit (readOnly);
        - ejecuta `tail -F /vault/audit/audit.log` → stdout (Fluent Bit lo recoge por
          /var/log/containers y lo envía a OpenSearch);
        - rota por tamaño con logrotate copytruncate (size 256M, rotate 7, compress) para que
          el PVC de 2Gi no llenen y dispare el fail-closed de Vault.
      Verificar: entradas de auditoría de Vault en el índice k8s-logs de OpenSearch; tamaño
      del fichero acotado; Vault sigue healthy (el dispositivo de auditoría no bloquea).
6.4 H-12 Documentación: censar comentarios obsoletos:
      grep -rn "HTTP plano\|122 políticas\|122 políticas" bootstrap platform → corregir el
      conteo final (tras Fase 4) y cualquier premisa del TLS de Vault. Dejar el censo y el
      resultado en la evidencia.

==============================================================================
FASE 7 — VERIFICACIÓN INTEGRAL, GOBERNANZA Y CIERRE
==============================================================================
7.1 Matriz de aceptación (por hallazgo; TODO debe pasar y quedar en la evidencia):
  H-01  a) cilium endpoint get en vault/external-secrets/postgres/redis: identidad con
           labels del pod, no host.
        b) hubble observe: ESO→vault:8200 y gitlab→postgres:5432 con identidad de pod.
        c) Prueba negativa: pod de prueba (kubectl run nettest --image=nicolaka/netshoot
           -n <ns del scope>) → vault:8200 denegado (cilium monitor muestra Policy denied
           y la conexión no establece).
        d) El check de gobernanza (7.2) pasa: 0 puertas de host fuera de las sondas.
  H-02  Pod de prueba → apiserver (https://192.168.49.2:8443/healthz) denegado; pod con
        egress permitida (ESO) → apiserver funciona. RBAC revisado (lista de SAs con permisos
        amplios en el scope y justificación).
  H-03  Prueba negativa de red (H-01c) + prueba positiva ESO/VCO (ExternalSecrets Ready,
        VCO reconcilia) + rol de Vault vinculado a los SAs correctos.
  H-04  Cada cliente con su rol/credencial; acceso cruzado denegado; TLS verificado
        (sslmode verify-full / TLS de Redis y RabbitMQ).
  H-05  POST de prueba a prometheus:9090/api/v1/write desde un pod sin permiso → denegado;
        Tempo remote-write activo; Grafana consulta; receptor activo solo para los
        principals permitidos.
  H-06  POST de prueba a alertmanager:9093 → denegado; entrega prometheus→alertmanager→
        mailpit funciona; SMTP de prueba desde un pod no listado → denegado.
  H-07  Pod de prueba → hubble-ui denegado; port-forward del operador funciona; relay solo
        accesible desde hubble-ui.
  H-08  Las 16 rutas del gateway responden (código HTTP o login) y cada UI conserva su
        autenticación de aplicación; acceso directo desde un pod del scope a las UIs
        restringido por CNP (verificar las que tienen regla de identidad).
  H-09  kubectl get peerauthentication -A → default PERMISSIVE; logs de acceso visibles en
        istio-proxy (kubectl logs <pod> -c istio-proxy | grep -i access); AuthorizationPolicy
        presentes y con prueba negativa (redis: pod de prueba → 6379 denegado).
  H-10  VCO con SA vault-config-operator (pod spec); rol de Vault vinculado al SA nuevo;
        censo de SAs default en el plano material vacío o justificado.
  H-11  Escaneo de Trivy exitoso; salida 443 a dominio no listado denegada; lista de FQDNs
        final documentada.
  H-12  grep sin resultados obsoletos; conteo de políticas actualizado y coincide con el
        inventario real (script de conteo).
  H-13  Entradas de auditoría de Vault en OpenSearch; rotación verificada; Vault healthy.
7.2 Gobernanza (nuevo `platform/ci/check-cnp-doors.py`, ejecutable en CI y documentado):
    - Parsea todas las CNP/CCNP del repo.
    - FAIL si: alguna regla abre puertos a fromEntities host/remote-node/cluster fuera de
      `platform/config/ambient-enrollment/03-probe-exceptions.yaml`; existe fromCIDR
      169.254.0.0/16; existen toPorts 15001/15008; existe ANY-PEER; existe toEntities
      cluster en políticas de workload; queda algún fichero *-required-from-enrollment.
    - WARN si: un workload con sonda httpGet/tcpSocket no tiene excepción de sonda.
    - Imprimir el inventario (nº de CNP/NP/CCNP) para la actualización de H-12.
    Regla de nacimiento (documentar en el README del repo): toda nueva CNP de identidad hacia
    un destino matriculado nace con su excepción de sonda y SIN puertas de host; toda
    excepción se documenta en el fichero de excepciones con fecha y motivación.
7.3 Cierre: PR(s) con los commits de las fases, evidencia (salidas de comandos) y el informe
    de aceptación por hallazgo. El repositorio debe quedar desplegable desde cero.

RESTRICCIONES
- Archivos permitidos: los citados en las fases y los NUEVOS de
  platform/config/ambient-enrollment/, platform/config/cilium/, platform/ci/ y los
  values/ES de los componentes afectados. Cualquier otro cambio se justifica en el PR.
- PROHIBIDO: re-enrolar ambient, crear waypoints, PeerAuthentication STRICT, ANY-PEER,
  abrir puertos de aplicación a host/remote-node/cluster, usar el SA default en el plano
  material, deshabilitar el default-deny de los 12 namespaces, tocar argocd/kube-system/
  istio-system salvo lo citado (hubble-ui CNP, PA default).
- PROHIBIDO romper los flujos positivos: si una compuerta falla, revertir el lote
  (rollout undo / volver al label anterior) y documentar; no avanzar con flujos rotos.
- Los comandos de reinicio y borrado de pods son del plano de ejecución; todo cambio
  duradero vive en Git.

CRITERIOS DE ACEPTACIÓN (verificar y reportar)
  kubectl get pods -A: todos los workloads del scope 2/2 (salvo excepciones documentadas).
  cilium endpoint get: identidad de pod (no host) en vault, postgres, redis, external-secrets.
  hubble observe --since 5m: flujos del plano material con identidad de pod.
  cilium monitor --type drop: 0 drops de sondas; drops solo en las pruebas negativas.
  Prueba negativa: nettest → vault:8200, apiserver, alertmanager:9093, redis:6379,
    hubble-ui → denegados.
  Prueba positiva: ESO/VCO→Vault, GitLab/Sonar/Nexus/pgAdmin→PostgreSQL, GitLab/Insight→Redis,
    Prometheus→Alertmanager→Mailpit, Grafana/Kiali→Prometheus, Tempo→Prometheus (remote-write),
    gateway→16 rutas.
  Istio: 0 PeerAuthentication STRICT; PA default PERMISSIVE; accessLogFile activo; APs
    presentes; istiod con pilot.cni.enabled=true; 0 pods con istio-init.
  Gobierno: check-cnp-doors.py pasa; conteo de políticas actualizado.
  Repo: git diff --stat coherente con las fases; sin ficheros *-required-from-enrollment.

ROLLBACK
  Revertir los commits en orden inverso (Git → ArgoCD sync) y reiniciar los workloads del
  scope (`rollout restart`) para devolverlos a ambient; verificar que los flujos positivos
  vuelven y que las puertas de host se restauran solo si se vuelve al estado anterior.
  El rollback es total (no parcial): no dejar el clúster en un estado mixto sin verificar.

ENTREGABLES
  1. Commits/PRs por fase con los ficheros citados.
  2. Evidencia de ejecución: salidas de los comandos de cada compuerta y de la matriz 7.1.
  3. Informe de aceptación por hallazgo (H-01..H-13) con el resultado y la evidencia
     asociada.
  4. `platform/ci/check-cnp-doors.py` funcionando y documentado.
```

---

## Trazabilidad hallazgo → sección del prompt

| Hallazgo | Sección | Artefacto principal | Verificación |
|---|---|---|---|
| H-01 | Fases 1-4, 7.1 | istiod-values, labels, 03-probe-exceptions, borrado del peaje | 7.1 H-01 a-d |
| H-02 | Fase 4 (cierre del peaje) + 7.1 | CNP egress existentes + istiod-xds CCNP | 7.1 H-02 |
| H-03 | Fase 4 + 5.6 | CNP de vault (estricta) + SA VCO | 7.1 H-03 |
| H-04 | Fase 6.1-6.2 | Roles PG, ACL Redis | 7.1 H-04 |
| H-05 | Fase 5.1 | prometheus-ingress CNP | 7.1 H-05 |
| H-06 | Fase 5.2 | mailpit CNP | 7.1 H-06 |
| H-07 | Fase 5.3 | hubble-ui CNP | 7.1 H-07 |
| H-08 | Fase 7.1 | CNP de UIs existentes | 7.1 H-08 |
| H-09 | Fase 1.1 + 5.4 | accessLogFile, PA, APs | 7.1 H-09 |
| H-10 | Fase 5.6 | SA VCO + auditoría de SAs | 7.1 H-10 |
| H-11 | Fase 5.5 | trivy CNP (toFQDNs) | 7.1 H-11 |
| H-12 | Fases 1.6, 4.4, 6.4 | comentarios + conteo | 7.1 H-12 |
| H-13 | Fase 6.3 | sidecar audit-forwarder | 7.1 H-13 |
