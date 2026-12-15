[![Tempo](https://img.shields.io/badge/Tempo-3.1.1-blue)](https://grafana.com/oss/tempo/)
[![Helm Chart](https://img.shields.io/badge/Helm%20Chart-3.2.1-orange)](https://github.com/grafana-community/helm-charts/tree/main/charts/tempo)
[![Kubernetes](https://img.shields.io/badge/Kubernetes-1.35.1+-326CE5)](https://kubernetes.io/)

# Grafana Tempo - Plataforma de Trazabilidad Distribuida

## Tabla de Contenidos

- [1. Introducción](#1-introducción)
- [2. Documentación](#2-documentación)
- [3. Requisitos Previos](#3-requisitos-previos)
- [4. Despliegue](#4-despliegue)
- [5. Detalles de Implementación](#5-detalles-de-implementación)
- [6. Acceso](#6-acceso)
- [7. Guía de Operaciones Kubernetes](#7-guía-de-operaciones-kubernetes)
- [8. Desinstalación completa](#8-desinstalación-completa)

---

## 1. Introducción

Grafana Tempo es el backend de trazas distribuidas de la plataforma. Reemplaza a Jaeger (decisión 30-11-2026) por tres motivos:

- **Sin índice pesado:** guarda las trazas en disco local (PVC); no depende de Elasticsearch, que queda reservado para logs.
- **Integración con Grafana:** se consulta desde Grafana (Explore) como datasource, sin UI adicional ni HTTPRoute.
- **Métricas derivadas:** el metrics-generator produce métricas RED y service graph a partir de las trazas y las envía a Prometheus.

Se despliega en **modo monolítico** (un único StatefulSet) con el chart `grafana-community/tempo` 3.2.1 (Tempo 3.1.1).

## 2. Documentación

- [Grafana Tempo](https://grafana.com/docs/tempo/latest/)
- [Chart grafana-community/tempo](https://artifacthub.io/packages/helm/grafana-community/tempo)
- [values.yaml del chart](https://github.com/grafana-community/helm-charts/blob/main/charts/tempo/values.yaml)
- [Notas de la versión 3.0](https://grafana.com/docs/tempo/latest/release-notes/v3-0/)

## 3. Requisitos Previos

- Namespace `monitoring` creado por Foundation (con ResourceQuota, LimitRange y `default-deny-all`).
- `prometheus-stack` desplegado con `enableRemoteWriteReceiver: true` (para el metrics-generator).
- el Gateway de Istio con `tracing.otlp` apuntando a Tempo.
- Allowlist FQDN de Argo CD con `grafana-community.github.io` (`bootstrap/04-argocd/argocd-network-policy.yaml`).
- No requiere Vault ni ExternalSecrets: no hay credenciales.

## 4. Despliegue

Argo CD gestiona dos Applications:

| Application | Wave | Path |
|---|---|---|
| `tempo` | 14 | `k8s/platform/components/monitoring/tempo` |
| `config-tempo` | 114 | `k8s/platform/config/tempo` |

Verificación:

```bash
kubectl get pods,svc,pvc -n monitoring -l app.kubernetes.io/instance=tempo
kubectl get ciliumnetworkpolicy tempo-zero-trust -n monitoring
kubectl get servicemonitor tempo-metrics -n monitoring
kubectl get configmap tempo-grafana-datasource -n monitoring
```

## 5. Detalles de Implementación

### 5.1 Estructura

| Archivo | Contenido |
|---|---|
| `components/monitoring/tempo/kustomization.yaml` | Chart `tempo` 3.2.1, repo `https://grafana-community.github.io/helm-charts`, `releaseName: tempo`. |
| `components/monitoring/tempo/tempo-values.yaml` | Retención, PVC, resources, metrics-generator. |
| `components/monitoring/tempo/tempo-network-policy.yaml` | CNP `tempo-zero-trust` (probes del host; deny-all). |
| `config/tempo/tempo-network-policy.yaml` | CNP `tempo-config-zero-trust` (OTLP el Gateway de Istio, datasource Grafana, scrape Prometheus, remote-write). |
| `config/tempo/tempo-service-monitor.yaml` | ServiceMonitor `tempo-metrics`. |
| `config/tempo/tempo-grafana-datasource.yaml` | ConfigMap con el datasource de Grafana. |
| `config/traefik/traefik-to-tempo.yaml` | Egress del Gateway de Istio hacia Tempo:4318. |

### 5.2 Retención y almacenamiento

```yaml
tempo:
  retention: 240h        # 10 días
persistence:
  enabled: true
  size: 10Gi
```

Desde el chart 3.2.0 `tempo.retention` se aplica a `backend_worker.compaction.block_retention`. El default del chart es `24h`, por eso se define explícitamente.

### 5.3 Metrics-generator

```yaml
tempo:
  metricsGenerator:
    enabled: true
    remoteWriteUrl: "http://prometheus-kube-prometheus-prometheus.monitoring.svc.cluster.local:9090/api/v1/write"
    storage:
      path: /var/tempo/metrics
  overrides:
    defaults:
      metrics_generator:
        processors: [service-graphs, span-metrics]
```

Tempo 3.x no soporta el processor `local-blocks`. Prometheus necesita `prometheus.prometheusSpec.enableRemoteWriteReceiver: true`.

### 5.4 Receptores y puertos

| Puerto | Uso |
|---|---|
| 4317 | OTLP gRPC |
| 4318 | OTLP HTTP (usado por el Gateway de Istio) |
| 3200 | API HTTP y métricas (`tempo-prom-metrics`) |

El chart también expone por defecto los receptores jaeger/zipkin; no se usan.

### 5.5 Zero-trust

| Dónde | Regla |
|---|---|
| `components/.../tempo-network-policy.yaml` | Ingress `host`→3200 (probes del kubelet); deny-all del resto. |
| `config/tempo/tempo-network-policy.yaml` | Ingress 4317/4318 desdel Gateway de Istio; ingress 3200 desde Grafana y Prometheus; egress a Prometheus:9090. |
| `config/traefik/traefik-to-tempo.yaml` | Egress del Gateway de Istio a Tempo:4318. |
| `config/prometheus-stack/prometheus-scrape-network-policy.yaml` | Egress de Prometheus a Tempo:3200. |

DNS lo concede la CCNP `dns-allowlist-clusterwide`.

### 5.6 Recursos

```yaml
resources:
  requests: { cpu: 100m, memory: 256Mi }
  limits:   { cpu: 300m, memory: 768Mi }
```

### 5.7 Datasource de Grafana

El ConfigMap `tempo-grafana-datasource` (label `grafana_datasource: "1"`) es descubierto por el sidecar de Grafana. Apunta a `http://tempo.monitoring.svc.cluster.local:3200` y usa el datasource `prometheus` para el service map.

## 6. Acceso

Tempo no tiene UI propia ni HTTPRoute. Las trazas se consultan en Grafana: **Explore → datasource Tempo** (búsqueda por trace ID o TraceQL).

Acceso directo a la API para depuración:

```bash
kubectl port-forward -n monitoring svc/tempo 3200:3200
# http://localhost:3200/ready
```

## 7. Guía de Operaciones Kubernetes

```bash
# Estado
kubectl get pods,svc,pvc -n monitoring -l app.kubernetes.io/instance=tempo

# Logs
kubectl logs -n monitoring -l app.kubernetes.io/name=tempo -f

# Reinicio
kubectl rollout restart statefulset/tempo -n monitoring
```

### Troubleshooting

- **Argo no descarga el chart:** falta `grafana-community.github.io` en la allowlist de `argocd-network-policy.yaml` (hay que reaplicar esa política, no es una app de Argo).
- **Sin trazas desdel Gateway de Istio:** comprobar `traefik-to-tempo` y la regla de ingress OTLP de `tempo-config-zero-trust` (config/tempo).
- **Remote write falla:** comprobar `enableRemoteWriteReceiver` en Prometheus y que haya regla de ingress hacia Prometheus:9090.
- **Pod rechazado por la quota:** revisar `monitoring-quota` y que `resources` esté definido.
- **Target de Prometheus ausente:** el ServiceMonitor debe tener `release: prometheus` y el puerto `tempo-prom-metrics`.

## 8. Desinstalación completa

Se gestiona desde Argo CD (borrar las Applications `tempo` y `config-tempo`) o con `bootstrap-uninstall.sh`. El PVC con las trazas se elimina con el namespace o manualmente:

```bash
kubectl delete pvc -n monitoring -l app.kubernetes.io/instance=tempo
```

---

**Proyecto: microservices-platform | Entorno: Kubernetes (Minikube) con Grafana Tempo**
