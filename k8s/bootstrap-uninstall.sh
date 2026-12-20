#!/bin/bash
# bootstrap-uninstall.sh
# Script para desinstalar los componentes instalados por bootstrap.sh
# Ejecutar desde la raíz del repositorio: ./k8s/bootstrap-uninstall.sh
# Orden de desinstalación (inverso a la instalación):
# 1. Applications de ArgoCD borradas en paralelo con un timeout global (ArgoCD aún activo borra sus recursos;
#    las que no terminen se fuerzan y sus residuos los barren las fases 3-6)
# 2. ArgoCD y metrics-server (Helm). El Redis standalone ya no se instala con bootstrap: se elimina
#    en FASE 1 junto con su Application y sus recursos gestionados.
# 3. Webhooks e instancias de CRDs con finalizers
# 4. Namespaces de Foundation y objetos huérfanos en etcd
# 5. Volúmenes persistentes y datos residuales
# 6. Longhorn (storage provisioner): requiere los PVs ya reclamados en la fase 5
# 7. CRDs, RBAC de clúster y StorageClasses
# 8. Cilium (CNI, release Helm de bootstrap.sh); KEEP_CILIUM=true lo conserva

set -euo pipefail

REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null || echo "$(pwd)")"
cd "$REPO_ROOT"

