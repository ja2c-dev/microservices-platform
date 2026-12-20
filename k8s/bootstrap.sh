#!/bin/bash
# bootstrap.sh
# Script de bootstrap para desplegar la plataforma base (Cilium, metrics-server, Foundation, ArgoCD y Vault). El edge es el
# Gateway de Istio (Traefik retirado: cleanup_legacy_traefik elimina sus restos del cluster). Redis ya no se instala aquí: es un componente GitOps (Application redis, wave 06).
# Ejecutar desde la raíz del repositorio: ./k8s/bootstrap/bootstrap.sh

set -e  # Detener el script si cualquier comando falla

# ============================================
# Configuración de rutas y namespaces
# ============================================
REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null || echo "$(pwd)")"
cd "$REPO_ROOT"

FOUNDATION_PATH="k8s/bootstrap/03-foundation"
CILIUM_VALUES="k8s/bootstrap/00-cilium/cilium-values.yaml"
CILIUM_VERSION="${CILIUM_VERSION:-1.20.5}"
# Longhorn desactivado: iscsid del nodo minikube está roto (crash
# 255, "Can not bind IPC socket" vs iscsid.socket de systemd) y los
# volúmenes nunca hacen attach. Se usa el provisioner del distro.
#LONGHORN_VALUES="k8s/bootstrap/01-storage-provisioner/longhorn-values.yaml"
#LONGHORN_VERSION="${LONGHORN_VERSION:-1.13.1}"
METRICS_SERVER_VALUES="k8s/bootstrap/02-metrics-server/metrics-server-values.yaml"
METRICS_SERVER_VERSION="${METRICS_SERVER_VERSION:-3.14.0}"
ARGOCD_VALUES="k8s/bootstrap/04-argocd/argocd-values.yaml"
ARGOCD_NETPOL="k8s/bootstrap/04-argocd/argocd-network-policy.yaml"
ROOT_APP="k8s/bootstrap/05-platform-orchestration/root-app-of-apps.yaml"

NAMESPACE_ARGOCD="argocd"
NAMESPACE_VAULT="secrets-manager"

# Vault: init/unseal/seed del auth (Fase 3)
VAULT_POD="vault-0"
VAULT_KEY_SHARES=5
VAULT_KEY_THRESHOLD=3
SECRETS_DIR="k8s/.secrets"
VAULT_INIT_FILE="$SECRETS_DIR/vault-init.json"

# Colores para mensajes
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# ============================================
# Funciones auxiliares
# ============================================
log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# ============================================
# Validación de herramientas previas
# ============================================
validate_tools() {
    log_info "Verificando herramientas necesarias..."

    # Verificar kubectl
    if ! command -v kubectl &> /dev/null; then
        log_error "kubectl no está instalado o no está en el PATH."
        exit 1
    fi
    log_success "kubectl encontrado: $(kubectl version --client --short 2>/dev/null || echo 'versión desconocida')"

    # Verificar helm
    if ! command -v helm &> /dev/null; then
        log_error "helm no está instalado o no está en el PATH."
        exit 1
    fi
    log_success "helm encontrado: $(helm version --short 2>/dev/null || echo 'versión desconocida')"

    # Verificar cluster Kubernetes (opcional, pero recomendado)
    if ! kubectl cluster-info &> /dev/null; then
        log_error "No se puede conectar al cluster Kubernetes."
        exit 1
    fi
    log_success "Cluster Kubernetes accesible: $(kubectl cluster-info | head -1)"
}

# Función para verificar existencia de un namespace
namespace_exists() {
    kubectl get namespace "$1" &>/dev/null
    return $?
}


# ============================================
# Funciones de Vault (Fase 3)
# ============================================
vault_cmd() {
    kubectl exec -n "$NAMESPACE_VAULT" "$VAULT_POD" -c vault -- "$@"
}

# Codigo de `vault status`: 0 = desellado, 2 = sellado, 1 = error/no disponible
vault_status_code() {
    local rc=0
    vault_cmd vault status >/dev/null 2>&1 || rc=$?
    echo "$rc"
}

