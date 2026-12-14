# Runbook: unseal de Vault y accesos break-glass

## 1. Vault sellado tras reiniciar el nodo o el pod

Vault arranca **sellado** después de cualquier reinicio (no hay auto-unseal). Mientras esté sellado, External Secrets y el Vault Config Operator no pueden leer ni escribir secretos: los `ExternalSecret` quedan `SecretSyncedError` y los pods nuevos que dependen de un Secret no arrancan.

Material necesario: `k8s/.secrets/vault-init.json` (lo crea `bootstrap.sh`; 5 claves, umbral 3; fuera de Git). Guarda una copia fuera del proyecto.

### Opción A — re-ejecutar el bootstrap (idempotente)

```bash
./k8s/bootstrap.sh
```

Detecta Vault inicializado, lo desella con `vault_unseal` y no rota credenciales existentes.

### Opción B — manual

```bash
kubectl exec -n secrets-manager vault-0 -c vault -- vault status
# Sealed: true  →  repetir 3 veces con 3 claves distintas de vault-init.json (unseal_keys_b64)
kubectl exec -n secrets-manager vault-0 -c vault -- vault operator unseal <CLAVE>
```

### Verificación

```bash
kubectl exec -n secrets-manager vault-0 -c vault -- vault status        # Sealed: false
kubectl get externalsecret -A                                           # todos Ready=True
```

Si algún `ExternalSecret` sigue en error pasados unos minutos, se reintenta solo (`refreshInterval: 15m`); para forzarlo: `kubectl annotate externalsecret <nombre> -n <ns> force-sync=$(date +%s) --overwrite`.

## 2. Argo CD: cuenta `admin` y contraseña inicial

El acceso es la cuenta built-in `admin` (actúa siempre como `role:admin`; no se puede restringir por `policy.csv`). La contraseña inicial la genera el chart en `argocd-initial-admin-secret`:

```bash
kubectl get secret argocd-initial-admin-secret -n argocd -o jsonpath='{.data.password}' | base64 -d
```

### Cambiar la contraseña de `admin`

```bash
argocd login argocd.dev.lab --username admin --password <actual> --insecure
argocd account update-password --current-password <actual> --new-password <nueva>
```

Tras cambiarla se puede borrar `argocd-initial-admin-secret`: solo guarda la contraseña inicial, no controla si `admin` está activo.

### Opcional — deshabilitar `admin` (hardening, sin reinstalar)

Si se crea otra cuenta nominal con `role:admin` (o SSO vía Dex), `admin` puede deshabilitarse en caliente — `argocd-server` recarga `argocd-cm` sin reinicio. Orden: crear la cuenta y fijar su clave **antes** de deshabilitar `admin`.

```yaml
# argocd-cm (o configs.cm en argocd-values.yaml)
data:
  admin.enabled: "false"
  accounts.<usuario>: login
```

```yaml
# argocd-rbac-cm (o configs.rbac en argocd-values.yaml)
data:
  policy.csv: |
    g, <usuario>, role:admin
```

Contraseña de la cuenta nueva — por CLI (requiere sesión activa):

```bash
argocd account update-password --account <usuario> --new-password <nueva>
```

O directa en el secreto, sin sesión (`password` = bcrypt, junto a `passwordMtime` RFC3339):

```bash
kubectl patch secret argocd-secret -n argocd --type merge \
  -p '{"stringData":{"accounts.<usuario>.password":"<hash-bcrypt>","accounts.<usuario>.passwordMtime":"<RFC3339>"}}'
```

Para reactivar `admin` en emergencia basta acceso al cluster:

```bash
kubectl patch configmap argocd-cm -n argocd --type merge -p '{"data":{"admin.enabled":"true"}}'
```

## 3. Credenciales de las UIs del edge

Cada UI lleva un nginx basic-auth como sidecar dentro de su propio pod y una credencial independiente (usuario `admin`). Una credencial no da acceso a las demás UIs:

- **Prometheus**: `kubectl get secret prometheus-auth-secrets -n monitoring -o jsonpath='{.data.password}' | base64 -d`
- **Alertmanager**: `kubectl get secret alertmanager-auth-secrets -n monitoring -o jsonpath='{.data.password}' | base64 -d`
- **Mailpit**: `kubectl get secret mailpit-auth-secrets -n notifications -o jsonpath='{.data.password}' | base64 -d`
- **Redis Insight**: `kubectl get secret redis-insight-secrets -n data-services -o jsonpath='{.data.password}' | base64 -d`
- **Kiali** (token efímero): `kubectl -n monitoring create token kiali-ui-user --duration=8h`

Los sidecars, ConfigMaps nginx, ExternalSecrets y Services `*-auth` viven en `components/` junto a cada componente; en `config/` solo quedan HTTPRoute y CiliumNetworkPolicies.