# Colores
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warning() { echo -e "${YELLOW}[WARNING]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }
log_step() { echo -e "${BLUE}[STEP]${NC} $1"; }
log_success() { echo -e "${GREEN}[SUCCESS]${NC} $1"; }

# Namespaces creados por Foundation (03-foundation/kustomization.yaml)
NAMESPACES=(
    "argocd"
    "cert-manager"
    "data-services"
    "devops-tools"
    "headlamp"
    "istio-system"
    "kiali-operator"
    "microservices"
    "monitoring"
    "notifications"
    "repositories"
    "security"
    "secrets-manager"
    "identity"
)

# StorageClasses creadas por Foundation
STORAGE_CLASSES=("local-default" "nfs")

# Políticas clusterwide de Cilium creadas por Foundation (sin namespace: sobreviven al borrado de namespaces)
CLUSTERWIDE_POLICIES=("dns-allowlist-clusterwide" "coredns-ingress-protection")

# Nombres de ClusterRoles, ClusterRoleBindings y Webhooks creados por bootstrap.sh y las apps de ArgoCD
CLUSTER_PATTERN="argocd|cert-manager|external-secrets|externalsecret|secretstore|vault|redis|cnpg|cloudnative-pg|rabbitmq|traefik|istio|kiali|trust-manager|prometheus|trivy|tempo|headlamp|opensearch|fluent-bit|mailpit|pgadmin|gitlab|jenkins|nexus|sonarqube|cilium|hubble"

# Grupos de API de los CRDs instalados (ArgoCD, cert-manager y trust-manager, ESO, VCO, Redis Operator, CNPG, RabbitMQ,
# Istio, Kiali, Gateway API, Prometheus, Trivy; traefik.* solo para limpiar instalaciones antiguas)
CRD_GROUP_PATTERN="argoproj\.io$|cert-manager\.io$|external-secrets\.io$|redhatcop\.redhat\.io$|opstreelabs\.in$|cnpg\.io$|rabbitmq\.com$|istio\.io$|kiali\.io$|gateway\.networking\.k8s\.io$|traefik\.io$|traefik\.containo\.us$|monitoring\.coreos\.com$|aquasecurity\.github\.io$"

ROOT_APP_NAME="platform-root"
SECRETS_DIR="k8s/.secrets"

# Ajustes de tiempo (sobrescribibles por entorno)
APP_DELETE_TIMEOUT="${APP_DELETE_TIMEOUT:-300}"   # espera global del prune de todas las Applications
NS_DELETE_TIMEOUT="${NS_DELETE_TIMEOUT:-180}"     # espera global del borrado de namespaces
SCAN_PARALLELISM="${SCAN_PARALLELISM:-8}"         # kubectl get en paralelo durante las purgas

# Funciones auxiliares
namespace_exists() { kubectl get namespace "$1" &>/dev/null; }

# Quitar finalizers de un recurso ($3 vacío = recurso de clúster)
strip_finalizers() {
    local kind=$1
    local name=$2
    local ns=${3:-}
    if [ -n "$ns" ]; then
        kubectl patch "$kind" "$name" -n "$ns" --type=merge -p '{"metadata":{"finalizers":null}}' >/dev/null 2>&1 || true
    else
        kubectl patch "$kind" "$name" --type=merge -p '{"metadata":{"finalizers":null}}' >/dev/null 2>&1 || true
    fi
}

list_platform_crds() {
    kubectl get crd -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' 2>/dev/null | grep -E "$CRD_GROUP_PATTERN" || true
}

# Elimina todas las instancias de los CRDs de la plataforma quitando antes sus finalizers
# (sus operadores ya no existen para procesarlos y bloquearían namespaces y CRDs).
purge_instances_of_crd() {
    local crd=$1 item ns name
    for item in $(kubectl get "$crd" -A -o jsonpath='{range .items[*]}{.metadata.namespace}{"/"}{.metadata.name}{"\n"}{end}' 2>/dev/null || true); do
        ns="${item%%/*}"
        name="${item#*/}"
        strip_finalizers "$crd" "$name" "$ns"
        if [ -n "$ns" ]; then
            kubectl delete "$crd" "$name" -n "$ns" --ignore-not-found --wait=false >/dev/null 2>&1 || true
        else
            kubectl delete "$crd" "$name" --ignore-not-found --wait=false >/dev/null 2>&1 || true
        fi
        log_info "$crd $item eliminado"
    done
}

purge_custom_resources() {
    log_step "Eliminando instancias residuales de CRDs de la plataforma..."
    export -f strip_finalizers log_info purge_instances_of_crd
    export GREEN NC
    list_platform_crds | xargs -r -P "$SCAN_PARALLELISM" -I{} bash -c 'purge_instances_of_crd "$1"' _ {} || true
}

# Elimina objetos que siguen en etcd bajo los namespaces de la plataforma (huérfanos de un namespace forzado
# o atascado); si sobreviven, reaparecen al recrear el namespace con el mismo nombre.
purge_orphans_of_type() {
    local r=$1 name ns
    kubectl get "$r" -A -o jsonpath='{range .items[*]}{.metadata.namespace}{" "}{.metadata.name}{"\n"}{end}' 2>/dev/null \
        | grep -E "^($ns_regex) " \
        | while read -r ns name; do
            strip_finalizers "$r" "$name" "$ns"
            kubectl delete "$r" "$name" -n "$ns" --ignore-not-found --wait=false >/dev/null 2>&1 || true
            log_info "$r/$name ($ns) eliminado"
        done || true
}

purge_orphan_resources() {
    log_step "Eliminando objetos huérfanos de los namespaces de la plataforma..."
    local ns_regex
    ns_regex="$(IFS='|'; echo "${NAMESPACES[*]}")"
    export ns_regex GREEN NC
    export -f strip_finalizers log_info purge_orphans_of_type
    kubectl api-resources --verbs=list,delete --namespaced -o name 2>/dev/null | grep -vE '^events(\.|$)' \
        | xargs -r -P "$SCAN_PARALLELISM" -I{} bash -c 'purge_orphans_of_type "$1"' _ {} || true
}

# Elimina las Applications mientras ArgoCD sigue activo para que borre sus recursos gestionados
delete_argocd_applications() {
    if ! namespace_exists "argocd" || ! kubectl get crd applications.argoproj.io &>/dev/null; then
        log_warning "ArgoCD no está presente; se omiten las Applications."
        return 0
    fi

    # Root App sin cascada: evita que vuelva a crear las apps hijas mientras se eliminan
    if kubectl get application "$ROOT_APP_NAME" -n argocd &>/dev/null; then
        log_info "Eliminando $ROOT_APP_NAME (sin cascada)..."
        strip_finalizers application "$ROOT_APP_NAME" argocd
        kubectl delete application "$ROOT_APP_NAME" -n argocd --timeout=60s >/dev/null 2>&1 || true
    fi

    # Todas las apps hijas a la vez: ArgoCD hace el prune en cascada de cada una en paralelo
    # y una sola espera global sustituye a la suma de timeouts por app.
    local list_cmd='{range .items[*]}{.metadata.name}{"\n"}{end}'
    local remaining app deadline last_log
    remaining="$(kubectl get applications -n argocd -o jsonpath="$list_cmd" 2>/dev/null || true)"
    if [ -z "$remaining" ]; then
        return 0
    fi
    log_info "Eliminando $(echo "$remaining" | wc -l) Applications en paralelo (timeout global ${APP_DELETE_TIMEOUT}s)..."
    kubectl delete applications -n argocd --all --wait=false >/dev/null 2>&1 || true

    deadline=$((SECONDS + APP_DELETE_TIMEOUT))
    last_log=$SECONDS
    while :; do
        remaining="$(kubectl get applications -n argocd -o jsonpath="$list_cmd" 2>/dev/null || true)"
        if [ -z "$remaining" ]; then
            log_success "Applications eliminadas."
            break
        fi
        if [ $SECONDS -ge $deadline ]; then
            log_warning "Sin terminar en ${APP_DELETE_TIMEOUT}s: $(echo "$remaining" | tr '\n' ' '); se fuerzan y sus residuos se limpian después."
            for app in $remaining; do
                strip_finalizers application "$app" argocd
            done
            kubectl delete applications -n argocd --all --ignore-not-found --wait=false >/dev/null 2>&1 || true
            break
        fi
        if [ $((SECONDS - last_log)) -ge 30 ]; then
            log_info "Esperando prune de ArgoCD: $(echo "$remaining" | tr '\n' ' ')"
            last_log=$SECONDS
        fi
        sleep 5
    done
}

# Elimina recursos de clúster cuyo nombre coincide con CLUSTER_PATTERN
delete_cluster_resources_by_name() {
    local kind=$1
    local item
    for item in $(kubectl get "$kind" -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' 2>/dev/null | grep -E "$CLUSTER_PATTERN" || true); do
        if kubectl delete "$kind" "$item" --ignore-not-found >/dev/null 2>&1; then
            log_info "$kind $item eliminado"
        else
            log_warning "No se pudo eliminar $kind $item"
        fi
    done
}

delete_platform_crds() {
    local crd
    for crd in $(list_platform_crds); do
        if kubectl delete crd "$crd" --ignore-not-found --timeout=60s >/dev/null 2>&1; then
            log_info "CRD $crd eliminado"
        else
            log_warning "CRD $crd atascado; quitando finalizers..."
            strip_finalizers crd "$crd"
            kubectl delete crd "$crd" --ignore-not-found --wait=false >/dev/null 2>&1 || true
        fi
    done
}

# Elimina PVs que pertenecían a los namespaces de la plataforma y sus datos en Minikube
delete_platform_volumes() {
    local item name claim_ns ns elapsed=0

    # Dar tiempo al provisioner para reclamar (reclaimPolicy: Delete) y borrar los datos del host
    while kubectl get pv -o jsonpath='{range .items[*]}{.spec.claimRef.namespace}{"\n"}{end}' 2>/dev/null \
            | grep -qxE "$(IFS='|'; echo "${NAMESPACES[*]}")"; do
        if [ $elapsed -ge 60 ]; then
            break
        fi
        sleep 5
        elapsed=$((elapsed + 5))
    done

    for item in $(kubectl get pv -o jsonpath='{range .items[*]}{.metadata.name}{"|"}{.spec.claimRef.namespace}{"\n"}{end}' 2>/dev/null || true); do
        name="${item%%|*}"
        claim_ns="${item#*|}"
        for ns in "${NAMESPACES[@]}"; do
            if [ "$claim_ns" == "$ns" ]; then
                strip_finalizers pv "$name"
                kubectl delete pv "$name" --ignore-not-found --wait=false >/dev/null 2>&1 || true
                log_info "PV $name ($claim_ns) eliminado"
            fi
        done
    done

    # Datos del storage-provisioner de Minikube: si sobreviven, Vault arrancaría
    # ya inicializado con claves de la instalación anterior.
    local mk_profile
    mk_profile="$(kubectl config current-context 2>/dev/null || true)"
    if command -v minikube &>/dev/null && [ -n "$mk_profile" ] && minikube status -p "$mk_profile" &>/dev/null; then
        log_info "Eliminando datos residuales de /tmp/hostpath-provisioner en Minikube ($mk_profile)..."
        local paths=""
        for ns in "${NAMESPACES[@]}"; do
            paths+=" /tmp/hostpath-provisioner/$ns"
        done
        minikube ssh -p "$mk_profile" -- "sudo rm -rf$paths" >/dev/null 2>&1 || true
    else
        log_warning "No se pudo acceder a Minikube (perfil '$mk_profile'): se OMITE la limpieza de /tmp/hostpath-provisioner."
        log_warning "Si el nodo conserva datos de PVCs con el mismo nombre, Postgres/Vault podrían arrancar con datos viejos."
        log_warning "Limpia a mano: minikube ssh -p <perfil> -- 'sudo rm -rf /tmp/hostpath-provisioner/*'"
    fi
}

# Esperar a que un namespace esté completamente limpio
wait_for_namespace_deletion() {
    local ns=$1
    local timeout=${2:-120}
    local elapsed=0

    while kubectl get namespace "$ns" &>/dev/null; do
        if [ $elapsed -ge $timeout ]; then
            log_warning "Timeout esperando eliminación de namespace $ns"
            return 1
        fi
        sleep 2
        elapsed=$((elapsed + 2))
    done
    return 0
}

# Forzar eliminación de namespace atascado: vacía spec.finalizers vía la API /finalize (sin jq)
force_delete_namespace() {
    local ns=$1
    log_warning "Forzando eliminación del namespace $ns..."
    kubectl get namespace "$ns" -o json 2>/dev/null \
        | sed 's/"kubernetes"//' \
        | kubectl replace --raw "/api/v1/namespaces/$ns/finalize" -f - >/dev/null 2>&1 || true
}

# Namespaces de la plataforma que aún existen (una sola llamada a la API)
pending_namespaces() {
    local existing ns
    existing="$(kubectl get namespaces -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' 2>/dev/null || true)"
    for ns in "${NAMESPACES[@]}"; do
        if grep -qx "$ns" <<<"$existing"; then
            echo "$ns"
        fi
    done
}

# metrics-server lo instala bootstrap.sh por Helm en kube-system. Si el APIService
# existe pero no hay release Helm (addon del distro: k3s, microk8s, minikube
# addon), no se toca — mismo criterio que con el Cilium ajeno.
uninstall_metrics_server() {
    if ! helm status metrics-server -n kube-system &>/dev/null; then
        log_warning "metrics-server no fue instalado por bootstrap.sh (sin release Helm); se omite."
        return 0
    fi
    log_info "Desinstalando metrics-server..."
    if helm uninstall metrics-server -n kube-system --wait --timeout 2m >/dev/null 2>&1; then
        log_success "metrics-server desinstalado."
    else
        log_warning "helm uninstall metrics-server no terminó correctamente."
    fi
    # Por si el APIService quedó apuntando a un Service inexistente (FailedDiscovery).
    kubectl delete apiservice v1beta1.metrics.k8s.io --ignore-not-found >/dev/null 2>&1 || true
}

# Longhorn lo instala bootstrap.sh por Helm en longhorn-system. Va DESPUÉS de la
# fase de volúmenes: los PVCs de la plataforma ya se borraron con sus namespaces
# y el provisioner ha tenido tiempo de reclamar los PVs (reclaimPolicy Delete).
# Desinstalarlo antes dejaría los PVs atascados (sin driver que los reclame).
uninstall_longhorn() {
    if ! helm status longhorn -n longhorn-system &>/dev/null; then
        log_warning "Longhorn no fue instalado por bootstrap.sh (sin release Helm); se omite."
        return 0
    fi

    # Longhorn bloquea su propio borrado mientras esta confirmación no esté en true.
    log_info "Confirmando borrado de Longhorn (deleting-confirmation-flag)..."
    kubectl -n longhorn-system patch -p '{"value":"true"}' --type=merge lhs deleting-confirmation-flag >/dev/null 2>&1 || true

    log_info "Desinstalando Longhorn..."
    if helm uninstall longhorn -n longhorn-system --wait --timeout 10m >/dev/null 2>&1; then
        log_success "Longhorn desinstalado."
    else
        log_warning "helm uninstall longhorn no terminó correctamente."
    fi

    # Residuos: namespace, StorageClasses y CRDs de longhorn.io. Los CRDs llevan
    # finalizers que atendía el manager ya eliminado: se quitan a mano.
    kubectl delete namespace longhorn-system --ignore-not-found --wait=false >/dev/null 2>&1 || true
    local sc crd
    for sc in longhorn longhorn-static; do
        if kubectl get storageclass "$sc" &>/dev/null; then
            kubectl delete storageclass "$sc" --ignore-not-found >/dev/null 2>&1 \
                && log_info "StorageClass $sc eliminado." \
                || log_warning "No se pudo eliminar StorageClass $sc"
        fi
    done
    for crd in $(kubectl get crd -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' 2>/dev/null | grep -E 'longhorn\.io$' || true); do
        strip_finalizers crd "$crd"
        kubectl delete crd "$crd" --ignore-not-found --wait=false >/dev/null 2>&1 || true
        log_info "CRD $crd eliminado"
    done

    # Datos de los volúmenes en el nodo (análogo a /tmp/hostpath-provisioner):
    # si sobreviven, un reinstall montaría volúmenes con datos de la instalación anterior.
    local mk_profile
    mk_profile="$(kubectl config current-context 2>/dev/null || true)"
    if command -v minikube &>/dev/null && [ -n "$mk_profile" ] && minikube status -p "$mk_profile" &>/dev/null; then
        minikube ssh -p "$mk_profile" -- "sudo rm -rf /var/lib/longhorn" >/dev/null 2>&1 || true
    fi
}

# Cilium lo instala bootstrap.sh por Helm en kube-system. Se desinstala el último: sin CNI los pods
# nuevos no arrancan hasta reinstalarlo con bootstrap.sh. Si no hay release Helm (Cilium ajeno,
# p. ej. addon de minikube), no se toca.
uninstall_cilium() {
    if [ "${KEEP_CILIUM:-false}" == "true" ]; then
        log_info "KEEP_CILIUM=true: se conserva Cilium."
        return 0
    fi
    if ! helm status cilium -n kube-system &>/dev/null; then
        log_warning "Cilium no fue instalado por bootstrap.sh (sin release Helm); se omite."
        return 0
    fi

    log_info "Desinstalando Cilium..."
    if helm uninstall cilium -n kube-system --wait >/dev/null 2>&1; then
        log_success "Cilium desinstalado."
    else
        log_warning "helm uninstall cilium no terminó correctamente."
    fi

    # Residuos de Hubble en kube-system (namespace que este script no borra):
    # - Secrets que genera el Job certgen en tiempo de ejecución (Helm no los gestiona);
    #   un cilium-ca viejo contaminaría el siguiente bootstrap.
    # - Objetos que despliega Argo CD (config-cilium) por si la cascada fue forzada.
    log_info "Limpiando residuos de Hubble en kube-system..."
    local item
    for item in \
        "secret/cilium-ca kube-system" \
        "secret/hubble-server-certs kube-system" \
        "secret/hubble-relay-client-certs kube-system" \
        "secret/hubble-relay-server-certs kube-system" \
        "secret/hubble-ui-client-certs kube-system" \
        "cnp/hubble-relay-allow-ui-only kube-system" \
        "servicemonitor/hubble-metrics kube-system" \
        "podmonitor/cilium-agent kube-system" \
        "prometheusrule/hubble-network-drops monitoring"; do
        kubectl delete "${item% *}" -n "${item#* }" --ignore-not-found >/dev/null 2>&1 || true
    done
    kubectl -n kube-system delete job,cronjob -l app.kubernetes.io/part-of=cilium --ignore-not-found >/dev/null 2>&1 || true

    # El operador crea los CRDs de cilium.io; Helm no los elimina
    local crd
    for crd in $(kubectl get crd -o name 2>/dev/null | grep -E 'cilium\.io$' || true); do
        kubectl delete "$crd" --ignore-not-found --wait=false >/dev/null 2>&1 || true
        log_info "$crd eliminado"
    done
}

PHASE_START=$SECONDS
phase_done() {
    log_info "⏱  $1: $((SECONDS - PHASE_START))s (acumulado: ${SECONDS}s)"
    PHASE_START=$SECONDS
}

# ============================================
# Inicio del script
# ============================================
echo ""
echo "========================================="
echo "  🗑️  PLATAFORM UNINSTALL"
echo "========================================="
echo ""

# Confirmar desinstalación
read -p "⚠️  Esta acción eliminará TODOS los namespaces de la plataforma, sus recursos, Longhorn, metrics-server y Cilium (CNI; KEEP_CILIUM=true lo conserva). ¿Continuar? (y/N): " -n 1 -r
echo
if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    log_info "Desinstalación cancelada."
    exit 0
fi

# ============================================
# FASE 1: Applications de ArgoCD (ArgoCD aún activo elimina lo que gestiona)
# ============================================
log_step "FASE 1: Eliminando Applications de ArgoCD en paralelo..."
delete_argocd_applications
phase_done "FASE 1"

# ============================================
# FASE 2: Componentes instalados con Helm por bootstrap.sh
# ============================================
log_step "FASE 2: Desinstalando componentes con Helm (orden correcto)..."

# ArgoCD (su Redis es embebido; no afecta al standalone)
if namespace_exists "argocd"; then
    log_info "Desinstalando ArgoCD..."
    helm uninstall argocd -n argocd --wait 2>/dev/null && log_success "ArgoCD desinstalado." || log_warning "ArgoCD no estaba instalado"
else
    log_warning "Namespace argocd no existe, omitiendo ArgoCD."
fi

# metrics-server (Helm, kube-system): independiente del resto de la plataforma.
uninstall_metrics_server
phase_done "FASE 2"


# ============================================
# FASE 3: Webhooks e instancias de CRDs
# ============================================
log_step "FASE 3: Eliminando webhooks e instancias de CRDs..."

# Webhooks huérfanos apuntan a servicios inexistentes y bloquean la creación y el borrado de recursos
delete_cluster_resources_by_name validatingwebhookconfiguration
delete_cluster_resources_by_name mutatingwebhookconfiguration
purge_custom_resources
phase_done "FASE 3"

# ============================================
# FASE 4: Eliminar namespaces de Foundation
# ============================================
log_step "FASE 4: Eliminando namespaces..."

for ns in "${NAMESPACES[@]}"; do
    if namespace_exists "$ns"; then
        log_info "Eliminando namespace: $ns"
        kubectl delete namespace "$ns" --wait=false >/dev/null 2>&1 || true
    else
        log_warning "Namespace $ns no existe, omitiendo."
    fi
done

# Una única espera global (los 13 borrados corren a la vez) y, si alguno se atasca,
# una sola purga de residuos para todos en lugar de una por namespace.
ns_deadline=$((SECONDS + NS_DELETE_TIMEOUT))
while :; do
    mapfile -t pending_ns < <(pending_namespaces)
    if [ ${#pending_ns[@]} -eq 0 ] || [ $SECONDS -ge $ns_deadline ]; then
        break
    fi
    sleep 3
done

if [ ${#pending_ns[@]} -gt 0 ]; then
    log_error "Namespaces atascados en Terminating: ${pending_ns[*]}. Limpiando residuos y forzando..."
    purge_custom_resources
    purge_orphan_resources
    for ns in "${pending_ns[@]}"; do
        force_delete_namespace "$ns"
    done
    for ns in "${pending_ns[@]}"; do
        wait_for_namespace_deletion "$ns" 30 || log_error "Namespace $ns sigue presente; revísalo con: kubectl get namespace $ns -o yaml"
    done
fi
phase_done "FASE 4"

# ============================================
# FASE 5: Volúmenes persistentes y datos residuales
# ============================================
purge_orphan_resources

log_step "FASE 5: Eliminando volúmenes persistentes de la plataforma..."
delete_platform_volumes
phase_done "FASE 5"

# ============================================
# FASE 6: Longhorn (storage provisioner)
# ============================================
log_step "FASE 6: Desinstalando Longhorn..."
uninstall_longhorn
phase_done "FASE 6"

# ============================================
# FASE 7: CRDs, RBAC de clúster y StorageClasses
# ============================================
log_step "FASE 7: Eliminando CRDs, RBAC de clúster y StorageClasses..."

purge_custom_resources
delete_platform_crds
delete_cluster_resources_by_name clusterrolebinding
delete_cluster_resources_by_name clusterrole
delete_cluster_resources_by_name ingressclass
delete_cluster_resources_by_name validatingwebhookconfiguration
delete_cluster_resources_by_name mutatingwebhookconfiguration

for sc in "${STORAGE_CLASSES[@]}"; do
    if kubectl get storageclass "$sc" &>/dev/null; then
        if kubectl delete storageclass "$sc" >/dev/null 2>&1; then
            log_info "StorageClass $sc eliminado."
        else
            log_warning "No se pudo eliminar StorageClass $sc"
        fi
    fi
done

for ccnp in "${CLUSTERWIDE_POLICIES[@]}"; do
    if kubectl get ciliumclusterwidenetworkpolicy "$ccnp" &>/dev/null; then
        if kubectl delete ciliumclusterwidenetworkpolicy "$ccnp" >/dev/null 2>&1; then
            log_info "CiliumClusterwideNetworkPolicy $ccnp eliminada."
        else
            log_warning "No se pudo eliminar CiliumClusterwideNetworkPolicy $ccnp"
        fi
    fi
done

# Residuos en namespaces que este script no borra (default, kube-system,
# kubernetes-dashboard...): istiod inyecta istio-ca-* en cada namespace y
# quedan huérfanos al desinstalar istio-system.
log_info "Limpiando configmaps istio-ca-* inyectados por istiod..."
kubectl delete configmap istio-ca-crl istio-ca-root-cert -A --ignore-not-found >/dev/null 2>&1 || true

# Leases de leader-election que nadie reclama tras desinstalar
# (cert-manager-*, cilium-operator-*). kube-system nunca se borra.
log_info "Limpiando leases de leader-election huérfanos en kube-system..."
kubectl get leases -n kube-system -o name 2>/dev/null | grep -E "$CLUSTER_PATTERN" \
    | xargs -r kubectl delete -n kube-system --ignore-not-found >/dev/null 2>&1 || true

# CNPs de Foundation en kube-system (el namespace no se borra). Deben
# eliminarse antes de que FASE 8 quite los CRDs de cilium; con
# KEEP_CILIUM=true un deny-all residual seguiría bloqueando el cluster.
kubectl delete cnp -n kube-system --all --ignore-not-found >/dev/null 2>&1 || true
phase_done "FASE 7"

# ============================================
# FASE 8: Cilium (CNI)
# ============================================
log_step "FASE 8: Desinstalando Cilium..."
uninstall_cilium
phase_done "FASE 8"

# ============================================
# FASE 9: Verificación final
# ============================================
log_step "FASE 9: Verificación final..."

NS_REGEX="$(IFS='|'; echo "${NAMESPACES[*]}")"

echo ""
log_info "=== NAMESPACES RESIDUALES ==="
kubectl get namespaces --no-headers 2>/dev/null | grep -E "^($NS_REGEX)[[:space:]]" || echo "   Ninguno."

echo ""
log_info "=== CRDs RESIDUALES ==="
list_platform_crds | grep . || echo "   Ninguno."

echo ""
log_info "=== RBAC Y WEBHOOKS RESIDUALES ==="
kubectl get clusterrole,clusterrolebinding,validatingwebhookconfiguration,mutatingwebhookconfiguration -o name 2>/dev/null \
    | grep -E "$CLUSTER_PATTERN" || echo "   Ninguno."

echo ""
log_info "=== RELEASES HELM RESIDUALES ==="
helm list -A --no-headers 2>/dev/null | grep -E 'argocd|cilium|longhorn|metrics-server' || echo "   Ninguno."

echo ""
log_info "=== PVs RESIDUALES ==="
kubectl get pv -o jsonpath='{range .items[*]}{.metadata.name}{" "}{.spec.claimRef.namespace}{"\n"}{end}' 2>/dev/null \
    | grep -E "[[:space:]]($NS_REGEX)$" || echo "   Ninguno."

echo ""
log_success "Desinstalación completada."

if ls "$SECRETS_DIR"/vault-init*.json &>/dev/null; then
    log_warning "Las claves de Vault en $SECRETS_DIR pertenecen a la instalación eliminada y ya no sirven."
    log_warning "bootstrap.sh las conservará renombradas (.old.json) al reinicializar Vault; bórralas cuando ya no las necesites."
fi