wait_for_vault_pod() {
    log_info "Esperando a que ArgoCD despliegue $VAULT_POD (puede tardar varios minutos)..."
    local timeout=${VAULT_POD_TIMEOUT:-900}
    local elapsed=0
    # vault-0 monta el secret vault-tls que emite cert-manager: si la cadena
    # Certificate->Secret va lenta (webhook de cert-manager aún sin servir), el pod
    # queda en FailedMount. Se espera ambas condiciones en el mismo presupuesto.
    until kubectl get secret vault-tls -n "$NAMESPACE_VAULT" &>/dev/null \
        && [ "$(kubectl get pod "$VAULT_POD" -n "$NAMESPACE_VAULT" -o jsonpath='{.status.phase}' 2>/dev/null)" == "Running" ]; do
        if [ $elapsed -ge $timeout ]; then
            log_error "$VAULT_POD no llegó a Running en ${timeout}s (VAULT_POD_TIMEOUT lo amplía)."
            kubectl get pod "$VAULT_POD" -n "$NAMESPACE_VAULT" 2>/dev/null || true
            kubectl get certificate -A 2>/dev/null | grep -i vault || true
            kubectl get applications -n "$NAMESPACE_ARGOCD" 2>/dev/null || true
            exit 1
        fi
        if [ $((elapsed % 60)) -eq 0 ] && [ $elapsed -gt 0 ]; then
            if ! kubectl get secret vault-tls -n "$NAMESPACE_VAULT" &>/dev/null; then
                log_info "Aún no existe el secret vault-tls: cert-manager sigue emitiendo el Certificate."
            else
                log_info "$VAULT_POD: $(kubectl get pod "$VAULT_POD" -n "$NAMESPACE_VAULT" -o jsonpath='{.status.phase}' 2>/dev/null || echo 'todavía no existe')"
            fi
        fi
        sleep 5
        elapsed=$((elapsed + 5))
    done

    # El pod no queda Ready mientras esté sellado; esperamos a que la API responda.
    elapsed=0
    until [ "$(vault_status_code)" != "1" ]; do
        if [ $elapsed -ge 300 ]; then
            log_error "La API de Vault no respondió en 300s."
            exit 1
        fi
        sleep 5
        elapsed=$((elapsed + 5))
    done
    log_success "Vault responde."
}

vault_is_initialized() {
    vault_cmd vault status -format=json 2>/dev/null | grep -q '"initialized": *true'
}

read_unseal_keys() {
    sed -n '/"unseal_keys_b64"/,/\]/p' "$VAULT_INIT_FILE" | grep -o '"[^"]*"' | grep -v 'unseal_keys_b64' | tr -d '"'
}

read_root_token() {
    grep -o '"root_token"[[:space:]]*:[[:space:]]*"[^"]*"' "$VAULT_INIT_FILE" | sed 's/.*"\([^"]*\)"$/\1/'
}

vault_init() {
    mkdir -p "$SECRETS_DIR"
    chmod 700 "$SECRETS_DIR" 2>/dev/null || true

    # Un archivo previo pertenece a una instalación anterior: se conserva renombrado.
    if [ -f "$VAULT_INIT_FILE" ]; then
        local backup="$SECRETS_DIR/vault-init-$(date +%Y%m%d-%H%M%S).old.json"
        mv "$VAULT_INIT_FILE" "$backup"
        log_warning "Archivo de init previo movido a: $backup"
    fi

    log_info "Inicializando Vault (${VAULT_KEY_SHARES} claves, umbral ${VAULT_KEY_THRESHOLD})..."
    (umask 077; vault_cmd vault operator init \
        -key-shares="$VAULT_KEY_SHARES" \
        -key-threshold="$VAULT_KEY_THRESHOLD" \
        -format=json > "$VAULT_INIT_FILE.tmp")
    mv "$VAULT_INIT_FILE.tmp" "$VAULT_INIT_FILE"
    chmod 600 "$VAULT_INIT_FILE" 2>/dev/null || true
    log_success "Vault inicializado. Claves y root token guardados en: $VAULT_INIT_FILE"
}

vault_unseal() {
    if [ "$(vault_status_code)" == "0" ]; then
        log_success "Vault ya está desellado."
        return 0
    fi

    local keys=()
    mapfile -t keys < <(read_unseal_keys)
    if [ ${#keys[@]} -lt "$VAULT_KEY_THRESHOLD" ]; then
        log_error "No se encontraron suficientes unseal keys en $VAULT_INIT_FILE."
        exit 1
    fi

    log_info "Desellando Vault..."
    local key
    for key in "${keys[@]}"; do
        [ "$(vault_status_code)" == "0" ] && break
        vault_cmd vault operator unseal "$key" >/dev/null
    done

    if [ "$(vault_status_code)" != "0" ]; then
        log_error "Vault sigue sellado. Verifica que $VAULT_INIT_FILE corresponda a esta instalación."
        exit 1
    fi
    log_success "Vault desellado."
}

# Semilla mínima para que el VCO pueda autenticarse; el resto lo crea el VCO desde Git.
vault_seed_auth() {
    local token
    token="$(read_root_token)"
    if [ -z "$token" ]; then
        log_error "No se encontró el root token en $VAULT_INIT_FILE."
        exit 1
    fi

    log_info "Configurando auth/kubernetes y el rol vault-config-operator..."
    kubectl exec -i -n "$NAMESPACE_VAULT" "$VAULT_POD" -c vault -- env VAULT_TOKEN="$token" sh -s >/dev/null <<'EOF'
set -e
vault auth list | grep -q '^kubernetes/' || vault auth enable kubernetes
vault write auth/kubernetes/config kubernetes_host="https://$KUBERNETES_SERVICE_HOST:443"
vault policy write vault-config-operator - <<'POLICY'
path "sys/mounts/*"           { capabilities = ["create","read","update","delete","list"] }
path "sys/mounts"             { capabilities = ["read","list"] }
path "sys/policies/acl/*"     { capabilities = ["create","read","update","delete","list"] }
path "sys/policy/*"           { capabilities = ["create","read","update","delete","list"] }
path "auth/kubernetes/role/*" { capabilities = ["create","read","update","delete","list"] }
path "sys/audit"              { capabilities = ["read","list","sudo"] }
path "sys/audit/*"            { capabilities = ["create","read","update","delete","list","sudo"] }
POLICY
vault write auth/kubernetes/role/vault-config-operator \
  bound_service_account_names=vault-config-operator-controller-manager \
  bound_service_account_namespaces=secrets-manager \
  policies=vault-config-operator \
  ttl=1h
EOF
    log_success "Auth de Vault configurado."
}

# Semillas de credenciales de componentes (idempotente: solo crea el path si NO existe;
# un bootstrap repetido NO rota contraseñas ya establecidas).
# Requiere el motor KV v2 'secret/', que crea el VCO (SecretEngineMount): se espera a que exista.
# Cada path se escribe en UNA sola operación (kv put reemplaza el documento completo).
vault_seed_kv() {
    local token
    token="$(read_root_token)"
    if [ -z "$token" ]; then
        log_error "No se encontró el root token en $VAULT_INIT_FILE."
        exit 1
    fi

    log_info "Sembrando credenciales de componentes en Vault (solo si no existen)..."
    kubectl exec -i -n "$NAMESPACE_VAULT" "$VAULT_POD" -c vault -- env VAULT_TOKEN="$token" sh -s >/dev/null <<'EOF'
set -e
i=0
until vault secrets list | grep -q '^secret/'; do
  i=$((i+1)); [ "$i" -gt 120 ] && { echo "El motor KV 'secret/' no apareció en 600s (revisa el VCO / SecretEngineMount)." >&2; exit 1; }
  sleep 5
done

# Aleatorio generado por el propio Vault (no depende de openssl en la imagen)
rand() { vault write -field=random_bytes sys/tools/random/32 format=hex; }

# seed <path> clave=valor [clave=valor ...]: escribe todas las claves juntas si el path no existe
seed() {
  p="$1"; shift
  if vault kv get "$p" >/dev/null 2>&1; then
    return 0
  fi
  for kv in "$@"; do
    [ -n "${kv#*=}" ] || { echo "Valor vacío para '${kv%%=*}' en $p" >&2; exit 1; }
  done
  vault kv put "$p" "$@" >/dev/null
}

seed secret/platform/databases/postgres    password="$(rand)"
seed secret/platform/databases/gitlab     password="$(rand)" # H-04: rol gitlab propio
seed secret/platform/databases/pgadmin    password="$(rand)" # ZT-23: rol pgadmin propio
seed secret/platform/databases/keycloak   password="$(rand)" # ZT-08: CNPG keycloak dedicado
seed secret/platform/tools/keycloak       admin-user=admin admin-password="$(rand)" # ZT-08: break-glass IdP
seed secret/platform/databases/redis      password="$(rand)"

# ensure_key <path> <key>: crea la clave con valor aleatorio SOLO si falta
# (kv patch preserva las ya presentes; cubre paths sembrados por seed()).
ensure_key() {
  p="$1"; k="$2"
  if ! vault kv get -field="$k" "$p" >/dev/null 2>&1; then
    vault kv patch "$p" "$k=$(rand)" >/dev/null
  fi
}
# PROMPT 3 (6.2): claves ACL per-client del Redis standalone — el usuario
# `default` sigue leyendo `password`; estos dos alimentan user.acl (redis-acl-es).
ensure_key secret/platform/databases/redis gitlab
ensure_key secret/platform/databases/redis redis-insight
seed secret/platform/tools/pgadmin         password="$(rand)"
seed secret/platform/tools/redis-insight   password="$(rand)"
seed secret/platform/tools/prometheus-auth   password="$(rand)"
seed secret/platform/tools/alertmanager-auth password="$(rand)"
seed secret/platform/tools/mailpit-auth      password="$(rand)"
seed secret/platform/tools/grafana         admin-user=admin admin-password="$(rand)"
seed secret/platform/tools/jenkins         jenkins-admin-user=admin jenkins-admin-password="$(rand)"
seed secret/platform/databases/sonarqube   password="$(rand)"
seed secret/platform/tools/sonarqube       monitoringPasscode="$(rand)"
seed secret/platform/databases/nexus       password="$(rand)"
seed secret/platform/tools/nexus           adminPassword="$(rand)"
# OpenSearch >= 2.12 valida la password de admin (mayúscula+minúscula+dígito+especial, >= 8):
# prefijo fijo + aleatorio para cumplir la política sin hardcodear nada.
# La clave admin-password-hash (bcrypt de esta misma password) la añade después
# vault_ensure_os_admin_hash(): aquí no se puede, htpasswd no existe en la imagen
# de Vault. ESO renderiza ese hash en internal_users.yml y el security plugin lo
# carga al inicializar el índice (allow_default_init_securityindex).
OS_ADMIN_PASS="Aa1!$(rand)"
seed secret/platform/monitoring/opensearch admin-username=admin \
  admin-password="$OS_ADMIN_PASS"
EOF
    log_success "Credenciales de componentes sembradas en Vault."
}

# Asegura admin-password-hash (bcrypt de admin-password) en el path de OpenSearch.
# Cubre el path recién sembrado y paths preexistentes de versiones anteriores del
# instalador: si la clave ya existe no toca nada (idempotente, nunca rota la pass).
# htpasswd no existe en la imagen de Vault, así que el bcrypt se genera en un pod
# efímero con httpd:alpine (imagen mínima; el pod no necesita red, solo el CLI).
vault_ensure_os_admin_hash() {
    local token pass hash
    local path="secret/platform/monitoring/opensearch"
    token="$(read_root_token)"
    if [ -z "$token" ]; then
        log_error "No se encontró el root token en $VAULT_INIT_FILE."
        exit 1
    fi

    if vault_cmd env VAULT_TOKEN="$token" vault kv get -field=admin-password-hash "$path" >/dev/null 2>&1; then
        return 0
    fi
    log_info "Generando admin-password-hash (bcrypt) para OpenSearch..."

    pass="$(vault_cmd env VAULT_TOKEN="$token" vault kv get -field=admin-password "$path")"
    if [ -z "$pass" ]; then
        log_error "admin-password no existe en $path; no se puede derivar el hash."
        exit 1
    fi

    # kubectl run --rm puede imprimir el mensaje 'pod deleted' por stdout: se
    # extrae únicamente la cadena bcrypt ($2[aby]$cost$salt+hash, 60 chars).
    local raw
    raw="$(kubectl run os-admin-hashgen --rm -i --quiet --restart=Never -n "$NAMESPACE_VAULT" \
        --image=httpd:2.4-alpine -- htpasswd -bnBC 10 "" "$pass" | tr -d '\r')"
    hash="$(printf '%s\n' "$raw" | grep -o '\$2[aby]\$[0-9]\{2\}\$[./A-Za-z0-9]\{53\}' | head -n1)"
    if [ -z "$hash" ]; then
        log_error "No se pudo generar el hash bcrypt (salida: '$raw')."
        exit 1
    fi
    vault_cmd env VAULT_TOKEN="$token" vault kv patch "$path" admin-password-hash="$hash" >/dev/null
    log_success "admin-password-hash almacenado en $path."
}

# El VCO arranca justo después del unseal y puede quedar en backoff si intentó
# autenticarse antes de la semilla: se reinicia para que reconcilie de inmediato.
restart_vault_config_operator() {
    log_info "Esperando al Vault Config Operator..."
    local timeout=600
    local elapsed=0
    until kubectl get deployment vault-config-operator -n "$NAMESPACE_VAULT" &>/dev/null; do
        if [ $elapsed -ge $timeout ]; then
            log_warning "El VCO no apareció en ${timeout}s; reconciliará al arrancar."
            return 0
        fi
        sleep 5
        elapsed=$((elapsed + 5))
    done

    kubectl rollout restart deployment vault-config-operator -n "$NAMESPACE_VAULT" >/dev/null
    kubectl rollout status deployment vault-config-operator -n "$NAMESPACE_VAULT" --timeout=300s || {
        log_warning "El VCO no completó el rollout; revísalo en ArgoCD."
        return 0
    }
    log_success "Vault Config Operator reiniciado."
}

# ============================================
# Limpieza de Traefik (retirado: el edge es el Gateway de Istio)
# ============================================
# Idempotente: en una instalación limpia no encuentra nada. Las apps config-* de temp/ no
# las gestiona el root app, así que sin esto quedarían huérfanas en el cluster.
delete_argocd_app() {
    local app=$1 cascade=${2:-true}
    kubectl get application "$app" -n "$NAMESPACE_ARGOCD" &>/dev/null || return 0
    if [ "$cascade" == "false" ]; then
        # Sin cascada: conserva los recursos que ahora pertenecen a otra Application
        kubectl patch application "$app" -n "$NAMESPACE_ARGOCD" --type=merge -p '{"metadata":{"finalizers":null}}' >/dev/null 2>&1 || true
        kubectl delete application "$app" -n "$NAMESPACE_ARGOCD" --wait=false >/dev/null 2>&1 || true
        log_info "Application $app eliminada (sin cascada)."
        return 0
    fi
    if ! kubectl delete application "$app" -n "$NAMESPACE_ARGOCD" --timeout=120s >/dev/null 2>&1; then
        kubectl patch application "$app" -n "$NAMESPACE_ARGOCD" --type=merge -p '{"metadata":{"finalizers":null}}' >/dev/null 2>&1 || true
        kubectl delete application "$app" -n "$NAMESPACE_ARGOCD" --ignore-not-found --wait=false >/dev/null 2>&1 || true
    fi
    log_info "Application $app eliminada."
}

cleanup_legacy_traefik() {
    kubectl get crd applications.argoproj.io &>/dev/null || return 0
    log_info "Limpiando restos de Traefik (si existen)..."

    # config-platform-tls: sin cascada. Sus platform-ca (Certificate + ClusterIssuers) ahora
    # los gestiona la Application cert-manager; con cascada se borrarían y la CA se re-emitiría.
    delete_argocd_app config-platform-tls false
    delete_argocd_app config-traefik
    delete_argocd_app traefik

    if namespace_exists networking; then
        kubectl delete namespace networking --wait=false >/dev/null 2>&1 || true
        log_info "Namespace networking eliminado."
    fi

    local crd
    for crd in $(kubectl get crd -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' 2>/dev/null | grep -E 'traefik\.(io|containo\.us)$' || true); do
        kubectl delete crd "$crd" --ignore-not-found --wait=false >/dev/null 2>&1 || true
        log_info "CRD $crd eliminado."
    done
    local kind item
    for kind in clusterrole clusterrolebinding ingressclass; do
        for item in $(kubectl get "$kind" -o name 2>/dev/null | grep -i traefik || true); do
            kubectl delete "$item" --ignore-not-found >/dev/null 2>&1 || true
        done
    done
    log_success "Restos de Traefik eliminados."
}

# Llamar a la validación al inicio del script (justo después de las configuraciones iniciales)
validate_tools

# ============================================
# Inicio del script
# ============================================
echo ""
echo "========================================="
echo "  🚀 PLATAFORM BOOTSTRAP"
echo "========================================="
echo ""

# Verificar que kubectl está disponible
if ! command -v kubectl &> /dev/null; then
    log_error "kubectl no está instalado o no está en el PATH."
    exit 1
fi

# Verificar que helm está disponible
if ! command -v helm &> /dev/null; then
    log_error "helm no está instalado o no está en el PATH."
    exit 1
fi

# Verificar que los archivos necesarios existen
if [ ! -d "$FOUNDATION_PATH" ]; then
    log_error "No se encontró el directorio de Foundation: $FOUNDATION_PATH"
    exit 1
fi

if [ ! -f "$CILIUM_VALUES" ]; then
    log_error "No se encontró el archivo de valores para Cilium: $CILIUM_VALUES"
    exit 1
fi

# Chequeo de values de Longhorn desactivado junto con su instalación.
#if [ ! -f "$LONGHORN_VALUES" ]; then
#    log_error "No se encontró el archivo de valores para Longhorn: $LONGHORN_VALUES"
#    exit 1
#fi

if [ ! -f "$METRICS_SERVER_VALUES" ]; then
    log_error "No se encontró el archivo de valores para metrics-server: $METRICS_SERVER_VALUES"
    exit 1
fi

if [ ! -f "$ARGOCD_VALUES" ]; then
    log_error "No se encontró el archivo de valores para ArgoCD: $ARGOCD_VALUES"
    exit 1
fi

for netpol in "$ARGOCD_NETPOL"; do
    if [ ! -f "$netpol" ]; then
        log_error "No se encontró la política de red: $netpol"
        exit 1
    fi
done

# ============================================
# Fase 0: Cilium (CNI) — Helm directo, antes de Foundation (sus CNP necesitan los CRDs)
# ============================================
log_info "=== FASE 0: Instalando Cilium (CNI) ==="

# No se adopta un Cilium ajeno (p. ej. minikube --cni=cilium): chocaría con el release Helm.
if kubectl -n kube-system get daemonset cilium &>/dev/null && ! helm status cilium -n kube-system &>/dev/null; then
    log_error "Hay un Cilium en kube-system que no instaló este script (p. ej. addon de minikube)."
    log_info "Recrea el cluster sin CNI (minikube start --cni=false) para que bootstrap.sh lo instale con $CILIUM_VALUES."
    exit 1
fi

# Si el release ya está deployed, omitir repo+upgrade: --wait re-verifica
# todos los pods (~5 min). Un release failed/pending SÍ reintenta.
if helm status cilium -n kube-system 2>/dev/null | grep -q '^STATUS: deployed'; then
    log_info "Cilium ya está instalado (release deployed); omitiendo install."
else
    if ! helm repo list 2>/dev/null | grep -q '^cilium[[:space:]]'; then
        log_info "Agregando repositorio cilium..."
        helm repo add cilium https://helm.cilium.io
        helm repo update cilium  # acotado: un update global arrastra repos ajenos (ej. hashicorp 404)
    fi

    log_info "Ejecutando: helm upgrade --install cilium cilium/cilium --version $CILIUM_VERSION --namespace kube-system -f $CILIUM_VALUES --wait"
    helm upgrade --install cilium cilium/cilium \
        --version "$CILIUM_VERSION" \
        --namespace kube-system \
        -f "$CILIUM_VALUES" \
        --wait --timeout 10m
fi

for _ in $(seq 1 60); do
    kubectl get crd ciliumnetworkpolicies.cilium.io &>/dev/null && break
    sleep 2
done
if ! kubectl get crd ciliumnetworkpolicies.cilium.io &>/dev/null; then
    log_error "Cilium instalado pero falta el CRD ciliumnetworkpolicies.cilium.io."
    exit 1
fi
kubectl wait --for=condition=Ready node --all --timeout=300s
log_success "Cilium instalado correctamente."

# ============================================
# Fase 1: StorageClass por defecto — Longhorn desactivado: iscsid
# del nodo minikube se cae (crash 255, "Can not bind IPC socket"
# vs iscsid.socket de systemd) y los volúmenes nunca hacen attach.
# Los PVCs usan el provisioner del distro (en minikube el addon
# storage-provisioner crea la SC `standard`, hostpath).
# ============================================
log_info "=== FASE 1: Asegurando StorageClass por defecto ==="
default_sc="$(kubectl get sc 2>/dev/null | awk '/\(default\)/ {print $1}' | grep -v '^longhorn' | head -1 || true)"
if [ -n "$default_sc" ]; then
    log_info "StorageClass por defecto: $default_sc"
else
    # Ningún SC útil como default: marcar el primero no-longhorn o,
    # si no hay ninguno, crear `standard` (minikube-hostpath) como
    # hace el addon storage-provisioner de minikube.
    default_sc="$(kubectl get sc -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' 2>/dev/null | grep -v '^longhorn' | head -1 || true)"
    if [ -n "$default_sc" ]; then
        kubectl annotate sc "$default_sc" storageclass.kubernetes.io/is-default-class=true --overwrite >/dev/null 2>&1 || true
        log_info "Marcado como default: $default_sc"
    elif kubectl apply -f - >/dev/null 2>&1 <<'SC'
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: standard
  annotations:
    storageclass.kubernetes.io/is-default-class: "true"
provisioner: k8s.io/minikube-hostpath
reclaimPolicy: Delete
volumeBindingMode: Immediate
SC
    then
        log_info "StorageClass 'standard' creado como default (minikube-hostpath)."
    else
        log_error "No hay StorageClass utilizable; los PVCs quedarán Pending."
        exit 1
    fi
fi

: <<'LONGHORN_DISABLED'
log_info "=== FASE 1: Instalando Longhorn (storage provisioner) ==="

# Si el release ya está deployed, omitir unmark+repo+upgrade: --wait
# re-verifica todos los pods (~5 min). Un release failed/pending reintenta.
if helm status longhorn -n longhorn-system 2>/dev/null | grep -q '^STATUS: deployed'; then
    log_info "Longhorn ya está instalado (release deployed); omitiendo install."
else
    # Un solo default: si otro SC (p. ej. `standard` de minikube) lleva la
    # marca is-default-class se le quita antes de instalar — dos defaults
    # hacen ambigua la resolución de los PVC. (Se detecta por la etiqueta
    # "(default)" que imprime kubectl get sc.) Longhorn queda como default
    # vía persistence.defaultClass en sus values.
    existing_default_sc="$(kubectl get sc 2>/dev/null | awk '/\(default\)/ {print $1}' | grep -v '^longhorn' || true)"
    if [ -n "$existing_default_sc" ]; then
        log_warning "StorageClasses default ajenos a Longhorn: $(echo "$existing_default_sc" | tr '\n' ' '). Se les quita la marca."
        for sc in $existing_default_sc; do
            kubectl annotate sc "$sc" storageclass.kubernetes.io/is-default-class- storageclass.beta.kubernetes.io/is-default-class- >/dev/null 2>&1 || true
        done
    fi

    if ! helm repo list 2>/dev/null | grep -q '^longhorn[[:space:]]'; then
        log_info "Agregando repositorio longhorn..."
        helm repo add longhorn https://charts.longhorn.io
        helm repo update longhorn
    fi

    # Prerequisito de nodo: iscsid activo (open-iscsi). Sin él el
    # preUpgradeChecker del chart aborta el upgrade con error legible.
    log_info "Ejecutando: helm upgrade --install longhorn longhorn/longhorn --version $LONGHORN_VERSION --namespace longhorn-system --create-namespace -f $LONGHORN_VALUES --wait"
    if helm upgrade --install longhorn longhorn/longhorn \
        --version "$LONGHORN_VERSION" \
        --namespace longhorn-system \
        --create-namespace \
        -f "$LONGHORN_VALUES" \
        --wait --timeout 10m; then
        log_success "Longhorn instalado correctamente."
    else
        # Fallo tolerado: el prerequisito de nodo (open-iscsi/nfs, README §2)
        # ausente u otro error no debe detener el bootstrap. Se restaura un
        # StorageClass default utilizable y se continúa con el provisioner
        # del distro.
        log_warning "Longhorn no se instaló (revisa prerequisitos de nodo: open-iscsi + nfs, README §2)."
        log_warning "Se continúa con el storage provisioner por defecto del cluster."
        fallback_sc="$(echo "$existing_default_sc" | head -1)"
        if [ -z "$fallback_sc" ]; then
            fallback_sc="$(kubectl get sc -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' 2>/dev/null | grep -v '^longhorn' | head -1 || true)"
        fi
        if [ -n "$fallback_sc" ]; then
            kubectl annotate sc "$fallback_sc" storageclass.kubernetes.io/is-default-class=true --overwrite >/dev/null 2>&1 || true
            log_info "StorageClass por defecto restaurado: $fallback_sc"
        else
            # Sin Longhorn ni provisioner del distro: ningún PVC resolvería —
            # no tiene sentido continuar el bootstrap.
            log_error "Longhorn falló y el cluster no tiene otro storage provisioner."
            log_error "Instala el prerequisito de nodo (open-iscsi + nfs, README §2) o un provisioner antes de reintentar."
            exit 1
        fi
    fi
fi
LONGHORN_DISABLED

# ============================================
# Fase 2: metrics-server — Helm directo, antes de Foundation.
# Expone v1beta1.metrics.k8s.io (kubectl top, HPA futuros).
# ============================================
log_info "=== FASE 2: Instalando metrics-server ==="

# Si el release ya está deployed, omitir repo+upgrade (--wait re-verifica
# el Deployment ~5 min). Un release nuestro failed/pending SÍ reintenta:
# si solo se chequeara el APIService, un install previo fallido dejaría
# v1beta1.metrics.k8s.io registrado y se confundiría con addon del distro.
if helm status metrics-server -n kube-system 2>/dev/null | grep -q '^STATUS: deployed'; then
    log_info "metrics-server ya está instalado (release deployed); omitiendo install."
elif kubectl get apiservice v1beta1.metrics.k8s.io &>/dev/null \
    && ! helm status metrics-server -n kube-system &>/dev/null; then
    log_warning "Ya existe v1beta1.metrics.k8s.io (metrics-server del distro). Se omite la instalación Helm."
else
    if ! helm repo list 2>/dev/null | grep -q '^metrics-server[[:space:]]'; then
        log_info "Agregando repositorio metrics-server..."
        helm repo add metrics-server https://kubernetes-sigs.github.io/metrics-server/
        helm repo update metrics-server
    fi

    log_info "Ejecutando: helm upgrade --install metrics-server metrics-server/metrics-server --version $METRICS_SERVER_VERSION --namespace kube-system -f $METRICS_SERVER_VALUES --wait"
    helm upgrade --install metrics-server metrics-server/metrics-server \
        --version "$METRICS_SERVER_VERSION" \
        --namespace kube-system \
        -f "$METRICS_SERVER_VALUES" \
        --wait --timeout 5m
fi

# El APIService tarda unos segundos en pasar a Available tras el deploy.
for _ in $(seq 1 30); do
    kubectl get apiservice v1beta1.metrics.k8s.io -o jsonpath='{.status.conditions[?(@.type=="Available")].status}' 2>/dev/null | grep -q True && break
    sleep 2
done
if kubectl get apiservice v1beta1.metrics.k8s.io -o jsonpath='{.status.conditions[?(@.type=="Available")].status}' 2>/dev/null | grep -q True; then
    log_success "metrics-server disponible (kubectl top funcional)."
else
    log_warning "v1beta1.metrics.k8s.io aún no está Available; kubectl top tardará en responder."
fi

# ============================================
# Fase 3: Foundation (Kustomize)
# ============================================
log_info "=== FASE 3: Aplicando Foundation (Namespaces, NetworkPolicies, StorageClass, etc.) ==="
kubectl apply -k "$FOUNDATION_PATH"
log_success "Foundation aplicada correctamente."

# Políticas de red de arranque de ArgoCD antes de instalarlo (arranca ya sellado).
# Las de Redis las gestiona ArgoCD con el componente data-services/redis (wave 07).
log_info "Aplicando políticas de red de arranque de ArgoCD..."
kubectl apply -f "$ARGOCD_NETPOL"
log_success "Políticas de red de arranque aplicadas."

# ============================================
# Fase 4: ArgoCD
# ============================================
log_info "=== FASE 4: Instalando ArgoCD ==="

# Si el release ya está deployed, omitir repo+upgrade: además de los ~5 min
# de --wait, cada upgrade recrea el helm hook argocd-redis-secret-init, que
# compite por quota con los pods ya desplegados. Un release failed/pending
# SÍ reintenta (camino de recuperación).
if helm status argocd -n "$NAMESPACE_ARGOCD" 2>/dev/null | grep -q '^STATUS: deployed'; then
    log_info "ArgoCD ya está instalado (release deployed); omitiendo install."
else
    # Agregar repositorio de ArgoCD si no está presente
    if ! helm repo list | grep -q "argo"; then
        log_info "Agregando repositorio argo..."
        helm repo add argo https://argoproj.github.io/argo-helm
        helm repo update argo
    fi

    # Asegurar que el namespace argocd existe
    if ! namespace_exists "$NAMESPACE_ARGOCD"; then
        log_info "Creando namespace $NAMESPACE_ARGOCD..."
        kubectl create namespace "$NAMESPACE_ARGOCD"
    fi

    log_info "Ejecutando: helm upgrade --install argocd argo/argo-cd --namespace $NAMESPACE_ARGOCD -f $ARGOCD_VALUES --wait"
    helm upgrade --install argocd argo/argo-cd \
        --namespace "$NAMESPACE_ARGOCD" \
        -f "$ARGOCD_VALUES" \
        --wait --timeout 10m --debug
fi

log_success "ArgoCD instalado correctamente."

# Esperar a que el pod de ArgoCD esté listo
log_info "Esperando a que el servidor de ArgoCD esté listo..."
kubectl wait --for=condition=ready --timeout=180s -n "$NAMESPACE_ARGOCD" pod -l app.kubernetes.io/name=argocd-server 2>/dev/null || {
    log_warning "No se pudo verificar el pod de ArgoCD, pero la instalación debería estar funcionando."
}

# ============================================
# Fase 5: Plataforma GitOps + Vault
# ============================================
log_info "=== FASE 5: Aplicando App of Apps e inicializando Vault ==="

cleanup_legacy_traefik

kubectl apply -f "$ROOT_APP"
log_success "App of Apps aplicada. ArgoCD desplegará los componentes por waves."

wait_for_vault_pod

if vault_is_initialized; then
    log_info "Vault ya estaba inicializado; se usarán las claves de $VAULT_INIT_FILE."
    if [ ! -f "$VAULT_INIT_FILE" ]; then
        log_error "Vault está inicializado pero no existe $VAULT_INIT_FILE. Sin las claves no es posible desellarlo."
        exit 1
    fi
else
    vault_init
fi

vault_unseal
vault_seed_auth
restart_vault_config_operator
vault_seed_kv
vault_ensure_os_admin_hash

# ============================================
# Finalización
# ============================================
echo ""
echo "========================================="
log_success "🚀 BOOTSTRAP COMPLETADO EXITOSAMENTE"
echo "========================================="
echo ""

# Obtener la contraseña inicial de ArgoCD
log_info "Obteniendo la contraseña inicial de ArgoCD..."
ARGOCD_PASSWORD=$(kubectl get secret argocd-initial-admin-secret -n "$NAMESPACE_ARGOCD" -o jsonpath="{.data.password}" 2>/dev/null | base64 -d)

if [ -n "$ARGOCD_PASSWORD" ]; then
    echo ""
    echo "🔐 CREDENCIALES DE ARGOCD:"
    echo "   Usuario: admin"
    echo "   Contraseña: $ARGOCD_PASSWORD"
    echo ""
else
    log_warning "No se pudo obtener la contraseña de ArgoCD. Puedes recuperarla con:"
    echo "   kubectl get secret argocd-initial-admin-secret -n $NAMESPACE_ARGOCD -o jsonpath=\"{.data.password}\" | base64 -d"
fi

echo ""
echo "🌐 ACCESO A ARGOCD:"
echo "   kubectl port-forward -n $NAMESPACE_ARGOCD svc/argocd-server 8080:80"
echo "   Luego abre http://localhost:8080"
echo ""
echo "🔑 VAULT:"
echo "   Unseal keys y root token guardados en: $VAULT_INIT_FILE"
echo "   Haz un resguardo de ese archivo fuera del proyecto (está excluido de Git)."
echo "   Si Vault se reinicia y queda sellado, vuelve a ejecutar este script: es idempotente."
echo ""

log_success "¡Listo! La plataforma base está funcionando y ArgoCD está listo para gestionar el resto de la infraestructura."