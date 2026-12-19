**TASK EXECUTION PLAN**

# Plan de Trabajo por Tareas

> Certificación de cobertura 100% · Plataforma microservices-platform
> Base: PROMPT-3, evaluación de brechas e informe de soluciones
> Estructura: 8 fases · 45 tareas · 12 compuertas · 42 evidencias
> Garantía: 6 matrices de trazabilidad · doble prueba por hallazgo
> Plan de trabajo · Uso interno · 17 de diciembre de 2026

## Índice

- [1. Resumen ejecutivo](#1-resumen-ejecutivo)
- [2. Modelo de garantía de cobertura](#2-modelo-de-garantía-de-cobertura)
  - [2.1 Las fuentes de requisitos (cerradas y numeradas)](#21-las-fuentes-de-requisitos-cerradas-y-numeradas)
  - [2.2 Reglas de cierre (cómo se garantiza que no queda nada suelto)](#22-reglas-de-cierre-cómo-se-garantiza-que-no-queda-nada-suelto)
  - [2.3 Qué significa «100% de cumplimiento» en este plan](#23-qué-significa-100-de-cumplimiento-en-este-plan)
- [3. Convenciones del plan](#3-convenciones-del-plan)
  - [3.1 Identificadores](#31-identificadores)
  - [3.2 Anatomía de la ficha de tarea](#32-anatomía-de-la-ficha-de-tarea)
  - [3.3 Commits, PRs y registro de evidencias](#33-commits-prs-y-registro-de-evidencias)
- [4. Fase 0 — Pre-flight y línea base (no cambia nada en Git)](#4-fase-0--pre-flight-y-línea-base-no-cambia-nada-en-git)
- [5. Fase 1 — Habilitar el dataplane sidecar (Git)](#5-fase-1--habilitar-el-dataplane-sidecar-git)
- [6. Fase 2 — Canary en notifications y compuertas C-1..C-4](#6-fase-2--canary-en-notifications-y-compuertas-c-1c-4)
- [7. Fase 3 — Flip por lotes L2-L7 y reinicio de workloads](#7-fase-3--flip-por-lotes-l2-l7-y-reinicio-de-workloads)
  - [7.1 Procedimiento estándar de lote (P-L)](#71-procedimiento-estándar-de-lote-p-l)
  - [7.2 Lotes L2-L7](#72-lotes-l2-l7)
  - [7.3 Jobs, webhooks y censo final](#73-jobs-webhooks-y-censo-final)
- [8. Fase 4 — Cierre del peaje (Git, segundo commit)](#8-fase-4--cierre-del-peaje-git-segundo-commit)
- [9. Fase 5 — Endurecimiento de políticas (Git)](#9-fase-5--endurecimiento-de-políticas-git)
- [10. Fase 6 — Endurecimiento de credenciales y auditoría (Git)](#10-fase-6--endurecimiento-de-credenciales-y-auditoría-git)
- [11. Fase 7 — Verificación integral, gobernanza y cierre](#11-fase-7--verificación-integral-gobernanza-y-cierre)
- [12. Control transversal de invariantes (I-01..I-10)](#12-control-transversal-de-invariantes-i-01i-10)
- [13. Restricciones del prompt: mecanismo de cumplimiento](#13-restricciones-del-prompt-mecanismo-de-cumplimiento)
- [14. Riesgos y plan de rollback](#14-riesgos-y-plan-de-rollback)
  - [14.1 Riesgos del flip y su mitigación](#141-riesgos-del-flip-y-su-mitigación)
  - [14.2 R-01: procedimiento de rollback total](#142-r-01-procedimiento-de-rollback-total)
- [15. Matrices de trazabilidad y cobertura total (M1-M6)](#15-matrices-de-trazabilidad-y-cobertura-total-m1-m6)
  - [15.1 M1 — Puntos del PROMPT-3 → tareas](#151-m1--puntos-del-prompt-3--tareas)
  - [15.2 M2 — Hallazgos H-01..H-13 → tareas y prueba de cierre](#152-m2--hallazgos-h-01h-13--tareas-y-prueba-de-cierre)
  - [15.3 M3 — Artefactos del Anexo A del informe de soluciones → tareas](#153-m3--artefactos-del-anexo-a-del-informe-de-soluciones--tareas)
  - [15.4 M4 — Criterios de aceptación del prompt → verificación](#154-m4--criterios-de-aceptación-del-prompt--verificación)
  - [15.5 M5 — Entregables del prompt → tareas](#155-m5--entregables-del-prompt--tareas)
  - [15.6 M6 — Verificaciones de runtime pendientes (Anexo B de la evaluación) → cierre](#156-m6--verificaciones-de-runtime-pendientes-anexo-b-de-la-evaluación--cierre)
- [16. Definition of Done: certificación del 100%](#16-definition-of-done-certificación-del-100)
- [Anexo A. Registro maestro de evidencias (E-01..E-42)](#anexo-a-registro-maestro-de-evidencias-e-01e-42)
- [Anexo B. Camino crítico y orden de dependencias](#anexo-b-camino-crítico-y-orden-de-dependencias)

## 1. Resumen ejecutivo

Este documento traduce el PROMPT-3 de remediación integral y sus dos documentos de soporte —la evaluación quirúrgica de brechas y el informe de soluciones y plan de remediación— en un plan de trabajo basado en tareas, ejecutable y verificable, cuyo objetivo es certificar el 100% del cumplimiento de los objetivos sin puntos sueltos. No introduce decisiones nuevas: hereda íntegramente la decisión arquitectónica del PROMPT-3 (opción C: flip completo del dataplane de ambient a sidecar en los 11 namespaces enrolados, redirección vía istio-cni) y la descompone en unidades de trabajo con responsabilidad única, predecesoras explícitas, verificación de runtime y evidencia obligatoria.

La garantía de cobertura descansa en cuatro mecanismos que se aplican en cascada. Primero, la descomposición total: cada punto de cada fuente de requisitos —las fases 0 a 7 del prompt con todos sus subpuntos, los diez invariantes, las restricciones, los criterios de aceptación, el rollback y los entregables, más los 13 hallazgos, el anexo de verificaciones de runtime y el inventario de artefactos de los documentos— se descompone en tareas identificadas (T-0.1 a T-7.3). Segundo, la trazabilidad bidireccional: seis matrices (M1 a M6) censan cada fuente punto por punto y demuestran que todo punto tiene al menos una tarea y que toda tarea cierra al menos un punto. Tercero, las compuertas bloqueantes: ninguna fase avanza hasta que la anterior deja flujos positivos funcionando y pruebas negativas denegando. Cuarto, la doble prueba por hallazgo: los 13 hallazgos se cierran con prueba positiva (el flujo legítimo funciona) y prueba negativa (el origen no autorizado no alcanza el puerto), que es el criterio de aceptación del plan de soluciones.

El plan queda estructurado en 8 fases, 45 tareas, 12 compuertas (8 de fin de fase GF-0 a GF-7 y 4 del canary C-1 a C-4), 42 evidencias registradas (E-01 a E-42) y 6 matrices de trazabilidad. Toda tarea declara su fuente, sus predecesoras, su acción quirúrgica a nivel de fichero y campo, su verificación de runtime con el comando exacto, su evidencia asociada, los invariantes que custodia y su disparador de rollback. Los comandos de reinicio y borrado de pods son del plano de ejecución; todo cambio duradero vive en Git (invariante I-07).

**Tabla 1. Cifras del plan y mecanismo de garantía**

| **Dimensión** | **Valor** | **Mecanismo de garantía** |
| --- | --- | --- |
| Fases / tareas | 8 fases · 45 tareas | Cada tarea cierra puntos citados de las fuentes (matrices M1-M3, M6) |
| Compuertas | 12 (GF-0..GF-7 + C-1..C-4) | Bloqueantes: no se avanza con compuerta fallida; rollback por lote |
| Hallazgos | 13 (H-01..H-13) | Doble prueba positiva + negativa (M2); matriz de aceptación T-7.1 |
| Invariantes | 10 (I-01..I-10) | Impuestos por diseño, verificados en runtime y automatizados en CI (§12) |
| Evidencias | 42 (E-01..E-42) | Registro maestro (Anexo A) adjunto al PR de cada fase (I-07) |
| Artefactos Git | 9 modificar · 5 crear · 21 eliminar | Censo completo del Anexo A del informe de soluciones (M3) |
| Matrices de trazabilidad | 6 (M1-M6) | Censo exhaustivo, no muestra: todo punto fuente aparece en alguna matriz |
| Definition of Done | 18 ítems de certificación | Re-verifica cada fuente al cierre (§16) |

La regla de lectura es operativa: el executor ejecuta las tareas en el orden del camino crítico (Anexo B), registra la evidencia de cada compuerta y no avanza si una compuerta falla; si falla, aplica el rollback del lote afectado y documenta. Al terminar, la matriz de aceptación de la Fase 7 y la checklist de Definition of Done constituyen la certificación del 100% del cumplimiento.

## 2. Modelo de garantía de cobertura

Un plan garantiza que no quedan puntos sueltos cuando el conjunto de requisitos es enumerable, la descomposición es completa y la verificación es independiente de quien ejecuta. Este plan aplica ese modelo: las fuentes de requisitos están cerradas y numeradas, cada punto está mapeado a tareas con identificador, y el cierre se certifica con matrices censo y pruebas de doble sentido.

### 2.1 Las fuentes de requisitos (cerradas y numeradas)

El plan reconoce exactamente seis fuentes. Todo lo que el plan ejecuta proviene de una de ellas y todo lo que ellas exigen cae en alguna tarea; no existe séptima fuente ni requisito implícito.

**Tabla 2. Fuentes de requisitos y dónde se cubren**

| **ID** | **Fuente** | **Contenido exigido** | **Cobertura** |
| --- | --- | --- | --- |
| S1 | PROMPT-3 — fases 0-7 | Todos los subpuntos 0.1-0.5, 1.1-1.7, 2.1-2.6, 3.1-3.4, 4.1-4.4, 5.1-5.6, 6.1-6.4, 7.1-7.3 | Tareas T-0.x a T-7.x; censo completo en M1 |
| S2 | PROMPT-3 — invariantes | I-01 a I-10, verificados en cada fase, violación bloqueante | Control transversal §12 + automatización CI T-7.2 |
| S3 | PROMPT-3 — cierre | Restricciones, criterios de aceptación, rollback, 4 entregables | §13, M4, R-01, M5 |
| S4 | Evaluación de brechas | Hallazgos H-01 a H-13, Anexo B (6 verificaciones de runtime) | M2 (solución y prueba por hallazgo) y M6 |
| S5 | Informe de soluciones | Decisión C, soluciones por hallazgo (tabla 2 del informe), fases y compuertas (tabla 3), matriz de verificación (tabla 4), gobernanza/riesgos/rollback, Anexo A de artefactos | Fichas de tarea + M3; cada compuerta del informe es una GF-x |
| S6 | Coherencia cruzada | Ningún artefacto huérfano, ninguna tarea sin fuente, ninguna evidencia exigida sin registro | Reglas de cierre 2.2 + matrices M1-M6 |

### 2.2 Reglas de cierre (cómo se garantiza que no queda nada suelto)

- Regla R1 (punto → tarea): todo punto de S1-S5 tiene al menos una tarea con identificador. Las matrices M1 (prompt), M2 (hallazgos) y M3 (artefactos) son censos: enumeran cada sección, cada hallazgo y cada fichero, sin muestrear.
- Regla R2 (tarea → punto): toda tarea cita en su campo «Fuente» el punto exacto que cierra (sección del prompt, hallazgo o artefacto). Una tarea sin fuente no existe en este plan.
- Regla R3 (compuerta → bloqueo): toda fase termina en una compuerta GF-x con criterios objetivos y comando de verificación; el prompt prohíbe avanzar con flujos rotos, y este plan lo formaliza: compuerta fallida = rollback del lote o de la fase, nunca continuación.
- Regla R4 (hallazgo → doble prueba): cada hallazgo se cierra con prueba positiva y prueba negativa; la matriz T-7.1 exige ambas por hallazgo (13 de 13) y queda registrada como evidencia E-40.
- Regla R5 (verificación → evidencia): toda compuerta y toda prueba genera una evidencia E-01..E-42 con ubicación de archivo determinista (Anexo A); sin evidencia, la tarea no está completa.
- Regla R6 (durabilidad → Git): todo cambio duradero vive en Git y se sincroniza con ArgoCD (I-07); los comandos de runtime solo verifican o reinician, nunca mutan configuración no versionada.
- Regla R7 (cierre → re-verificación): el Definition of Done (§16) re-verifica cada fuente al final; si cualquier ítem falla, el cierre se rechaza aunque todas las tareas estén marcadas hechas.

Las reglas R1 y R2 forman la trazabilidad bidireccional: es imposible que exista un punto sin tarea (R1 lo prohíbe y M1-M6 lo demuestran) o una tarea de origen incierto (R2 lo prohíbe y el campo «Fuente» de cada ficha lo hace auditable). Las reglas R3 a R5 convierten la ejecución en evidencia acumulada; R6 y R7 garantizan que el resultado sobrevive al recrear el clúster y que la certificación no depende de la memoria del executor.

### 2.3 Qué significa «100% de cumplimiento» en este plan

El objetivo se certifica cuando se cumplen simultáneamente cuatro condiciones, todas medibles: (1) las 45 tareas completadas con sus 42 evidencias registradas; (2) las 12 compuertas pasadas; (3) la matriz de aceptación 13/13 con doble prueba; y (4) los criterios de aceptación del prompt verificados uno a uno (M4) con el repositorio desplegable desde cero (I-10). La checklist de Definition of Done (§16) expresa estas condiciones como 18 ítems verificables con comando o artefacto, de modo que la certificación es reproducible por un tercero.

## 3. Convenciones del plan

### 3.1 Identificadores

**Tabla 3. Convención de identificadores**

| **Prefijo** | **Significado** | **Dominio** |
| --- | --- | --- |
| T-<fase>.<n> | Tarea atómica con responsabilidad única | T-0.1 a T-7.3 (45 tareas) |
| GF-<n> | Compuerta de salida de fase (bloqueante) | GF-0 a GF-7 |
| C-<n> | Compuerta del canary (bloqueante) | C-1 a C-4 (dentro de Fase 2) |
| P-L | Procedimiento estándar de lote (plantilla reutilizable) | Fase 3, lotes L2-L7 |
| L<n> | Lote de namespaces en el orden obligatorio del prompt | L1 notifications (canary) a L7 headlamp + kiali-operator + microservices |
| E-<nn> | Evidencia registrada en el PR | E-01 a E-42 (Anexo A) |
| I-<nn> | Invariante del PROMPT-3 | I-01 a I-10 (§12) |
| H-<nn> | Hallazgo de la evaluación | H-01 a H-13 (M2) |
| M<n> | Matriz de trazabilidad | M1 a M6 (§15) |
| R-01 | Procedimiento de rollback total | §14.2 |

### 3.2 Anatomía de la ficha de tarea

Cada tarea se documenta en una ficha de siete campos normalizados. La ficha es el contrato de la tarea: contiene todo lo necesario para ejecutarla y verificarla sin leer ninguna otra cosa.

**Tabla 4. Campos de la ficha de tarea**

| **Campo** | **Contenido** |
| --- | --- |
| Cabecera | Identificador y título quirúrgico de la tarea |
| Fuente · tipo | Punto exacto de S1-S5 que cierra (sección del prompt, apartado del informe, hallazgo) y tipo: Git, Runtime, Mixta o Gobernanza |
| Predecesoras | Tareas y compuertas que deben estar completas antes de iniciar; incluye el orden de lotes cuando aplica |
| Acción quirúrgica | Ficheros exactos (ruta relativa a k8s/), campos, valores y comandos de ejecución; nada fuera de la lista de ficheros permitidos del prompt |
| Verificación y compuerta | Comandos de runtime con resultado esperado y compuerta a la que alimenta la verificación |
| Evidencia | Registro E-nn que documenta la tarea y su ubicación determinista |
| Invariantes / Rollback | Invariantes I-xx que la tarea custodia; disparador y acción de reversión si la tarea falla |

### 3.3 Commits, PRs y registro de evidencias

El prompt exige commits por fase y PR(s) con la evidencia. Este plan fija la convención: cinco PRs, uno por bloque de fases, cada uno con sus commits y su evidencia adjunta. El PR solo se mezcla con todas sus compuertas pasadas.

**Tabla 5. Convención de commits y PRs**

| **PR** | **Fases / commits** | **Contenido** | **Compuerta para mezclar** |
| --- | --- | --- | --- |
| PR-1 | Fases 0-3 · commit 1a (label de notifications) + commit 1b (10 namespaces) | istiod-values, sizing, CCNP istiod-xds, 03-probe-exceptions, transición de labels, cabecera H-12; evidencia de línea base, canary y lotes | GF-3 |
| PR-2 | Fase 4 · segundo commit | Borrado de los 20 ficheros de enrollment y de la CCNP de línea base ambient; conteo recalculado | GF-4 |
| PR-3 | Fase 5 · commit de endurecimiento | CNP Prometheus, CNP Mailpit, CNP hubble-ui, 04-mesh-security (PA + APs), Trivy toFQDNs, SA de VCO | GF-5 |
| PR-4 | Fase 6 · commit de credenciales y auditoría | Roles PG por cliente, ACL Redis, sidecar audit-forwarder de Vault, censos H-12 | GF-6 |
| PR-5 | Fase 7 · commit de gobernanza y cierre | check-cnp-doors.py, regla de nacimiento en README, informe de aceptación por hallazgo | GF-7 |

Toda evidencia se archiva bajo evidencia/prompt3/fase<N>/E-<nn>-<slug>.txt (salida literal del comando, con fecha y SHA del commit) y se adjunta al PR correspondiente. La matriz de aceptación (E-40) y el informe por hallazgo (E-42) se archivan en formato Markdown dentro del mismo árbol. Esta convención implementa el invariante I-07 (nada manual que no quede en Git) y el entregable 2 del prompt (evidencia de ejecución).

> **Regla de bloqueo:** ninguna tarea de la fase N+1 puede iniciarse hasta que la compuerta GF-N esté pasada y registrada. La única concurrencia permitida es la preparación de ficheros Git de una fase posterior sin sincronizar (nunca su sync), y los análisis de la Fase 0, que no cambian nada. Si una compuerta falla dos veces, se activa el rollback del lote o de la fase (R-01) y el bloqueo persiste hasta resolver la causa raíz.

## 4. Fase 0 — Pre-flight y línea base (no cambia nada en Git)

La Fase 0 no modifica el repositorio: produce tres insumos que las fases siguientes consumen de forma obligatoria (la línea base de identidad, el inventario de sondas y el cálculo de capacidad) y una verificación de compatibilidad que es bloqueante por diseño. Sus cinco tareas pueden ejecutarse en paralelo entre sí.

#### T-0.1 — Etiquetar el estado actual en Git

- **Fuente · tipo:** PROMPT-3 §0.1 · S1. Tipo: Git.
- **Predecesoras:** Ninguna (primera tarea del plan).
- **Acción quirúrgica:** Crear la etiqueta de línea base sobre el estado actual del repositorio y registrar el SHA resultante en la evidencia.
  ```bash
  $ git tag pre-prompt3-$(date +%Y%m%d) && git rev-parse HEAD
  ```

  La etiqueta es el punto de retorno exacto para el rollback R-01 y el contraste de todos los diff de PR-1 a PR-5.
- **Verificación y compuerta:**
  ```bash
  $ git tag -l 'pre-prompt3-*'
  ```

  Resultado esperado: exactamente una etiqueta cuyo SHA coincide con el registrado en la evidencia E-01.
- **Evidencia:** E-01 · evidencia/prompt3/fase0/E-01-tag-sha.txt: comando, SHA y fecha.
- **Invariantes:** I-07, I-10
- **Rollback:** No aplica (operación de solo lectura sobre Git).

#### T-0.2 — Línea base de identidad (evidencia del problema)

- **Fuente · tipo:** PROMPT-3 §0.2 · S4 (Anexo B, comprobaciones 1 y 6 de la evaluación). Tipo: Runtime.
- **Predecesoras:** T-0.1.
- **Acción quirúrgica:** Capturar la identidad vigente de los destinos materiales antes del flip: es el «antes» con el que T-2.4, la compuerta de lote y T-7.1 contrastan el «después».
  ```bash
  $ cilium endpoint get -l app.kubernetes.io/name=vault -o jsonpath='{range .[*]}{.ID}{"\t"}{.Status.Identity.Labels}{"\n"}{end}'
  $ cilium endpoint get -l app.kubernetes.io/name=external-secrets -o jsonpath='{range .[*]}{.ID}{"\t"}{.Status.Identity.Labels}{"\n"}{end}'
  $ hubble observe --since 2m --verdict ALLOWED | head -50
  ```

  Replicar la captura para postgres, redis y rabbitmq (mismo patrón de label). Esperado antes del flip: los flujos salientes de pods ambient aparecen con identidad host/cluster, no con los labels del pod.
- **Verificación y compuerta:** La salida muestra el estado degradado documentado en la evaluación (H-01): tráfico re-originado desde el host. No hay criterio de paso/fallo: es la línea base fotográfica.
  Esta captura cierra en Git-plano las dos comprobaciones de runtime 1 y 6 del Anexo B de la evaluación y las convierte en evidencia fechada.
- **Evidencia:** E-02 · evidencia/prompt3/fase0/E-02-linea-base-identidad.txt: salidas completas por componente.
- **Invariantes:** I-07
- **Rollback:** No aplica (solo lectura de runtime).

#### T-0.3 — Inventario de sondas por workload (insumo de T-1.4)

- **Fuente · tipo:** PROMPT-3 §0.3 · S1. Tipo: Runtime.
- **Predecesoras:** T-0.1.
- **Acción quirúrgica:** Ejecutar en los 11 namespaces del scope (notifications, monitoring, data-services, security, secrets-manager, repositories, devops-tools, cert-manager, headlamp, kiali-operator, microservices):
  ```bash
  $ kubectl get pods -n <ns> -o json | jq -r '.items[] | .metadata.name + " " + ((.spec.containers[] | select(.readinessProbe or .livenessProbe or .startupProbe) | (.name + ":" + ((.readinessProbe.httpGet.port // .readinessProbe.tcpSocket.port // .readinessProbe.exec.command // "exec") | tostring))) | join(","))'
  ```

  Clasificar cada sonda: httpGet/tcpSocket generan tráfico de red (necesitan excepción en T-1.4); exec no generan tráfico (no necesitan regla).

  Producir la tabla de puertos de sonda por namespace: es la entrada exacta del fichero 03-probe-exceptions.yaml.
- **Verificación y compuerta:** Los 11 namespaces figuran en el inventario con al menos un registro (o constancia explícita de «sin sondas de red»).
  Todo puerto httpGet/tcpSocket del inventario reaparece en T-1.4; ningún puerto aparece en T-1.4 sin origen en este inventario (trazabilidad de la excepción).
- **Evidencia:** E-03 · evidencia/prompt3/fase0/E-03-inventario-sondas.txt: salida por namespace y tabla consolidada.
- **Invariantes:** I-01 (la excepción de sonda es la única puerta host permitida, acotada a estos puertos)
- **Rollback:** No aplica (solo lectura).

#### T-0.4 — Cálculo de capacidad del flip

- **Fuente · tipo:** PROMPT-3 §0.4 · S5 (riesgo «capacidad del nodo» del informe de soluciones §7). Tipo: Runtime.
- **Predecesoras:** T-0.1.
- **Acción quirúrgica:**
  ```bash
  $ kubectl describe node | grep -A8 "Allocated resources"
  $ kubectl get pods -A -o json | jq '.items[].spec.containers[].resources'
  ```

  Computar: número de pods a inyectar × requests del proxy definidas en T-1.1 (50m CPU / 64Mi). Incluir los limites para estimar el techo.

  REQUISITO del prompt: requests totales ≤ 80% del allocatable (holgura ≥ 20%).

  Si no se cumple: bajar el sizing del proxy al mínimo del prompt (25m/32Mi), recomputar y repetir hasta cumplir. Si con 25m/32Mi no se cumple, escalar el hallazgo como bloqueante (no seguir con el flip).
- **Verificación y compuerta:** El registro del cálculo muestra: pods a inyectar, sizing elegido, requests totales resultantes y porcentaje sobre allocatable.
  Criterio de paso (alimenta GF-0): holgura ≥ 20% del allocatable tras sumar el overhead del proxy.
- **Evidencia:** E-04 · evidencia/prompt3/fase0/E-04-capacidad.txt: allocatable, inventario de resources, cálculo y veredicto.
- **Invariantes:** —
- **Rollback:** Si la holgura no se alcanza ni con 25m/32Mi: detener el plan antes de Fase 1 y documentar el bloqueo (el flip no se ejecuta sin capacidad).

#### T-0.5 — Compatibilidad PSA ↔ istio-cni ↔ chart de istiod (bloqueante)

- **Fuente · tipo:** PROMPT-3 §0.5 + DECISIÓN (PSA baseline; istio-init incompatible) · S5 §4.1. Tipo: Runtime.
- **Predecesoras:** T-0.1.
- **Acción quirúrgica:** Confirmar que istio-cni está desplegado y Ready en el nodo (nombre real del DaemonSet según instalación):
  ```bash
  $ kubectl -n istio-system get ds | grep -i cni
  ```

  Confirmar que el chart de istiod 1.32.1 soporta el campo pilot.cni.enabled:

  ```bash
  $ helm show values istio/istiod --version 1.32.1 | grep -n -B2 -A2 "cni"
  ```

  SI el chart no soporta el campo: NO continuar; subir el hallazgo como bloqueante (el prompt exige detenerse aquí).
- **Verificación y compuerta:** istio-cni Ready (pods del DaemonSet 100% disponibles y encadenado en el directorio CNI).
  El campo aparece en helm show values con su nombre exacto (ese nombre es el que usa T-1.1).

  Criterio de paso (alimenta GF-0): ambos ciertos. Un solo fallo bloquea el plan completo.
- **Evidencia:** E-05 · evidencia/prompt3/fase0/E-05-compat-psa-cni.txt: salida del get ds y del helm show values.
- **Invariantes:** I-03, I-05 (la redirección es CNI, nunca istio-init)
- **Rollback:** Bloqueante sin rollback: si el chart no soporta el campo, el plan no arranca hasta actualizar el chart o documentar la decisión en un PR aparte.

**COMPUERTA GF-0 — salida de Fase 0**  (bloqueante: no se avanza de fase sin pasar todos los criterios)

| **Nº** | **Criterio de salida** | **Verificación exigida** |
| --- | --- | --- |
| a | Etiqueta pre-prompt3-<fecha> creada y SHA registrado | git tag -l; E-01 |
| b | Línea base de identidad capturada para vault, external-secrets, postgres, redis y rabbitmq | E-02 con identidad host documentada (el problema existe y queda fotografiado) |
| c | Inventario de sondas completo en los 11 namespaces | E-03; todo puerto httpGet/tcpSocket tiene namespace y puerto identificados |
| d | Capacidad verificada: holgura ≥ 20% del allocatable | Cálculo en E-04; sizing del proxy fijado para T-1.1/T-1.2 |
| e | istio-cni Ready y pilot.cni.enabled soportado por el chart 1.32.1 | E-05; nombre exacto del campo anotado para T-1.1 |

## 5. Fase 1 — Habilitar el dataplane sidecar (Git)

La Fase 1 prepara en Git todo lo que el flip necesita antes de tocar un solo namespace: el modo de redirección compatible con PSA baseline (istio-cni en lugar de istio-init), los logs de acceso del mesh (H-09), el sizing del proxy, el único flujo de control nuevo que la CCNP debe cubrir (xDS hacia istiod:15012), las excepciones de sonda acotadas (única puerta host permitida por I-01) y la transición de labels. Termina con la estrategia de commits del canary. Nada de esta fase se sincroniza todavía salvo lo que la Fase 2 pide expresamente.

#### T-1.1 — istiod-values: redirección CNI, accessLogFile y holdApplication

- **Fuente · tipo:** PROMPT-3 §1.1 · S2 (H-09: accessLogFile desactivado) · S5 §4.1. Tipo: Git.
- **Predecesoras:** GF-0 (nombre exacto del campo verificado en T-0.5).
- **Acción quirúrgica:** Fichero: platform/components/service-mesh/istio/istiod-values.yaml. Añadir, verificando cada campo contra helm show values de la versión instalada (T-0.5):
  **pilot.cni.enabled: true   → redirección vía istio-cni; elimina istio-init (PSA baseline)**

  **meshConfig.accessLogFile: /dev/stdout   → H-09: logs de acceso del mesh a stdout**

  **meshConfig.defaultConfig.holdApplicationUntilProxyStarts: true   → el app no arranca antes que el proxy**

  Sizing global del proxy (verificar el campo exacto en el chart; si no existe, delegar a las anotaciones por workload de T-1.2): requests 50m/64Mi, limits 500m/128Mi.

  NO tocar ztunnel ni su configuración (queda desplegado pero inactivo): la decisión C lo conserva expresamente.
- **Verificación y compuerta:**
  ```bash
  $ helm show values istio/istiod --version 1.32.1 | grep -n -B2 -A2 -E "cni|accessLog|holdApplication"
  ```

  Cada campo escrito existe en el chart con ese nombre exacto; el diff del PR muestra solo las líneas añadidas (I-08: solo añadir).

  Tras el sync (Fase 2): istiod reconcilia y los sidecar nuevos heredan accessLogFile (verificado en C-4/T-7.1 H-09).
- **Evidencia:** E-06 · evidencia/prompt3/fase1/E-06-istiod-values.txt: diff del fichero + verificación de campos contra el chart.
- **Invariantes:** I-03, I-05, I-08
- **Rollback:** git revert del commit de PR-1 y re-sync de ArgoCD; istiod vuelve a su configuración previa sin afectar a los pods ambient (aún no flipados).

#### T-1.2 — Sizing del proxy por workload (anotaciones por kustomize patch)

- **Fuente · tipo:** PROMPT-3 §1.2. Tipo: Git.
- **Predecesoras:** T-1.1, T-0.4 (sizing elegido).
- **Acción quirúrgica:** Patrón determinista de anotaciones en el pod template de cada Deployment/StatefulSet del scope, aplicado vía kustomize patch:
  **sidecar.istio.io/proxyCPU: "50m"    → sidecar.istio.io/proxyCPULimit: "500m"**

  **sidecar.istio.io/proxyMemory: "64Mi" → sidecar.istio.io/proxyMemoryLimit: "128Mi"**

  OBLIGATORIO del prompt: si se fija proxyCPU, fijar también proxyCPULimit (si no, el límite queda ilimitado). Ídem memoria.

  Aplicar primero a los 10 workloads de mayor memoria (criterio: inventario de resources de T-0.4); el resto usa el default global de T-1.1.

  Si el chart no permite patchear el pod template: registrar el workload en la lista de excepciones y justificar (queda cubierto por el default global).
- **Verificación y compuerta:** El diff muestra parejas CPU/CPULimit y Memory/MemoryLimit siempre juntas; ningún workload queda con request sin límite.
  Tras el flip: kubectl get pods -o jsonpath verifica que el contenedor istio-proxy lleva los resources anotados (compuerta de lote, punto a).
- **Evidencia:** E-07 · evidencia/prompt3/fase1/E-07-sizing.txt: lista de workloads parcheados (los 10 primeros), valores y excepciones justificadas.
- **Invariantes:** I-08 (solo añadir)
- **Rollback:** Revert del patch en PR-1; los workloads conservan el sizing global.

#### T-1.3 — CCNP istiod-xds-allow: el único flujo de control nuevo

- **Fuente · tipo:** PROMPT-3 §1.3 · S4 (H-02: egress hacia apiserver/istiod al margen de la lista) · S5 §4.1. Tipo: Git.
- **Predecesoras:** GF-0.
- **Acción quirúrgica:** Crear platform/config/ambient-enrollment/02-istiod-xds-allow-ccnp.yaml (CCNP aditiva, patrón de las existentes, sync-wave 0):
  **endpointSelector: matchExpressions sobre la label de namespace k8s:io.kubernetes.pod.namespace con io.cilium.k8s.namespace.labels.<istio-injection> In ["enabled"] (según sintaxis real del clúster: verificar con una CCNP existente)**

  **enableDefaultDeny: { ingress: false, egress: false }   (aditiva: no impone deny a nadie)**

  **egress: toEndpoints matchLabels { k8s:io.kubernetes.pod.namespace: istio-system, app: istiod } → toPorts 15012/TCP**

  La regla permite el xDS de TODOS los pods inyectados hacia istiod. Verificar en runtime la label real del pod de istiod y el puerto 15012 antes de fijar el matchLabels.
- **Verificación y compuerta:**
  ```bash
  $ kubectl -n istio-system get pods --show-labels | grep istiod   → label real (p. ej. app vs app.kubernetes.io/name)
  $ kubectl -n istio-system get svc istiod -o yaml | grep -A3 15012   → puerto xDS confirmado
  ```

  En el canary (C-4): el sidecar conecta a istiod:15012 y su log muestra xDS/ads. Sin esta regla, el sidecar no recibe configuración.
- **Evidencia:** E-08 · evidencia/prompt3/fase1/E-08-istiod-xds.txt: labels y puerto verificados + fichero creado.
- **Invariantes:** I-01 (ninguna puerta host), I-04 (identidad nombrada, no ANY-PEER)
- **Rollback:** Borrar el fichero en un commit de reversión; ningún flujo queda roto (regla aditiva).

#### T-1.4 — Excepciones de sonda: la única puerta host del clúster

- **Fuente · tipo:** PROMPT-3 §1.4 · S2 (I-01) · S5 §4.1. Tipo: Git.
- **Predecesoras:** T-0.3 (inventario de sondas).
- **Acción quirúrgica:** Crear platform/config/ambient-enrollment/03-probe-exceptions.yaml (sync-wave 0, un solo fichero). Por cada namespace del scope, una CNP:
  **nombre: probe-exception-<ns>; namespace: <ns>**

  **endpointSelector: matchLabels { k8s:io.kubernetes.pod.namespace: <ns> }**

  **ingress: fromEntities: [host] → toPorts: exclusivamente los puertos de sonda httpGet/tcpSocket inventariados en E-03**

  Las sondas exec NO van (no generan tráfico de red). La lista de puertos por namespace se documenta en el propio fichero con su origen (trazabilidad a E-03).

  Nota del prompt: si un puerto de sonda coincide con un puerto de API (p. ej. opensearch 9200), la regla es correcta igualmente: host solo lo puede originar el nodo (kubelet, port-forward), no un pod.
- **Verificación y compuerta:** Diff: 11 CNP, una por namespace, cero reglas host fuera de los puertos de E-03.
  En runtime (fase de lotes, compuerta punto b/c): pods Ready sin drops de sonda en cilium monitor --type drop durante 5 min (C-2 y cada compuerta de lote).
- **Evidencia:** E-09 · evidencia/prompt3/fase1/E-09-probe-exceptions.txt: puertos por namespace con origen E-03 y fichero final.
- **Invariantes:** I-01 (única excepción host permitida de todo el plan), I-08 (solo añadir)
- **Rollback:** Revert del fichero: los kubelet probes quedarían sin regla en namespaces con default-deny; por eso esta tarea no se revierte sola, siempre en bloque con su fase (R-01).

#### T-1.5 — Transición de labels de los 11 namespaces (SSA, retiro de ambient)

- **Fuente · tipo:** PROMPT-3 §1.5 · S5 §4.1. Tipo: Git.
- **Predecesoras:** T-1.3 y T-1.4 (sus sync-wave 0 aplican antes, por diseño, que el sync-wave 5 de este fichero).
- **Acción quirúrgica:** Fichero: platform/config/ambient-enrollment/namespaces-add-ambient-labels.yaml, mismo fichero y mismo field manager que hoy posee el campo (requisito del prompt para poder retirarlo con ServerSideApply). En cada uno de los 11 documentos Namespace:
  **labels: istio-injection: enabled**

  **istio.io/dataplane-mode: null     → retira el label ambient vía SSA**

  Mantener argocd.argoproj.io/sync-options: Prune=false y sync-wave 5 (DESPUÉS de 1.3 y 1.4).

  Si SSA no retira el key con null: aplicar el Namespace completo con el mapa de labels sin la clave (SSA merge) y re-verificar; dejar el procedimiento empleado en la evidencia.
- **Verificación y compuerta:**
  ```bash
  $ kubectl get ns <ns> -o jsonpath='{.metadata.labels}'   → tras el sync: istio-injection=enabled presente y dataplane-mode ausente
  ```

  Verificación en los 11 namespaces, uno a uno; resultado en la evidencia. Alimenta GF-1 (y, tras el canary, GF-2/GF-3).
- **Evidencia:** E-10 · evidencia/prompt3/fase1/E-10-ssa-labels.txt: jsonpath de los 11 namespaces + procedimiento SSA empleado (null o merge).
- **Invariantes:** I-05 (prohibido re-enrolar: el label ambient se retira, jamás se re-añade), I-08
- **Rollback:** git revert del commit de labels + sync: los namespaces vuelven a ambient (R-01, rollback total).

#### T-1.6 — Actualizar la cabecera del fichero de labels (H-12, primera parte)

- **Fuente · tipo:** PROMPT-3 §1.6 · S4 (H-12: premisa obsoleta «Vault HTTP plano») · S5 §4.4. Tipo: Git.
- **Predecesoras:** Ninguna (independiente; puede ir en el mismo commit que T-1.5).
- **Acción quirúrgica:** En el mismo fichero namespaces-add-ambient-labels.yaml, sustituir la premisa obsoleta de la cabecera («Vault sin TLS nativo… el mesh cifra el flujo») por el estado real verificado en la evaluación:
  Vault, PostgreSQL, Redis, RabbitMQ y Prometheus sirven TLS nativo; el mesh aporta mTLS e identidad de flujo, no confidencialidad sobre esos puertos.

  La cabecera nueva no introduce premisas propias: copia la formulación de la evaluación (§1 resumen y §4 de la evidencia primaria).
- **Verificación y compuerta:**
  ```bash
  $ grep -n "HTTP plano" platform/config/ambient-enrollment/namespaces-add-ambient-labels.yaml   → vacío
  ```

  La cabecera describe el estado real del repositorio (TLS nativo activo en los cinco componentes).
- **Evidencia:** E-11 · evidencia/prompt3/fase1/E-11-cabecera.txt: cabecera antes/después.
- **Invariantes:** I-09 (veracidad del comentario; el conteo se actualiza en T-4.4/T-6.4)
- **Rollback:** git revert del commit de documentación.

#### T-1.7 — Estrategia de commits del canary (1a / 1b)

- **Fuente · tipo:** PROMPT-3 §1.7. Tipo: Git.
- **Predecesoras:** T-1.1 a T-1.6 completados en la rama.
- **Acción quirúrgica:** Commit 1a (canary): SOLO el cambio de label del namespace notifications — el documento del resto queda con los dos labels pero SIN sync (los otros 10 documentos sin modificar o comentados en este commit).
  Alternativa recomendada por el prompt: dos commits — 1a con el label de notifications; 1b con los otros 10.

  El resto de artefactos de Fase 1 (istiod-values, CCNP xDS, sondas, cabecera) viajan en el mismo PR-1: se sincronizan con el canary porque los necesita el primer pod inyectado.
- **Verificación y compuerta:**
  ```bash
  $ git log --oneline   → commit 1a toca únicamente el documento Namespace de notifications (+ artefactos comunes de Fase 1); commit 1b los 10 restantes.
  ```

  Alimenta GF-1: PR-1 con el canary listo para el sync de la Fase 2.
- **Evidencia:** La secuencia queda registrada en PR-1 y referenciada en E-06/E-10.
- **Invariantes:** I-07 (todo cambio en Git)
- **Rollback:** git reset del commit no mezclado; nada llegó al clúster.

**COMPUERTA GF-1 — salida de Fase 1**  (bloqueante: no se avanza de fase sin pasar todos los criterios)

| **Nº** | **Criterio de salida** | **Verificación exigida** |
| --- | --- | --- |
| a | istiod-values con pilot.cni.enabled, accessLogFile y holdApplicationUntilProxyStarts verificados campo a campo | E-06; diff solo aditivo (I-08) |
| b | Sizing por workload aplicado a los 10 workloads de mayor memoria, con parejas request+límite completas | E-07; excepciones justificadas |
| c | CCNP istiod-xds-allow creada con la label y puerto reales de istiod | E-08 |
| d | 03-probe-exceptions.yaml creado: 11 CNP, solo fromEntities host hacia puertos de sonda de E-03 | E-09; censo completo, sin sondas exec |
| e | Transición de labels preparada con SSA y sync-wave 5; cabecera H-12 corregida | E-10, E-11 |
| f | Commit 1a solo notifications; commit 1b con los otros 10, pendiente del canary | Historial del PR-1 |

## 6. Fase 2 — Canary en notifications y compuertas C-1..C-4

El canary elige notifications por ser el lote de menor criticidad (L1 del orden obligatorio). Su función es probar las cuatro condiciones que el prompt exige antes de generalizar: inyección bajo PSA baseline sin istio-init, sondas vivas, flujos con identidad de pod y conectividad xDS. Cada condición es una compuerta bloqueante con evidencia propia. Si cualquiera falla dos veces, se revierte el commit de labels del canary y se escala; no se toca ningún otro namespace.

#### T-2.1 — Sync del commit 1a y reinicio de los workloads de notifications

- **Fuente · tipo:** PROMPT-3 §2.1. Tipo: Mixta (sync Git + runtime).
- **Predecesoras:** GF-1.
- **Acción quirúrgica:** Sincronizar PR-1 (commit 1a) con ArgoCD y reiniciar los workloads del namespace:
  ```bash
  $ kubectl -n notifications rollout restart deployment
  ```

  Y StatefulSet/DaemonSet si existen en el namespace. Los pods hostNetwork no se inyectan (excepción documentada).

  El reinicio es necesario: la inyección ocurre en la creación del pod, no en vivo.
- **Verificación y compuerta:**
  ```bash
  $ kubectl -n notifications get pods -w   → pods recreándose con 2 contenedores
  ```

  ArgoCD Healthy en la Application del namespace; sin drift.
- **Evidencia:** Registrada en E-12 (compuerta C-1): salida del rollout y estado de ArgoCD.
- **Invariantes:** I-07 (el cambio duradero es el label en Git; el restart es plano de ejecución)
- **Rollback:** git revert del commit 1a + sync + rollout restart: el namespace vuelve a ambient.

#### T-2.2 — Compuerta C-1: inyección bajo PSA baseline, sin istio-init

- **Fuente · tipo:** PROMPT-3 §2.2 (COMPUERTA C-1) · S5 §7 (riesgo «inyección bajo PSA»). Tipo: Runtime.
- **Predecesoras:** T-2.1.
- **Acción quirúrgica:**
  ```bash
  $ kubectl -n notifications get pods -o jsonpath='{range .items[*]}{.metadata.name}{"\t"}{.spec.containers[*].name}{"\n"}{end}'
  ```

  Deben cumplirse TODOS: (1) cada pod tiene 2 contenedores (app + istio-proxy) y Running 2/2; (2) NO existe init container istio-init (la redirección es CNI).

  SI existe istio-init y el pod es rechazado por PSA: NO continuar. Verificar pilot.cni.enabled=true y el encadenamiento de istio-cni. Si persiste: detener y escalar (bloqueante).
- **Verificación y compuerta:** Criterio de paso: 2/2 Running en todos los pods de notifications y cero istio-init en su spec.
  Este es el punto que decide si la decisión C es viable sin tocar la PSA: su fallo bloquea el plan completo (no hay plan B en el prompt).
- **Evidencia:** E-12 · evidencia/prompt3/fase2/E-12-c1-inyeccion.txt: jsonpath completo + veredicto.
- **Invariantes:** I-05 (PSA baseline vigente: la redirección es CNI)
- **Rollback:** Si C-1 falla dos veces: revert del commit 1a (R-01) y bloqueo del plan hasta resolver la causa raíz (istio-cni).

#### T-2.3 — Compuerta C-2: sondas vivas sin denegaciones

- **Fuente · tipo:** PROMPT-3 §2.3 (COMPUERTA C-2) · T-1.4 (las excepciones se prueban aquí). Tipo: Runtime.
- **Predecesoras:** T-2.2 (C-1 pasada).
- **Acción quirúrgica:** Observar 5 minutos de denegaciones mientras los pods estabilizan:
  ```bash
  $ cilium monitor --type drop   (durante 5 min, captura a fichero)
  ```

  Todos los pods de notifications deben quedar Ready; el kubelet debe alcanzar los puertos de sonda de mailpit a través de la excepción host de T-1.4.
- **Verificación y compuerta:** Criterio de paso: 100% pods Ready y cero drops de sonda (puertos de E-03) durante la ventana de 5 minutos.
  Un drop de sonda indica que T-1.4 quedó corto (puerto mal inventariado): corregir el inventario y el fichero, nunca abrir una puerta host más ancha.
- **Evidencia:** E-13 · evidencia/prompt3/fase2/E-13-c2-sondas.txt: get pods + captura del monitor con veredicto.
- **Invariantes:** I-01 (la sonda es la única puerta host; nada más puede abrirse aquí)
- **Rollback:** Si un puerto de sonda falta: patch de T-1.4 (añadir el puerto exacto) y re-sync; si el fallo persiste, revert del canary.

#### T-2.4 — Compuerta C-3: flujos con identidad de pod (no host)

- **Fuente · tipo:** PROMPT-3 §2.4 (COMPUERTA C-3) · S4 (Anexo B, comprobación 1). Tipo: Runtime.
- **Predecesoras:** T-2.3 (C-2 pasada).
- **Acción quirúrgica:** Verificar desde un pod del propio namespace que mailpit responde al handshake SMTP (el flujo cruzado alertmanager→mailpit se difiere a Fase 3 si monitoring aún no está flipado):
  ```bash
  $ kubectl -n notifications run nettest --image=nicolaka/netshoot --rm -it --restart=Never -- nc -zvw3 mailpit 1025
  ```

  Y contrastar la identidad del flujo:

  ```bash
  $ hubble observe --since 2m --namespace notifications
  ```

  El flujo debe mostrar identidad de POD (labels de nettest/mailpit), no host: es la primera prueba en vivo de que la degradación H-01 desapareció.
- **Verificación y compuerta:** Criterio de paso: handshake SMTP correcto (o constancia de diferimiento a Fase 3) y flujos con identidad de pod en Hubble.
  Contraste obligatorio con E-02 (línea base): misma consulta, identidad distinta. Ese par antes/después es la evidencia del cierre de H-01 en el canary.
- **Evidencia:** E-14 · evidencia/prompt3/fase2/E-14-c3-flujos.txt: nc + hubble observe + comparación con E-02.
- **Invariantes:** I-07
- **Rollback:** Si el flujo legítimo se rompe: revert del canary (R-01). No se avanza a commit 1b con flujos rotos.

#### T-2.5 — Compuerta C-4: sidecar conectado a istiod (xDS)

- **Fuente · tipo:** PROMPT-3 §2.5 (COMPUERTA C-4) · valida T-1.1 y T-1.3. Tipo: Runtime.
- **Predecesoras:** T-2.4 (C-3 pasada).
- **Acción quirúrgica:**
  ```bash
  $ kubectl -n notifications logs <pod> -c istio-proxy | grep -i "xds\|ads" | head
  ```

  El sidecar debe estar Ready y conectado a istiod:15012 a través de la CCNP de T-1.3.

  Complemento de validación del proxy: estado de listeners/clusters con pilot-agent, y acceso al puerto 15020 (health) desde el propio pod.
- **Verificación y compuerta:** Criterio de paso: log del istio-proxy con conexión ADS estable; sin errores de conexión repetidos; proxy Ready (comprobable en el describe del pod, readiness del contenedor istio-proxy).
  Si el sidecar no conecta: revisar T-1.3 (label del pod de istiod y puerto 15012) — es el fallo más esperable y está acotado a esa regla.
- **Evidencia:** E-15 · evidencia/prompt3/fase2/E-15-c4-xds.txt: log del istio-proxy con conexión xDS.
- **Invariantes:** I-04
- **Rollback:** Corrección de la CCNP xDS (commit) o revert del canary si la causa es estructural.

#### T-2.6 — Commit 1b: labels de los 10 namespaces restantes

- **Fuente · tipo:** PROMPT-3 §2.6. Tipo: Git.
- **Predecesoras:** C-1, C-2, C-3 y C-4 pasadas y registradas.
- **Acción quirúrgica:** Commit 1b con la transición de labels de los otros 10 namespaces (T-1.5 ya lo preparó).
  NO reiniciar aún los workloads: el flip de cada namespace ocurre por lote en la Fase 3, en el orden obligatorio. El label aplicado solo inyecta a los pods que se creen a partir de su sync.

  El sync de este commit habilita la inyección para los rollouts de la Fase 3.
- **Verificación y compuerta:**
  ```bash
  $ kubectl get ns -l istio.io/dataplane-mode   → vacío (ningún namespace en ambient)
  $ kubectl get ns -l istio-injection=enabled   → los 11 namespaces del scope
  ```

  Alimenta GF-2 junto con C-1..C-4.
- **Evidencia:** E-16 · evidencia/prompt3/fase2/E-16-commit1b.txt: listado de labels de los 11 namespaces tras el sync.
- **Invariantes:** I-05, I-07
- **Rollback:** git revert del commit 1b + sync: los 10 namespaces vuelven a ambient (R-01, rollback total).

**COMPUERTA GF-2 — salida de Fase 2 (canary superado)**  (bloqueante: no se avanza de fase sin pasar todos los criterios)

| **Nº** | **Criterio de salida** | **Verificación exigida** |
| --- | --- | --- |
| a | C-1: pods 2/2 Running, cero istio-init bajo PSA baseline | E-12 |
| b | C-2: pods Ready, 0 drops de sonda en 5 min | E-13 |
| c | C-3: handshake SMTP y flujos con identidad de pod (contraste con E-02) | E-14 |
| d | C-4: sidecar Ready con conexión xDS a istiod:15012 | E-15 |
| e | Commit 1b sincronizado: 0 namespaces en ambient, 11 con istio-injection | E-16 |

## 7. Fase 3 — Flip por lotes L2-L7 y reinicio de workloads

El flip se generaliza por lotes en el orden obligatorio del prompt, de menor a mayor criticidad: L1 notifications (ya flipado en el canary), L2 monitoring, L3 data-services, L4 security + secrets-manager, L5 repositories + devops-tools, L6 cert-manager, L7 headlamp + kiali-operator + microservices. Entre lotes se ejecuta la compuerta de lote antes de avanzar, y el estado de pods del lote anterior se re-verifica contra el criterio del censo final. El prompt referencia los «flujos positivos del lote (ver tabla de la Fase 6)»: esta referencia se resuelve con la lista de pruebas positivas del bloque de criterios de aceptación del propio prompt, reproducida a continuación por lote.

### 7.1 Procedimiento estándar de lote (P-L)

#### T-3.0 — Plantilla P-L: procedimiento y compuerta de cada lote

- **Fuente · tipo:** PROMPT-3 §3.1-3.2 · S5 (tabla 3 de fases). Tipo: Runtime (plantilla).
- **Predecesoras:** GF-2. Se aplica a L2..L7 en orden estricto; L1 quedó cubierto por el canary.
- **Acción quirúrgica:** Por cada namespace del lote (orden interno indiferente):
  ```bash
  $ kubectl -n <ns> rollout restart deployment && kubectl -n <ns> rollout restart statefulset && kubectl -n <ns> rollout restart daemonset
  ```

  Excepciones del prompt (aplican a todos los lotes):

  — Pods hostNetwork (fluent-bit-collector, node-exporter, cilium): NO se inyectan y NO necesitan restart por el label.

  — StatefulSets gestionados por operadores (instancias CNPG, redis del ot-operator): borrar los pods de uno en uno y dejar que el operador los recree; verificar que el operador no entra en conflicto con el rollout.

  — Jobs ya completados: no se tocan. Los futuros Jobs del scope llevan sidecar.istio.io/inject: "false" en su plantilla (T-3.7).

  COMPUERTA DE LOTE (obligatoria antes del siguiente, PROMPT-3 §3.2):

  **a) Todos los pods 2/2 Running y Ready (salvo excepciones documentadas del lote).**

  **b) cilium endpoint get de 3 pods del lote: identidad con labels del POD, no host.**

  **c) hubble observe --since 2m --namespace <ns>: flujos con identidad de pod.**

  **d) Sin drops anómalos en cilium monitor --type drop durante 5 min.**

  **e) Flujos positivos del lote (lista específica en cada ficha de lote).**

  Antes de avanzar al siguiente lote, re-verificar que ningún pod del lote anterior quedó con 1 solo contenedor fuera de las excepciones (criterio del censo de T-3.9).
- **Verificación y compuerta:** La compuerta a-e se ejecuta y registra por lote; su resultado alimenta la evidencia del lote (E-17 a E-22).
  Un solo punto fallido detiene el lote: se corrige o se revierte el lote completo, nunca se avanza con flujos rotos.
- **Evidencia:** E-17..E-22 (uno por lote, fichas siguientes).
- **Invariantes:** I-01, I-04, I-05, I-07 (el restart es plano de ejecución; el cambio duradero es el label ya en Git).
- **Rollback:** Rollback por lote: rollout undo en los workloads del lote o borrado controlado de pods; si la causa es el label, revert del commit 1b y sync (R-01).

### 7.2 Lotes L2-L7

#### T-3.1 — Lote L2: monitoring

- **Fuente · tipo:** PROMPT-3 §3.1 (orden L2) · H-05, H-06 (destinos). Tipo: Runtime (P-L).
- **Predecesoras:** T-3.0 (P-L) · GF-2.
- **Acción quirúrgica:** Namespaces: monitoring. Workloads: prometheus, alertmanager, grafana, kube-state-metrics, tempo, opensearch, opensearch-dashboards (y operandos presentes en el namespace).
  Aplicar P-L completo (restart + compuerta a-e). Sin StatefulSets de operador en el lote salvo los que existan: verificar antes kubectl -n monitoring get sts.

  Flujos positivos del lote: prometheus→alertmanager:9093; grafana→prometheus:9090/9080; kiali→prometheus:9090 (kiali-operator aún en L7; verificar tras L7 si difiere); tempo→prometheus:9090 (remote-write); grafana→tempo:3200; targets de Prometheus del lote UP.

  Nota: el flujo alertmanager→mailpit (1025) se verifica aquí si notifications (L1) ya está flipado: lo está desde el canary.
- **Verificación y compuerta:** Compuerta a-e de P-L + entrega de una alerta de prueba prometheus→alertmanager→mailpit visible en el buzón de mailpit.
  Los flujos en hubble muestran identidad de pod en ambos sentidos (origen y destino).
- **Evidencia:** E-17 · evidencia/prompt3/fase3/E-17-l2-monitoring.txt: compuerta a-e + prueba de alerta de extremo a extremo.
- **Invariantes:** I-01, I-04, I-05, I-07
- **Rollback:** P-L rollback del lote: rollout undo de los workloads de monitoring; el label puede mantenerse si la causa no es la inyección.

#### T-3.2 — Lote L3: data-services

- **Fuente · tipo:** PROMPT-3 §3.1 (orden L3, excepciones de StatefulSets) · H-04 (destinos). Tipo: Runtime (P-L).
- **Predecesoras:** T-3.1 (L2 pasada su compuerta).
- **Acción quirúrgica:** Namespace: data-services. Workloads: PostgreSQL (CNPG), operador CNPG, redis standalone, ot-operator (redis), redis-insight, RabbitMQ (cluster + operador).
  StatefulSets de operador (CNPG instances, redis del ot-operator): NO rollout restart — borrar los pods de uno en uno y dejar que el operador recree; comprobar que el operador reconcilia sin conflicto.

  RabbitMQ: los puertos internos 4369/25672 solo entre pods del propio clúster (los reflejará la AuthorizationPolicy de T-5.4).

  Flujos positivos del lote (internos al namespace y de operadores): operador CNPG→postgres:5432/8000/9187; ot-operator→redis:6379/9121; operador RabbitMQ→rabbitmq:15671. Los flujos desde clientes de otros lotes (GitLab, pgAdmin…) se verifican en L5, cuando ambos extremos están flipados.
- **Verificación y compuerta:** Compuerta a-e de P-L. Además: cada operador marca su recurso como healthy tras la recreación de pods; sin crashloops.
  Contraste de identidad: cilium endpoint get de postgres/redis/rabbitmq muestra labels del pod (cierra el patrón H-04 de puerta de red en destino).
- **Evidencia:** E-18 · evidencia/prompt3/fase3/E-18-l3-dataservices.txt: compuerta a-e + estado de operadores tras recreación.
- **Invariantes:** I-01, I-04, I-05, I-07
- **Rollback:** P-L rollback del lote. En STS de operador, la recreación inversa la dirige el operador; si la causa es el label, revert del commit 1b (R-01).

#### T-3.3 — Lote L4: security + secrets-manager

- **Fuente · tipo:** PROMPT-3 §3.1 (orden L4) · H-02, H-03 (destinos y orígenes). Tipo: Runtime (P-L).
- **Predecesoras:** T-3.2 (L3 pasada su compuerta).
- **Acción quirúrgica:** Namespaces: security, secrets-manager. Workloads: external-secrets (ESO), vault, vault-agent-injector, vault-config-operator (VCO), trivy + trivy-operator.
  Aplicar P-L completo. El webhook de ESO y el vault-agent-injector se validan además en T-3.8 (los webhooks pueden quedarse inyectados).

  Flujos positivos del lote: ESO→vault:8200 (los ExternalSecrets pasan a Ready); VCO→vault:8200 (reconcilia sus CRs); ESO→apiserver (flujo H-02 positivo: un pod con egress permitida sí alcanza el apiserver); apiserver→webhooks (recurso de prueba admitido).

  Este lote es el que cierra en destino la puerta de vault:8200 (H-03) para toda identidad no listada.
- **Verificación y compuerta:** Compuerta a-e de P-L. Además: kubectl get externalsecrets -A muestra Secret y ExternalSecret en estado Ready; las CRs del VCO sin errores de reconciliación.
  Contraste con E-02: el mismo flujo ESO→vault ahora aparece con identidad de pod en hubble.
- **Evidencia:** E-19 · evidencia/prompt3/fase3/E-19-l4-security-secrets.txt: compuerta a-e + estado de ExternalSecrets y CRs del VCO.
- **Invariantes:** I-01, I-04, I-05, I-07
- **Rollback:** P-L rollback del lote. Vault es el activo más crítico: si el flujo ESO/VCO→vault se rompe, revertir inmediatamente (los ciclos de sincronización de credenciales dependen de él).

#### T-3.4 — Lote L5: repositories + devops-tools

- **Fuente · tipo:** PROMPT-3 §3.1 (orden L5) · H-04 (clientes del plano material). Tipo: Runtime (P-L).
- **Predecesoras:** T-3.3 (L4 pasada su compuerta; los destinos ya están flipados).
- **Acción quirúrgica:** Namespaces: repositories, devops-tools. Workloads: gitlab, sonarqube, nexus, jenkins (+ jenkins-agent), pgAdmin y jobs del scope (config job de Nexus, postgres-app-init).
  Aplicar P-L completo. Los Jobs del lote NO se inyectan: plantillas con sidecar.istio.io/inject: "false" (T-3.7).

  Flujos positivos del lote (los clientes del plano material, ahora con ambos extremos flipados): GitLab/SonarQube/Nexus/pgAdmin→postgres:5432 con su credencial; GitLab→redis:6379; redis-insight→redis:6379; cada UI accesible por el gateway con su autenticación de aplicación (H-08).

  Los Jobs ya completados no se tocan; los Jobs futuros completan con la exclusión de inyección (T-3.7).
- **Verificación y compuerta:** Compuerta a-e de P-L. Además: login de aplicación funcional en GitLab/SonarQube/Nexus/pgAdmin (prueba de humo de aplicación, no solo de red).
  Los flujos de cliente→base de datos aparecen con identidad de pod en hubble: el par cliente-servidor cierra el patrón H-04.
- **Evidencia:** E-20 · evidencia/prompt3/fase3/E-20-l5-repos-devops.txt: compuerta a-e + pruebas de humo de clientes.
- **Invariantes:** I-01, I-04, I-06, I-07
- **Rollback:** P-L rollback del lote; los Jobs con inject:false no quedan afectados por el label.

#### T-3.5 — Lote L6: cert-manager

- **Fuente · tipo:** PROMPT-3 §3.1 (orden L6) · webhooks de admisión (§3.3). Tipo: Runtime (P-L).
- **Predecesoras:** T-3.4 (L5 pasada su compuerta).
- **Acción quirúrgica:** Namespace: cert-manager. Workloads: cert-manager controller, cert-manager webhook, trust-manager.
  Aplicar P-L completo. Los webhooks de admisión pueden quedarse inyectados (PERMISSIVE + TCP passthrough); se validan en T-3.8.

  Flujos positivos del lote: el apiserver alcanza el webhook (kubectl get validatingwebhookconfigurations; un recurso de prueba se admite); emisión de un certificado de prueba (Certificate Ready); cert-manager→apiserver (flujo de control permitido por su CNP existente).
- **Verificación y compuerta:** Compuerta a-e de P-L + recurso de prueba admitido sin errores de webhook (kubectl apply de un Certificate de prueba queda Ready o el evento admisión de un objeto validado).
  Si el webhook falla inyectado: anotar su Deployment con sidecar.istio.io/inject: "false" (la identidad de Cilium se conserva igualmente porque el pod no está capturado) y documentarlo (T-3.8).
- **Evidencia:** E-21 · evidencia/prompt3/fase3/E-21-l6-certmanager.txt: compuerta a-e + admisión de recurso de prueba.
- **Invariantes:** I-01, I-04, I-07
- **Rollback:** P-L rollback del lote. Un webhook caído bloquea la admisión de recursos: revertir antes de continuar (disparador explícito de rollback).

#### T-3.6 — Lote L7: headlamp + kiali-operator + microservices

- **Fuente · tipo:** PROMPT-3 §3.1 (orden L7) · H-08 (UIs del gateway). Tipo: Runtime (P-L).
- **Predecesoras:** T-3.5 (L6 pasada su compuerta).
- **Acción quirúrgica:** Namespaces: headlamp, kiali-operator, microservices. Workloads: headlamp, kiali (operador y UI), aplicaciones de microservices.
  Aplicar P-L completo. Con este lote termina la cobertura: los 11 namespaces del scope flipados.

  Flujos positivos del lote: las 16 rutas HTTP del edge responden (código HTTP o login) — headlamp y kiali a través del gateway con su autenticación de aplicación; kiali→prometheus:9090 (ahora con ambos extremos flipados); apps de microservices alcanzables por sus rutas.

  El gateway (istio-ingressgateway, istio-system) no está enrolado y conserva su identidad desde el inicio: el flujo gateway→backend ya era evaluable y aquí se re-verifica completo.
- **Verificación y compuerta:** Compuerta a-e de P-L + censo de las 16 rutas: kubectl get httproutes (recuento 16) y respuesta HTTP de cada host (curl -sk https://<host> desde el edge o el gateway: código 200/302/401).
  kiali operativo contra Prometheus y contra istiod (fuentes de datos del mesh).
- **Evidencia:** E-22 · evidencia/prompt3/fase3/E-22-l7-headlamp-kiali-micro.txt: compuerta a-e + censo de las 16 rutas con respuesta HTTP.
- **Invariantes:** I-01, I-04, I-07
- **Rollback:** P-L rollback del lote; con el lote revertido el clúster queda mixto: aplicar R-01 si la causa es estructural (rollback total, nunca mixto verificado).

### 7.3 Jobs, webhooks y censo final

#### T-3.7 — Jobs del scope: exclusión de inyección en plantillas

- **Fuente · tipo:** PROMPT-3 §3.3 (Jobs) · S2 (I-06) · S5 §7 (riesgo «Jobs»). Tipo: Git + Runtime.
- **Predecesoras:** GF-2 (puede prepararse en Git durante la Fase 3 y sync en el lote correspondiente).
- **Acción quirúrgica:** Añadir sidecar.istio.io/inject: "false" a la plantilla de los Jobs del scope: postgres-app-init, job de configuración de Nexus, jobs de admisión de Prometheus, jobs de escaneo de Trivy.
  Para Jobs generados por operadores (Trivy): verificar si el operador permite anotar el Job:

  ```bash
  $ helm show values aquasecurity/trivy-operator --version <v> | grep -i annotation
  ```

  Si no lo permite: dejar documentado el workaround de parada del proxy y comprobar que el Job completa:

  ```bash
  $ kubectl exec <job-pod> -c istio-proxy -- pilot-agent request POST 15020/quitquitquit
  ```

  Los Jobs ya completados no se tocan (P-L).
- **Verificación y compuerta:** Cada Job del scope ejecuta y completa con estado Complete (no Error ni pendiente por el proxy).
  kubectl get jobs -A: los Jobs del scope con plantilla anotada muestran el annotation en su spec.template.

  El workaround quitquitquit queda documentado con su evidencia si aplica (excepción del operador).
- **Evidencia:** E-23 · evidencia/prompt3/fase3/E-23-jobs.txt: plantillas anotadas + salida de un Job de cada tipo + soporte de anotación del operador Trivy.
- **Invariantes:** I-06 (los Jobs NO se inyectan)
- **Rollback:** Revert de la anotación (el Job vuelve a inyectarse): solo si se verificó que completa con sidecar.

#### T-3.8 — Webhooks de admisión: verificación de alcanzabilidad

- **Fuente · tipo:** PROMPT-3 §3.3 (webhooks). Tipo: Runtime.
- **Predecesoras:** Lotes L4 (ESO, vault-agent-injector) y L6 (cert-manager, trust-manager si aplica) completados.
- **Acción quirúrgica:** Los webhooks PUEDEN quedarse inyectados (mesh PERMISSIVE + TCP passthrough). Verificar por webhook:
  ```bash
  $ kubectl get validatingwebhookconfigurations,mutatingwebhookconfigurations
  $ kubectl get pods -n <ns>   → pods del webhook Ready 2/2
  ```

  Prueba de admisión real: crear/actualizar un recurso de prueba gestionado por cada webhook (p. ej. un ExternalSecret de prueba, un Certificate de prueba) y verificar que se admite.

  Si un webhook falla inyectado: anotar su Deployment con sidecar.istio.io/inject: "false" y documentarlo (la identidad de Cilium se conserva porque el pod no está capturado).
- **Verificación y compuerta:** Los webhooks de cert-manager, ESO y vault-agent-injector responden a las llamadas del apiserver; los recursos de prueba se admiten sin timeout.
  Cero eventos FailedScheduling o timeouts de webhook en los namespaces afectados.
- **Evidencia:** E-24 · evidencia/prompt3/fase3/E-24-webhooks.txt: configuraciones de webhook + pods Ready + recurso de prueba admitido por webhook.
- **Invariantes:** I-05 (mesh PERMISSIVE explícito en T-5.4; STRICT rompería este flujo: I-03)
- **Rollback:** Anotación inject:false del Deployment del webhook afectado + documentación; revertir si cambia la causa.

#### T-3.9 — Censo final de pods del flip

- **Fuente · tipo:** PROMPT-3 §3.4. Tipo: Runtime.
- **Predecesoras:** L2..L7 con sus compuertas pasadas.
- **Acción quirúrgica:**
  ```bash
  $ kubectl get pods -A -o json | jq -r '.items[] | select(.metadata.namespace | IN("notifications","monitoring","data-services","security","secrets-manager","repositories","devops-tools","cert-manager","headlamp","kiali-operator","microservices")) | (.metadata.namespace + "\t" + .metadata.name + "\t" + (.spec.containers | length | tostring) + "\t" + (.spec.hostNetwork // false | tostring))' | sort
  ```

  Confirmar que NINGÚN pod del scope tiene 1 solo contenedor salvo las excepciones documentadas: pods hostNetwork, Jobs (I-06) y webhooks exceptuados (T-3.8).

  El censo es la lista de aceptación del criterio «todos los workloads del scope 2/2» del prompt.
- **Verificación y compuerta:** Salida del censo archivada; toda fila con 1 contenedor tiene su excepción documentada (hostNetwork, Job, webhook) — cero filas sin justificar.
  Criterio de paso (alimenta GF-3).
- **Evidencia:** E-25 · evidencia/prompt3/fase3/E-25-censo-pods.txt: censo completo + excepciones justificadas.
- **Invariantes:** I-06 (excepciones de Jobs documentadas), I-07
- **Rollback:** No aplica (verificación). Las excepciones no justificadas devuelven el lote correspondiente a corrección.

**COMPUERTA GF-3 — salida de Fase 3 (flip completo)**  (bloqueante: no se avanza de fase sin pasar todos los criterios)

| **Nº** | **Criterio de salida** | **Verificación exigida** |
| --- | --- | --- |
| a | L2..L7 con compuerta de lote a-e pasada y registrada | E-17 a E-22 |
| b | Cero pods del scope con 1 contenedor fuera de excepciones documentadas | E-25 (censo) |
| c | Webhooks de admisión alcanzables por el apiserver; recursos de prueba admitidos | E-24 |
| d | Jobs del scope completando con inject:false o workaround documentado | E-23 |
| e | Las 16 rutas del edge responden; flujos de clientes del plano material con identidad de pod | E-20, E-22 |

## 8. Fase 4 — Cierre del peaje (Git, segundo commit)

Con el clúster flipado, las 20 políticas de enrollment y la CCNP de línea base ambient dejan de ser necesarias y pasan a ser un pasivo: son exactamente las puertas de host que H-01 documenta. Esta fase las elimina en Git y verifica en runtime que desaparecen de las políticas efectivas. Es el segundo commit del plan (PR-2).

#### T-4.1 — Eliminar los 20 ficheros de enrollment y la CCNP de línea base

- **Fuente · tipo:** PROMPT-3 §4.1 · H-01 (cierre del peaje) · S5 §4.1. Tipo: Git.
- **Predecesoras:** GF-3.
- **Acción quirúrgica:** Borrar los 20 ficheros platform/config/ambient-enrollment/*-network-policy-required-from-enrollment.yaml y el fichero ambient-dataplane-baseline-ccnp.yaml.
  Eliminar sus entradas en platform/config/ambient-enrollment/kustomization.yaml (el fichero del directorio queda con: labels, 02-istiod-xds, 03-probe-exceptions, 04-mesh-security tras Fase 5).

  NO tocar las 12 NetworkPolicy default-deny (restricción del prompt) ni ninguna política de identidad de componente: la eliminación es exactamente la lista de 21 ficheros.

  El directorio ambient-enrollment se reutiliza como aplicación de identidad estricta (misnomer documentado en el informe de soluciones, Anexo A).
- **Verificación y compuerta:**
  ```bash
  $ git diff --stat   → exactamente 21 ficheros borrados + kustomization
  $ kubectl get networkpolicy -A | wc -l   → las 12 default-deny intactas (recuento idéntico al pre-borrado)
  ```

  ArgoCD sync del PR-2 sin drift ni recursos huérfanos (Prune activo para los borrados).
- **Evidencia:** E-26 · evidencia/prompt3/fase4/E-26-borrado.txt: diff --stat + listado de default-deny intactas.
- **Invariantes:** I-02 (desaparecen también las reglas 15001/15008 y 169.254.0.0/16 de la baseline), I-08 (restringir, nunca ampliar), I-09 (conteo en T-4.4)
- **Rollback:** git revert del commit del peaje + sync: las puertas se restauran solo si se vuelve al estado anterior (R-01).

#### T-4.2 — Verificación runtime: cero puertas de host en las políticas efectivas

- **Fuente · tipo:** PROMPT-3 §4.2. Tipo: Runtime.
- **Predecesoras:** T-4.1 sincronizado.
- **Acción quirúrgica:** Inspeccionar la política efectiva de los destinos materiales:
  ```bash
  $ cilium policy get   (visión de clúster) y por endpoint: cilium endpoint get -l app.kubernetes.io/name=vault -o jsonpath='{range .[*]}{.Status.Policy}{"\n"}{end}'
  $ cilium policy get -l k8s:io.kubernetes.pod.namespace=secrets-manager   (síntesis por namespace)
  ```

  Resultado exigido: ninguna regla host→8200; solo la excepción de sonda (puertos de E-03) y las reglas de identidad.

  Replicar para postgres, redis y rabbitmq.
- **Verificación y compuerta:** Cero reglas fromEntities host/remote-node hacia puertos de aplicación en las políticas efectivas de los cuatro destinos materiales.
  La única presencia de host es la excepción de sonda de 03-probe-exceptions.yaml (I-01).
- **Evidencia:** E-27 · evidencia/prompt3/fase4/E-27-politica-efectiva.txt: cilium policy get por destino con veredicto.
- **Invariantes:** I-01
- **Rollback:** Si queda una puerta: localizar el fichero fuente (grep del repo) y corregir; no es rollback de fase, es corrección del borrado.

#### T-4.3 — Barrido de reglas prohibidas en el clúster

- **Fuente · tipo:** PROMPT-3 §4.3 · S2 (I-02). Tipo: Runtime.
- **Predecesoras:** T-4.1 sincronizado.
- **Acción quirúrgica:**
  ```bash
  $ kubectl get cnp,ccnp -A -o yaml | grep -n "15008\|15001\|169.254"   → debe devolver VACÍO
  ```

  Si devuelve resultados: identificar la política que aún contiene el puerto o CIDR y corregirla en Git (el borrado del peaje debía eliminarlas todas).
- **Verificación y compuerta:** Salida vacía del grep: cero apariciones de 15001, 15008 y 169.254 en todas las CNP/CCNP del clúster.
  Este comando queda además automatizado en el CI (T-7.2) para que no reaparezcan (regla de nacimiento).
- **Evidencia:** E-28 · evidencia/prompt3/fase4/E-28-grep-vacio.txt: salida del comando (vacía) + fecha y SHA.
- **Invariantes:** I-02
- **Rollback:** Corrección puntual del fichero responsable; el grep debe repetirse hasta vacío.

#### T-4.4 — Recalcular el inventario de políticas y actualizar el comentario (H-12, parte central)

- **Fuente · tipo:** PROMPT-3 §4.4 · S4 (H-12: conteo 122 vs 123) · S2 (I-09). Tipo: Mixta.
- **Predecesoras:** T-4.1, T-4.2, T-4.3.
- **Acción quirúrgica:** Recalcular el inventario con el método de la evaluación (separación de documentos multiparte: CNP + NP + CCNP por tipo) sobre el estado post-borrado.
  Estimación de control del delta: 123 existentes − (objetos de los 21 ficheros eliminados) + 12/13 nuevos de este plan (11 CNP de sonda + 1 CCNP istiod-xds + 1 CNP hubble-ui de la Fase 5). El número exacto lo fija el inventario, no la estimación.

  Actualizar el comentario de bootstrap/00-cilium/cilium-values.yaml: conteo final verificado y referencia explícita al flip (dataplane sidecar, cierre del peaje de enrollment).
- **Verificación y compuerta:** El número del comentario coincide con la salida del inventario programático (re-ejecutable por cualquiera).
  El comentario cita la fecha del recálculo; cualquier lector puede reproducir el conteo.
- **Evidencia:** E-29 · evidencia/prompt3/fase4/E-29-conteo.txt: salida del inventario + comentario final del fichero.
- **Invariantes:** I-09
- **Rollback:** git revert del comentario (junto con el resto de PR-2 si aplica).

**COMPUERTA GF-4 — salida de Fase 4 (peaje cerrado)**  (bloqueante: no se avanza de fase sin pasar todos los criterios)

| **Nº** | **Criterio de salida** | **Verificación exigida** |
| --- | --- | --- |
| a | 21 ficheros borrados (20 enrollment + baseline CCNP) y kustomization limpio | E-26 |
| b | Cero reglas host→puerto de aplicación en las políticas efectivas | E-27 |
| c | grep 15001/15008/169.254 vacío en TODO el clúster | E-28 |
| d | Conteo recalculado, comentado y reproducible | E-29 |
| e | Las 12 default-deny intactas; ArgoCD sin drift | E-26 |

## 9. Fase 5 — Endurecimiento de políticas (Git)

Con la identidad restaurada, las correcciones que la degradación impedía aplicar con confianza se convierten en reglas de identidad convencionales. Seis tareas cierran H-05, H-06, H-07, H-09, H-10 y H-11. Todas siguen el patrón del prompt: regla en Git, verificación de runtime con prueba positiva y negativa.

#### T-5.1 — H-05 Prometheus: reglas de identidad que faltaban en 9090

- **Fuente · tipo:** PROMPT-3 §5.1 · S4 (H-05) · S5 §4.2. Tipo: Git + Runtime.
- **Predecesoras:** GF-3 (identidad evaluable); GF-4 recomendado (se ejecuta tras el peaje para no mezclar commits).
- **Acción quirúrgica:** Fichero: platform/config/prometheus-stack/prometheus-scrape-network-policy.yaml, CNP prometheus-ingress-config-zero-trust. AÑADIR (no restringir aún) las reglas marcadas NO VERIFICADO en el repositorio:
  **fromEndpoints monitoring/grafana → 9090 (datasource)**

  **fromEndpoints monitoring/tempo → 9090 (remote-write del metrics-generator)**

  MANTENER las existentes: kiali→9090 y gateway→9080.

  NO deshabilitar el receptor remote-write (Tempo lo necesita): su exposición queda acotada por identidad a Tempo, Grafana y Kiali.
- **Verificación y compuerta:** Positiva: la UI de Grafana consulta Prometheus (panel cargado) y Tempo escribe (métricas RED del metrics-generator presentes en Prometheus).
  Negativa (diferida a T-7.1 H-05): POST a prometheus:9090/api/v1/write desde un pod sin identidad permitida → denegado.
- **Evidencia:** E-30 · evidencia/prompt3/fase5/E-30-prometheus9090.txt: reglas añadidas + métricas RED visibles + consulta de Grafana.
- **Invariantes:** I-04, I-08 (solo añadir)
- **Rollback:** Revert de las dos reglas añadidas: el puerto 9090 vuelve a su cobertura previa (menos estricta, nunca rota).

#### T-5.2 — H-06 Mailpit: sustituir ANY-PORT por reglas por puerto

- **Fuente · tipo:** PROMPT-3 §5.2 · S4 (H-06: cuatro namespaces en cualquier puerto) · S5 §4.2. Tipo: Git + Runtime.
- **Predecesoras:** GF-3.
- **Acción quirúrgica:** Fichero: platform/config/mailpit/mailpit-network-policy.yaml. Sustituir la regla «cuatro namespaces → CUALQUIER puerto» por reglas acotadas:
  **repositories, devops-tools, microservices, monitoring → toPorts 1025 (SMTP)**

  **istio-ingressgateway (istio-system) → 8025 (UI)**

  **prometheus (monitoring) → 8025 (métricas MP_ENABLE_PROMETHEUS)**

  El cambio sustituye (no añade): la regla ANY-PORT desaparece del fichero.
- **Verificación y compuerta:** Positiva: alertmanager (monitoring)→mailpit:1025 entrega correo (buzón con la alerta de prueba de L2).
  Negativa: conexión desde un pod de un namespace no listado a cualquier puerto de mailpit → denegada (cilium monitor Policy denied).

  El gateway sigue sirviendo la UI en 8025 y Prometheus sigue scrapeando sus métricas en 8025.
- **Evidencia:** E-31 · evidencia/prompt3/fase5/E-31-mailpit.txt: entrega de alerta + prueba negativa denegada.
- **Invariantes:** I-04 (identidad nombrada; prohibido ANY-PEER), I-08
- **Rollback:** Revert del fichero: vuelve la regla ANY-PORT original (estado menos seguro, funcionalmente equivalente para los flujos legítimos).

#### T-5.3 — H-07 Hubble UI: CNP nueva, solo port-forward del operador

- **Fuente · tipo:** PROMPT-3 §5.3 · S4 (H-07: sin CNP ni autenticación en kube-system) · S5 §4.2. Tipo: Git + Runtime.
- **Predecesoras:** GF-3.
- **Acción quirúrgica:** Crear platform/config/cilium/hubble-ui-network-policy.yaml:
  **endpointSelector: matchLabels { k8s-app: hubble-ui } (kube-system)**

  **ingress ÚNICAMENTE fromEntities: [host] → puerto real de la UI (verificar con kubectl -n kube-system get svc hubble-ui -o yaml)**

  NO añadir remote-node ni cluster (I-01/I-02). El acceso del operador sigue siendo port-forward: llega como identidad host.

  kube-system carece de default-deny: la CNP es allow-list sobre el pod de la UI, no un default-deny del namespace.
- **Verificación y compuerta:** Positiva: kubectl -n kube-system port-forward svc/hubble-ui 8080:80 → la UI responde.
  Negativa: desde un pod del scope, hubble-ui:80 denegado (cilium monitor Policy denied).

  hubble-relay sigue solo accesible desde hubble-ui:4245 (su CNP ya existente sigue intacta: I-08 la prohíbe tocar).
- **Evidencia:** E-32 · evidencia/prompt3/fase5/E-32-hubbleui.txt: port-forward OK + prueba negativa denegada.
- **Invariantes:** I-01 (host solo para port-forward del operador), I-04
- **Rollback:** Borrar la CNP nueva: hubble-ui vuelve a su estado previo (sin política), que es el estado H-07 documentado; revertir solo si rompe el acceso del operador.

#### T-5.4 — H-09 Mesh: PeerAuthentication PERMISSIVE explícita + AuthorizationPolicies L4

- **Fuente · tipo:** PROMPT-3 §5.4 · S4 (H-09: 0 PA, 0 AP, accessLogFile off) · S5 §4.3. Tipo: Git + Runtime.
- **Predecesoras:** GF-3 (todos los llamadores meshed); T-1.1 (accessLogFile ya activo).
- **Acción quirúrgica:** Crear platform/config/ambient-enrollment/04-mesh-security.yaml (sync-wave 0):
  **a) PeerAuthentication default en istio-system con mtls.mode: PERMISSIVE — postura explícita y documentada (PROHIBIDO STRICT por I-03: rompe los webhooks, el apiserver no está en el mesh).**

  **b) AuthorizationPolicy redis-authz: selector app=redis, redis_setup_type=standalone; ALLOW from.principals = SAs de gitlab, redis-insight y redis-operator → 6379.**

  **c) AuthorizationPolicy rabbitmq-authz: selector app=rabbitmq; ALLOW principals = SA del operador y SA de Prometheus → 5671/15671/15692; los puertos internos 4369/25672 solo entre pods rabbitmq.**

  NO crear AuthorizationPolicy sobre vault (el gateway llega en claro y sería denegado) ni sobre postgres (el Job de inicialización no está inyectado). Dejarlo documentado en el propio fichero.

  Construir los principals enumerando los SAs reales: kubectl get sa -n <ns> -o name; principal = cluster.local/ns/<ns>/sa/<sa>.
- **Verificación y compuerta:**
  ```bash
  $ kubectl get peerauthentication -A   → exactamente una PA: default PERMISSIVE (0 STRICT)
  ```

  Positivas: gitlab→redis:6379 funciona; operador RabbitMQ y Prometheus→rabbitmq funcionan.

  Negativa: pod de prueba → redis:6379 denegado por la AuthorizationPolicy (además de la CNP).

  Logs de acceso: kubectl logs <pod> -c istio-proxy | grep -i access (accessLogFile activo desde T-1.1).
- **Evidencia:** E-33 · evidencia/prompt3/fase5/E-33-meshsecurity.txt: PA presente + APs con pruebas positiva y negativa + log de acceso.
- **Invariantes:** I-03 (PERMISSIVE explícito, STRICT prohibido), I-04
- **Rollback:** Revert de 04-mesh-security.yaml: el mesh vuelve a permitir todo tráfico meshed (estado H-09), sin romper flujos.

#### T-5.5 — H-11 Trivy: de ANY-PEER→443 a toFQDNs acotados

- **Fuente · tipo:** PROMPT-3 §5.5 · S4 (H-11) · S5 §4.2. Tipo: Git + Runtime.
- **Predecesoras:** GF-3.
- **Acción quirúrgica:** Fichero: platform/components/security/trivy/trivy-network-policy.yaml. Sustituir las dos reglas ANY-PEER → 443 por:
  **toFQDNs: [{matchName: ghcr.io}, {matchName: registry.k8s.io}] → 443**

  toFQDNs exige la regla DNS L7, ya presente en la CCNP dns-allowlist-clusterwide (no hay que crearla).

  Ampliar la lista SOLO con FQDNs que el escáner use realmente, verificados en runtime (logs del Job de escaneo + cilium monitor); la lista final queda documentada en el fichero.
- **Verificación y compuerta:** Positiva: un escaneo de Trivy completa y descarga la DB de vulnerabilidades desde los dominios listados.
  Negativa: salida 443 hacia un dominio no listado desde un pod de escaneo → denegada.

  La lista final de FQDNs queda en el fichero con origen (log del escaneo) para cada dominio añadido.
- **Evidencia:** E-34 · evidencia/prompt3/fase5/E-34-trivy.txt: escaneo exitoso + prueba negativa + lista final de FQDNs.
- **Invariantes:** I-04 (prohibido ANY-PEER)
- **Rollback:** Revert del fichero: vuelve ANY-PEER→443 (estado H-11); revertir solo si el escaneo legítimo queda roto por un FQDN omitido (entonces añadir el FQDN verificado, no volver a ANY-PEER).

#### T-5.6 — H-10 Identidad: SA dedicado para VCO y censo de SA default

- **Fuente · tipo:** PROMPT-3 §5.6 · S4 (H-10: VCO autentica con SA default) · S5 §4.3. Tipo: Git + Runtime.
- **Predecesoras:** GF-3 (L4 flipado: el VCO se reinicia con el nuevo SA).
- **Acción quirúrgica:** Fichero: platform/components/secrets-manager/vault-config-operator/values.yaml → serviceAccount: { create: true, name: vault-config-operator }.
  En los 4 ficheros de platform/config/vault-config-operator/bootstrap-sync/ (policy.yaml, kubernetes-auth-role.yaml, secret-engine-mount.yaml, vault-audit.yaml): authentication.serviceAccount.name: vault-config-operator.

  Verificar el rol de Vault: $ vault read auth/kubernetes/role/vault-config-operator — debe vincular el SA nuevo; si vincula default, re-vincularlo y verificar que VCO reconcilia.

  Auditar el resto de workloads del plano material (secrets-manager, data-services, security): ningún Deployment/StatefulSet usa el SA default; donde el chart lo permita, crear SA dedicado vía values. Dejar el censo (workload → SA) en la evidencia.
- **Verificación y compuerta:**
  ```bash
  $ kubectl -n secrets-manager get pod -l app.kubernetes.io/name=vault-config-operator -o jsonpath='{.items[0].spec.serviceAccountName}'   → vault-config-operator
  ```

  Positiva: las CRs del VCO reconcilian (vault-config-operator se autentica con el SA nuevo); ExternalSecrets siguen Ready.

  Censo: lista workload→SA del plano material sin SA default (o con la excepción justificada por chart).
- **Evidencia:** E-35 · evidencia/prompt3/fase5/E-35-savco.txt: pod spec con el SA + rol de Vault re-vinculado + censo completo.
- **Invariantes:** I-05 (prohibido SA default en el plano material)
- **Rollback:** Revert del values y de los 4 CRs: el VCO vuelve al SA default (estado H-10) sin romper la reconciliación; documentar y reintentar.

**COMPUERTA GF-5 — salida de Fase 5 (endurecimiento verificado)**  (bloqueante: no se avanza de fase sin pasar todos los criterios)

| **Nº** | **Criterio de salida** | **Verificación exigida** |
| --- | --- | --- |
| a | Prometheus 9090 con reglas Grafana y Tempo; remote-write activo y acotado por identidad | E-30 |
| b | Mailpit con reglas por puerto; entrega alertmanager→mailpit OK | E-31 |
| c | hubble-ui con CNP host-only; port-forward OK y acceso de pod denegado | E-32 |
| d | PA default PERMISSIVE (0 STRICT); APs redis/rabbitmq con prueba positiva y negativa; accessLogFile visible | E-33 |
| e | Trivy con toFQDNs; escaneo exitoso; 443 no listado denegado | E-34 |
| f | VCO con SA dedicado; rol de Vault vinculado; censo de SA default vacío o justificado | E-35 |

## 10. Fase 6 — Endurecimiento de credenciales y auditoría (Git)

La Fase 6 cierra el riesgo residual que la evaluación localizó tras el flip: la concentración de credenciales. PostgreSQL pasa de una credencial de superusuario compartida a roles por cliente; Redis separa credenciales por ACL donde el chart lo soporta; la auditoría de Vault entra en el pipeline centralizado de logs; y el censo de comentarios obsoletos (H-12) termina la corrección documental.

#### T-6.1 — H-04 PostgreSQL: credenciales por cliente y roles limitados

- **Fuente · tipo:** PROMPT-3 §6.1 · S4 (H-04a: superusuario compartido) · S5 §4.4. Tipo: Git + Runtime.
- **Predecesoras:** GF-5; T-3.7 (el Job de roles lleva inject:false).
- **Acción quirúrgica:** Nuevas rutas KV en Vault: secret/data/platform/databases/postgres-gitlab, -sonarqube, -nexus, -pgadmin (contraseñas distintas).
  ExternalSecrets nuevos en repositories, devops-tools y data-services (patrón de postgres-es.yaml) y actualización de cada cliente para usar su usuario: GitLab (conexión de BD), SonarQube (sonar.jdbc.username), Nexus (NEXUS_DATASTORE_NEXUS_USERNAME), pgAdmin (su ExternalSecret de credenciales).

  Job de creación de roles (psql, con sidecar.istio.io/inject: "false" en su plantilla): crear roles gitlab/sonarqube/nexus/pgadmin con contraseñas desde Vault y GRANT solo sobre su base; sin SUPERUSER ni CREATEDB. El superusuario queda SOLO para el operador CNPG.
- **Verificación y compuerta:** Positiva: cada cliente conecta con su rol (verificado en la prueba de humo de L5, ahora con credencial propia); el Job de inicialización sigue funcionando.
  Negativa: un cliente no puede leer la DB de otro (\c <db-ajena> denegada por privilegios); el rol de un cliente no puede crear bases ni superusuarios.

  El recuento de GRANT del Job queda en la evidencia (un GRANT por rol, solo sobre su base).
- **Evidencia:** E-36 · evidencia/prompt3/fase6/E-36-rolespg.txt: Job ejecutado + conexiones por rol + acceso cruzado denegado.
- **Invariantes:** I-06 (Job sin inyección), I-08
- **Rollback:** git revert del commit de credenciales: los clientes vuelven al superusuario compartido (estado H-04a) mientras se corrige; documentar la ventana.

#### T-6.2 — H-04 Redis: usuarios ACL por cliente

- **Fuente · tipo:** PROMPT-3 §6.2 · S4 (H-04b) · S5 §4.4. Tipo: Git + Runtime.
- **Predecesoras:** GF-5.
- **Acción quirúrgica:** externalConfig del standalone con usuarios ACL (gitlab, redis-insight) y patrones de claves limitados por usuario.
  Nuevas rutas KV platform/databases/redis-gitlab, redis-insight; actualizar GitLab y redis-insight para autenticar con su usuario ACL.

  Verificar el soporte de usuario ACL en cada cliente (chart/values de cada uno).

  SI un cliente no soporta usuario+contraseña: NO romper el flujo — mantener la credencial única, rotarla desde Vault y documentar la excepción en el fichero (el prompt lo exige explícito).
- **Verificación y compuerta:** Positiva: gitlab→redis:6379 y redis-insight→redis:6379 autentican con sus usuarios ACL y acceden solo a sus patrones de claves.
  Negativa: el usuario gitlab no puede leer claves del patrón de redis-insight (NOAUTH/permiso denegado por ACL).

  Si hay excepción documentada: la rotación desde Vault queda verificada (nueva contraseña propagada).
- **Evidencia:** E-37 · evidencia/prompt3/fase6/E-37-aclredis.txt: conexiones por usuario + patrón cruzado denegado + excepciones si las hay.
- **Invariantes:** I-04, I-08
- **Rollback:** Revert de externalConfig y de las rutas KV: vuelve la credencial única (estado H-04b); rotar en la ventana de corrección.

#### T-6.3 — H-13 Vault: sidecar audit-forwarder hacia OpenSearch

- **Fuente · tipo:** PROMPT-3 §6.3 · S4 (H-13: auditoría en PVC local, fuera del pipeline) · S5 §4.4. Tipo: Git + Runtime.
- **Predecesoras:** GF-5.
- **Acción quirúrgica:** Fichero: platform/components/secrets-manager/vault/vault-values.yaml. Añadir sidecar audit-forwarder (imagen alpine:3.20) que:
  — monta el volumen de auditoría en /vault/audit (readOnly). Verificar el nombre real del volumen del StatefulSet: kubectl -n secrets-manager get sts vault -o jsonpath='{.spec.volumeClaimTemplates}'

  — ejecuta tail -F /vault/audit/audit.log → stdout (Fluent Bit lo recoge por /var/log/containers y lo envía a OpenSearch);

  — rota por tamaño con logrotate copytruncate (size 256M, rotate 7, compress) para que el PVC de 2Gi no se llene y dispare el fail-closed de Vault.

  El dispositivo de auditoría de Vault NO se modifica (sigue fail-closed en su ruta actual): el sidecar solo lo reenvía.
- **Verificación y compuerta:** Entradas de auditoría de Vault visibles en el índice k8s-logs de OpenSearch (consulta por término vault o por el índice).
  Tamaño del fichero acotado por la rotación (ls -lh del fichero tras generar tráfico de auditoría).

  Vault sigue healthy: el dispositivo de auditoría no bloquea (health OK y el pod Ready tras el reinicio del StatefulSet).
- **Evidencia:** E-38 · evidencia/prompt3/fase6/E-38-auditoria.txt: consulta en OpenSearch + rotación verificada + health de Vault.
- **Invariantes:** I-07, I-08
- **Rollback:** Revert del sidecar: la auditoría vuelve al PVC local (estado H-13) sin interrumpir el dispositivo fail-closed; Vault no depende del sidecar para auditar.

#### T-6.4 — H-12 Censo final de comentarios obsoletos

- **Fuente · tipo:** PROMPT-3 §6.4 · S4 (H-12) · S2 (I-09). Tipo: Git.
- **Predecesoras:** T-4.4 (conteo ya recalculado); GF-5.
- **Acción quirúrgica:**
  ```bash
  $ grep -rn "HTTP plano\|122 políticas" bootstrap platform   → censar TODAS las apariciones
  ```

  Corregir cada una: el conteo final (el de T-4.4) y cualquier premisa de TLS de Vault ya corregida en T-1.6.

  Dejar el censo (fichero:línea → corrección aplicada) y el resultado (grep vacío) en la evidencia.
- **Verificación y compuerta:** Re-ejecución del grep sin resultados: cero apariciones de las cadenas obsoletas en TODO el árbol.
  El conteo citado en los comentarios coincide con el inventario de T-4.4 (única fuente de verdad del número).
- **Evidencia:** E-39 · evidencia/prompt3/fase6/E-39-censoh12.txt: grep antes/después + listado de correcciones fichero:línea.
- **Invariantes:** I-09
- **Rollback:** git revert de las ediciones de comentarios.

**COMPUERTA GF-6 — salida de Fase 6 (credenciales y auditoría)**  (bloqueante: no se avanza de fase sin pasar todos los criterios)

| **Nº** | **Criterio de salida** | **Verificación exigida** |
| --- | --- | --- |
| a | Roles PG por cliente; superusuario solo para el operador CNPG | E-36 |
| b | Acceso cruzado entre bases denegado con el rol del cliente | E-36 |
| c | ACL Redis por cliente o excepción documentada y rotada | E-37 |
| d | Auditoría de Vault en OpenSearch con rotación activa y Vault healthy | E-38 |
| e | grep de obsoletos vacío; conteo único y reproducible | E-39, E-29 |

## 11. Fase 7 — Verificación integral, gobernanza y cierre

La Fase 7 no añade configuración de plataforma: la produce de gobernanza y certificación. Ejecuta la matriz de aceptación por hallazgo con doble prueba, instala el control automatizado que impide la reaparición del problema (check-cnp-doors.py en CI) y cierra el plan con los PRs, el informe de aceptación y la verificación de despliegue desde cero. Sin esta fase, el plan no certifica nada: las fases 0 a 6 dejan el trabajo hecho; la 7 lo demuestra.

#### T-7.1 — Matriz de aceptación por hallazgo: 13/13 con doble prueba

- **Fuente · tipo:** PROMPT-3 §7.1 · S4 (los 13 hallazgos) · S5 (tabla 4 del informe de soluciones). Tipo: Runtime.
- **Predecesoras:** GF-6.
- **Acción quirúrgica:** Ejecutar la matriz de la Tabla 6 (una prueba positiva y una negativa por hallazgo, en el formato del prompt §7.1). El pod de prueba se crea sin reglas de identidad que lo amparen:
  ```bash
  $ kubectl run nettest --image=nicolaka/netshoot -n <ns-del-scope> --rm -it --restart=Never
  ```

  Registrar cada prueba con comando, salida y veredicto en el orden H-01..H-13. TODO debe pasar; un solo fallo devuelve el hallazgo a su tarea de origen (M2 indica cuál).

  La prueba H-02 incluye además la revisión RBAC exigida: lista de ServiceAccounts con permisos amplios en el scope y justificación de cada uno.
- **Verificación y compuerta:** 13 veredictos POSITIVO con evidencia literal; cero negativos sin corrección y re-ejecución.
  La matriz completa (E-40) es el insumo directo del informe de aceptación de T-7.3 (entregable 3 del prompt).
- **Evidencia:** E-40 · evidencia/prompt3/fase7/E-40-matriz-aceptacion.md: 13 hallazgos × doble prueba con comandos y salidas.
- **Invariantes:** Todos los aplicables: la matriz es la verificación final de I-01 a I-04.
- **Rollback:** No aplica (verificación). Un fallo reabre la tarea responsable según M2, nunca se registra como aceptado.

**Tabla 6. Matriz de aceptación por hallazgo (ejecución de T-7.1)**

| **ID** | **Prueba positiva** | **Prueba negativa** |
| --- | --- | --- |
| H-01 | cilium endpoint get en vault/external-secrets/postgres/redis: identidad con labels del pod; hubble muestra ESO→vault:8200 y gitlab→postgres:5432 con identidad de pod | nettest → vault:8200 denegado (cilium monitor: Policy denied, conexión no establece) |
| H-02 | ESO → apiserver funciona (ExternalSecrets Ready); RBAC revisado con lista de SAs amplios justificada | nettest → https://192.168.49.2:8443/healthz denegado |
| H-03 | ESO/VCO sincronizan; rol de Vault vinculado a los SAs correctos | Prueba negativa de red de H-01c (la puerta 8200 solo la abren las identidades listadas) |
| H-04 | Cada cliente conecta con su rol/credencial; TLS verificado (sslmode verify-full; TLS de Redis y RabbitMQ) | Acceso cruzado entre bases denegado (\c rechazado por privilegios) |
| H-05 | Tempo remote-write activo; Grafana consulta; receptor activo solo para los principals permitidos | POST a prometheus:9090/api/v1/write desde un pod sin permiso → denegado |
| H-06 | Cadena prometheus→alertmanager→mailpit entrega | POST a alertmanager:9093 denegado; SMTP desde un pod no listado → denegado |
| H-07 | port-forward del operador a hubble-ui funciona; relay solo accesible desde hubble-ui | nettest → hubble-ui denegado |
| H-08 | Las 16 rutas del gateway responden (código HTTP o login); cada UI conserva su autenticación de aplicación | Acceso directo desde un pod del scope a las UIs restringido por CNP de identidad |
| H-09 | PA default PERMISSIVE; accessLogFile visible en istio-proxy; AuthorizationPolicies presentes | nettest → redis:6379 denegado por la AuthorizationPolicy |
| H-10 | VCO con SA vault-config-operator en el pod spec; rol de Vault vinculado al SA nuevo | Censo de SAs default en el plano material vacío o justificado |
| H-11 | Escaneo de Trivy exitoso (descarga la DB); lista final de FQDNs documentada | Salida 443 hacia un dominio no listado denegada |
| H-12 | grep sin obsoletos; conteo de políticas coincide con el inventario real (script de conteo) | — (hallazgo documental: la negativa es el grep vacío) |
| H-13 | Entradas de auditoría de Vault en OpenSearch; rotación verificada; Vault healthy | — (hallazgo de evidencia: la negativa es la ausencia de hueco sin rotación) |

#### T-7.2 — Gobernanza: check-cnp-doors.py en CI y regla de nacimiento

- **Fuente · tipo:** PROMPT-3 §7.2 · S5 §7 (gobernanza) · S2 (I-01, I-02, I-04, I-09). Tipo: Gobernanza (Git + CI).
- **Predecesoras:** GF-6.
- **Acción quirúrgica:** Crear platform/ci/check-cnp-doors.py, ejecutable en CI y documentado. Comportamiento exigido:
  — Parsea TODAS las CNP/CCNP del repo (incluye documentos multiparte).

  — FAIL si: alguna regla abre puertos a fromEntities host/remote-node/cluster fuera de 03-probe-exceptions.yaml; existe fromCIDR 169.254.0.0/16; existen toPorts 15001/15008; existe ANY-PEER; existe toEntities cluster en políticas de workload; queda algún fichero *-required-from-enrollment.

  — WARN si: un workload con sonda httpGet/tcpSocket no tiene excepción de sonda.

  — Imprime el inventario (nº de CNP/NP/CCNP) para la actualización de H-12.

  Documentar la regla de nacimiento en el README del repo: toda nueva CNP de identidad hacia un destino matriculado nace con su excepción de sonda y SIN puertas de host; toda excepción se documenta en el fichero de excepciones con fecha y motivación.
- **Verificación y compuerta:**
  ```bash
  $ python3 platform/ci/check-cnp-doors.py   → exit 0 (sin FAIL) e inventario impreso
  ```

  Inyección de prueba: introducir temporalmente una regla host prohibida en una rama y verificar que el CI falla (prueba del propio control).

  El inventario impreso coincide con el conteo citado en cilium-values.yaml (I-09).
- **Evidencia:** E-41 · evidencia/prompt3/fase7/E-41-cnpdoors.txt: salida en verde + prueba de inyección que FAILea + entrada de README.
- **Invariantes:** I-01, I-02, I-04, I-09 (automatizados de forma permanente)
- **Rollback:** No aplica (control aditivo de gobernanza; su retiro sería una decisión de PR explícita y visible).

#### T-7.3 — Cierre: PRs, informe de aceptación y despliegue desde cero

- **Fuente · tipo:** PROMPT-3 §7.3 · S3 (entregables) · S2 (I-10). Tipo: Git.
- **Predecesoras:** T-7.1 (13/13) y T-7.2 (CI en verde).
- **Acción quirúrgica:** Mezclar los PRs de las fases (PR-1 a PR-5, convención de §3.3) con su evidencia adjunta.
  Redactar el informe de aceptación por hallazgo (H-01..H-13): resultado, evidencia asociada y tarea que lo cerró (usa M2 como índice y E-40 como fuente).

  Verificar el despliegue desde cero (I-10): recrear el clúster (recreate del entorno de un nodo) y desplegar el repositorio completo con ArgoCD sin pasos manuales no documentados; los pods deben nacer ya con sidecar (labels de inyección) y las compuertas de sonda/xDS deben pasar en el arranque.

  Cierre documental: git diff --stat final coherente con las fases; sin ficheros *-required-from-enrollment en el árbol.
- **Verificación y compuerta:** Recreate del clúster despliega y llega a Healthy sin intervención manual (I-10 verificado en runtime, no declarado).
  El informe de aceptación referencia E-01..E-42 de forma navegable.

  Criterios de aceptación del prompt verificados punto a punto (M4) y DoD 18/18 (§16).
- **Evidencia:** E-42 · evidencia/prompt3/fase7/E-42-cierre.txt: log del despliegue desde cero + informe de aceptación + diff --stat final.
- **Invariantes:** I-07, I-10
- **Rollback:** R-01 (rollback total del plan) si el despliegue desde cero revelara un paso manual oculto: documentarlo como deuda y re-ejecutar el recreate.

**COMPUERTA GF-7 — salida de Fase 7 (certificación)**  (bloqueante: no se avanza de fase sin pasar todos los criterios)

| **Nº** | **Criterio de salida** | **Verificación exigida** |
| --- | --- | --- |
| a | Matriz de aceptación 13/13 con doble prueba registrada | E-40 |
| b | check-cnp-doors.py en CI en verde, con prueba de inyección que falla y regla de nacimiento en README | E-41 |
| c | Informe de aceptación por hallazgo emitido y enlazado a evidencias | E-42 |
| d | Despliegue desde cero verificado (recreate sin pasos manuales) | E-42 |
| e | Definition of Done 18/18 | §16 |

## 12. Control transversal de invariantes (I-01..I-10)

Los diez invariantes del PROMPT-3 se verifican en cada fase y su violación es bloqueante. Este plan los custodia con tres capas: el diseño de las tareas (ninguna tarea puede violarlos por construcción salvo error), la verificación de runtime en las compuertas, y el control automatizado de CI que sobrevive al plan. La tabla indica, por invariante, dónde se impone, cómo se verifica y qué lo automatiza.

**Tabla 7. Invariantes: imposición, verificación y automatización**

| **Invariante** | **Impuesto por diseño** | **Verificación runtime** | **Automatización / cierre** |
| --- | --- | --- | --- |
| I-01 Ninguna puerta host salvo sondas | T-1.4: único fichero con fromEntities host; T-4.1 borra el peaje | T-4.2 cilium policy get: solo sonda + identidad | CI FAIL (T-7.2); T-7.1 H-01d |
| I-02 Sin 169.254/16, sin 15001/15008, sin toEntities cluster | T-4.1 elimina la fuente de todas | T-4.3 grep de clúster vacío | CI FAIL (T-7.2) |
| I-03 PROHIBIDO PeerAuthentication STRICT | T-5.4a: PA default PERMISSIVE explícita y documentada | kubectl get peerauthentication -A → 0 STRICT | T-7.1 H-09; webhooks vivos (T-3.8) |
| I-04 PROHIBIDO ANY-PEER; identidad, entidad o FQDN | T-5.2, T-5.5 sustituyen las reglas ANY | Pruebas negativas de cada regla | CI FAIL (T-7.2) |
| I-05 Sin re-enrollment, sin waypoints, sin SA default en plano material | T-1.5 retira el label ambient; ninguna tarea crea waypoints; T-5.6 SA dedicado | kubectl get ns -l istio.io/dataplane-mode → vacío; pod spec del VCO | Revisión de PR (labels en Git) + censo E-35; DoD |
| I-06 Jobs no inyectados | T-3.7: inject:false en plantillas | Jobs del scope completan (Complete) | E-23; revisión de PR de plantillas |
| I-07 Todo cambio en Git + evidencia runtime | Convención §3.3: comandos solo verifican/reinician | git log/PR diff coherente con fases | DoD ítem 17; E-42 |
| I-08 Solo añadir o restringir reglas existentes | T-5.1 añade; T-4.1 restringe/borra; ninguna tarea amplía | Revisión de diff por PR (obligatoria en el merge) | Revisión de PR; DoD |
| I-09 Conteo recalculado y veraz | T-4.4, T-6.4, T-1.6 | Script de conteo reproducible | CI imprime inventario (T-7.2); T-7.1 H-12 |
| I-10 Desplegable desde cero | Artefactos completos en Git; sin pasos manuales | Recreate del clúster (T-7.3) | DoD ítem 18; E-42 |

La lectura operativa de la tabla: los invariantes I-01, I-02, I-04 e I-09 quedan blindados de forma permanente por el CI (T-7.2); los I-03, I-05, I-06, I-07, I-08 e I-10 quedan custodiados por diseño de tarea, verificación de runtime y revisión de PR. Ningún invariante depende solo de la memoria del executor.

## 13. Restricciones del prompt: mecanismo de cumplimiento

El bloque RESTRICCIONES del PROMPT-3 delimita lo que el plan puede tocar. Cada restricción tiene aquí un mecanismo explícito: ninguna tarea del plan sale del alcance permitido, y las restricciones operativas se aplican en las compuertas.

**Tabla 8. Restricción → mecanismo de cumplimiento**

| **Restricción del prompt** | **Mecanismo en este plan** |
| --- | --- |
| Archivos permitidos: los citados en las fases y los nuevos de ambient-enrollment/, cilium/, ci/ y values/ES afectados; cualquier otro cambio se justifica en el PR | El campo «Acción» de las 45 fichas solo cita rutas de esa lista; el diff --stat de cada PR se audita contra ellas (T-7.3) |
| PROHIBIDO re-enrolar ambient, crear waypoints o usar SA default en el plano material | I-05: ninguna tarea crea waypoints ni re-añade el label; T-5.6 elimina el SA default del VCO y censura el plano material |
| PROHIBIDO PeerAuthentication STRICT | I-03: T-5.4 crea PERMISSIVE explícita; los webhooks vivos (T-3.8) son la prueba viva del requisito |
| PROHIBIDO ANY-PEER | I-04: T-5.2 y T-5.5 sustituyen las dos reglas ANY-PEER existentes; CI FAIL si reaparece |
| PROHIBIDO abrir puertos de aplicación a host/remote-node/cluster | I-01: T-4.1 borra las 21 políticas del peaje; solo 03-probe-exceptions mantiene host, acotado a sondas |
| PROHIBIDO deshabilitar el default-deny de los 12 namespaces | T-4.1 borra exactamente los 21 ficheros del peaje; verificación explícita de las 12 NP default-deny intactas (E-26) |
| PROHIBIDO tocar argocd/kube-system/istio-system salvo lo citado | Alcance citado exacto: CNP hubble-ui (kube-system, T-5.3) y PA default (istio-system, T-5.4); ztunnel no se toca (T-1.1); ningún fichero de argocd |
| PROHIBIDO romper los flujos positivos; si una compuerta falla, revertir el lote y documentar | Regla de bloqueo §3.3 + rollback por lote en P-L + R-01; ninguna fase avanza con flujos rotos |
| Los comandos de reinicio/borrado son del plano de ejecución; lo duradero vive en Git | I-07: convención de commits/PRs (§3.3) y registro de evidencias (Anexo A) |

## 14. Riesgos y plan de rollback

### 14.1 Riesgos del flip y su mitigación

**Tabla 9. Riesgos, mitigación y disparador**

| **Riesgo** | **Mitigación prevista** | **Detección / disparador** |
| --- | --- | --- |
| Inyección bajo PSA baseline rechazada por istio-init | pilot.cni.enabled=true (T-1.1): la redirección la hace istio-cni, no el init container | C-1 (T-2.2): si aparece istio-init o PSA rechaza el pod, plan bloqueado hasta verificar el encadenamiento; 2 fallos → revert |
| Jobs que no terminan con sidecar | Exclusión de inyección en plantillas (T-3.7) o workaround quitquitquit documentado | Job en Error/pendiente: aplicar el workaround y re-ejecutar; si persiste, revisar la plantilla |
| Capacidad del nodo insuficiente | Cálculo de pre-flight (T-0.4) con holgura ≥ 20%; sizing degradado a 25m/32Mi | Pods Pending por recursos en cualquier lote: bajar sizing y recomputar antes de continuar |
| Webhooks de admisión inalcanzables inyectados | Mesh PERMISSIVE + TCP passthrough (I-03); verificación por webhook (T-3.8); escape documentado con inject:false | Timeouts de admisión o recursos de prueba rechazados: exceptuar el webhook y documentar |
| SSA no retira el label ambient con null | Procedimiento alternativo del prompt (T-1.5): aplicar el Namespace completo sin la clave (merge) y re-verificar | kubectl get ns sigue mostrando dataplane-mode tras el sync: aplicar el fallback y registrar el método usado |
| Flujo cruzado roto entre lotes | Orden obligatorio de lotes + compuerta de lote con flujos positivos; pruebas cruzadas diferidas al lote del segundo extremo | Compuerta e fallida: revertir el lote (R-01 parcial → total si la causa es el label) |

### 14.2 R-01: procedimiento de rollback total

El rollback del plan es total y en orden inverso, nunca parcial sin verificar: no se admite dejar el clúster en un estado mixto. El procedimiento parte de la etiqueta pre-prompt3-<fecha> (E-01) como estado conocido y bueno.

- Paso 1: revertir los commits en orden inverso (PR-5 → PR-4 → PR-3 → PR-2 → PR-1, terminando por el commit 1a del canary), con git revert y sync de ArgoCD en cada paso.
- Paso 2: verificar que las labels de los namespaces vuelven a istio.io/dataplane-mode=ambient y que istio-injection desaparece (kubectl get ns -o jsonpath).
- Paso 3: reiniciar los workloads del scope (rollout restart por namespace, en cualquier orden; los STS de operador se recrean por su operador) para que los pods vuelvan a ser capturados por ambient.
- Paso 4: verificar que los flujos positivos vuelven (la lista de pruebas positivas de M4: ESO/VCO→Vault, clientes→PG/Redis, cadena de alertas, gateway→16 rutas).
- Paso 5: verificar que las puertas de host se restauran SOLO porque se volvió al estado anterior (es el estado H-01 documentado, aceptado como riesgo conocido mientras dure la ventana de rollback); registrar la ventana y la causa raíz.
- Paso 6: bloquear la re-ejecución del plan hasta documentar la causa raíz del rollback en el PR de re-apertura.

> **Disparadores de rollback:** (1) compuerta C-1 fallida dos veces (inyección PSA incompatible); (2) flujo positivo crítico roto tras dos intentos de corrección en cualquier lote (especialmente ESO/VCO→Vault o clientes→PostgreSQL); (3) Vault unhealthy por cualquier causa derivada del plan; (4) webhook de admisión caído sin escape inject:false efectivo; (5) el despliegue desde cero revela pasos manuales no documentados que invalidan I-10.

## 15. Matrices de trazabilidad y cobertura total (M1-M6)

Las seis matrices de esta sección son el censo que demuestra la cobertura. M1 recorre el PROMPT-3 sección a sección; M2 los 13 hallazgos; M3 los 35 artefactos del Anexo A del informe de soluciones; M4 los criterios de aceptación; M5 los cuatro entregables; M6 las verificaciones de runtime que la evaluación dejó pendientes. Cada fila tiene tarea asignada: es la prueba formal de que no queda ningún punto suelto.

### 15.1 M1 — Puntos del PROMPT-3 → tareas

**Tabla 10. Censo del PROMPT-3 (todas las secciones y subpuntos)**

| **Punto del prompt** | **Tarea(s)** | **Cierre / evidencia** |
| --- | --- | --- |
| CONTEXTO (hechos verificados) | Todas las fichas citan su hallazgo | M2 por hallazgo |
| DECISIÓN: opción C, flip completo | T-0.5, T-1.1, T-1.5 | GF-0/GF-1; ztunnel intacto (T-1.1) |
| DECISIÓN: waypoints obsoletos, ambient sin enrolados | Ninguna tarea crea waypoints ni re-enrola | I-05 + CI (T-7.2) |
| INVARIANTES I-01..I-10 | §12 (tabla 9) | T-7.2 + DoD |
| 0.1 Etiquetar estado actual | T-0.1 | E-01 |
| 0.2 Línea base de identidad | T-0.2 | E-02 |
| 0.3 Inventario de sondas | T-0.3 | E-03 |
| 0.4 Capacidad | T-0.4 | E-04 |
| 0.5 Compatibilidad PSA↔istio-cni | T-0.5 | E-05 (bloqueante) |
| 1.1 istiod-values (CNI, accessLogFile, holdApp, sizing) | T-1.1 | E-06 |
| 1.2 Sizing por workload | T-1.2 | E-07 |
| 1.3 CCNP istiod-xds-allow | T-1.3 | E-08 + C-4 |
| 1.4 Excepciones de sonda | T-1.4 | E-09 + C-2 |
| 1.5 Transición de labels (SSA) | T-1.5 | E-10 |
| 1.6 Cabecera H-12 | T-1.6 | E-11 |
| 1.7 Commits 1a/1b | T-1.7, T-2.6 | PR-1 |
| 2.1 Sync + restart notifications | T-2.1 | E-12 |
| 2.2 COMPUERTA C-1 (inyección PSA) | T-2.2 | E-12 |
| 2.3 COMPUERTA C-2 (sondas) | T-2.3 | E-13 |
| 2.4 COMPUERTA C-3 (flujos) | T-2.4 | E-14 |
| 2.5 COMPUERTA C-4 (xDS) | T-2.5 | E-15 |
| 2.6 Commit 1b | T-2.6 | E-16 |
| 3.1 Flip por lotes (orden L1-L7) | T-3.0 a T-3.6 | E-17..E-22 |
| 3.2 COMPUERTA por lote | P-L (en T-3.0) | E-17..E-22 |
| 3.3 Jobs y webhooks | T-3.7, T-3.8 | E-23, E-24 |
| 3.4 Censo final de pods | T-3.9 | E-25 |
| 4.1 Borrar enrollment + baseline | T-4.1 | E-26 |
| 4.2 Verificar 0 puertas host | T-4.2 | E-27 |
| 4.3 grep 15001/15008/169.254 vacío | T-4.3 | E-28 |
| 4.4 Recalcular conteo | T-4.4 | E-29 |
| 5.1 Prometheus 9090 (H-05) | T-5.1 | E-30 |
| 5.2 Mailpit por puertos (H-06) | T-5.2 | E-31 |
| 5.3 CNP hubble-ui (H-07) | T-5.3 | E-32 |
| 5.4 PA + APs (H-09) | T-5.4 | E-33 |
| 5.5 Trivy toFQDNs (H-11) | T-5.5 | E-34 |
| 5.6 SA de VCO (H-10) | T-5.6 | E-35 |
| 6.1 Roles PostgreSQL (H-04) | T-6.1 | E-36 |
| 6.2 ACL Redis (H-04) | T-6.2 | E-37 |
| 6.3 Sidecar auditoría Vault (H-13) | T-6.3 | E-38 |
| 6.4 Censo comentarios (H-12) | T-6.4 | E-39 |
| 7.1 Matriz de aceptación | T-7.1 | E-40 (13/13) |
| 7.2 check-cnp-doors.py + regla de nacimiento | T-7.2 | E-41 |
| 7.3 Cierre con PRs e informe | T-7.3 | E-42 |
| RESTRICCIONES | §13 (tabla 10) | Auditoría de diffs en cada PR |
| CRITERIOS DE ACEPTACIÓN | M4 (tabla 14) | GF-7 + DoD |
| ROLLBACK | R-01 (§14.2) | Disparadores §14.2 |
| ENTREGABLES 1-4 | M5 (tabla 15) | GF-7 |

### 15.2 M2 — Hallazgos H-01..H-13 → tareas y prueba de cierre

**Tabla 11. Censo de hallazgos: solución, tareas y verificación final**

| **ID** | **Solución (informe de soluciones)** | **Tareas** | **Cierre (T-7.1)** |
| --- | --- | --- | --- |
| H-01 CRÍTICO | Flip completo; cierre del peaje; excepciones de sonda acotadas; control de gobernanza | T-1.1, T-1.4, T-1.5, T-2.1..2.6, T-3.0..3.6, T-4.1..4.3, T-7.2 | Identidad de pod en endpoint get + negativa a vault:8200 + CI |
| H-02 IMPORTANTE | Egress de Cilium vuelve a evaluarse; CCNP istiod-xds; auditoría RBAC | T-1.3, T-4.1, T-7.1 (prueba y revisión RBAC) | nettest→apiserver denegado; ESO→apiserver funciona |
| H-03 CRÍTICO | Puerta de red cerrada por identidad; autenticación de Vault como barrera viva; SA dedicado | T-4.1 (peaje), T-5.6 | Negativa de red + ESO/VCO Ready + rol vinculado |
| H-04 IMPORTANTE | Credenciales por cliente en PostgreSQL y Redis; TLS nativo | T-6.1, T-6.2 | Cada cliente con su rol; acceso cruzado denegado |
| H-05 IMPORTANTE | 9090 restringido por identidad a Tempo, Grafana y Kiali | T-5.1 | POST no autorizado denegado; Tempo escribe; Grafana consulta |
| H-06 IMPORTANTE | 9093 restringido a Prometheus; SMTP de Mailpit acotado a los emisores | T-5.2 | POST denegado; cadena prometheus→alertmanager→mailpit OK |
| H-07 IMPORTANTE | CNP de hubble-ui solo accesible por host (port-forward) | T-5.3 | Pod de prueba denegado; port-forward funciona |
| H-08 MENOR | Reglas de identidad del gateway a las UIs; autenticación de aplicación | T-3.6 (censo de rutas); CNP de UIs existentes (I-08: no tocar) | 16 rutas responden; acceso directo denegado |
| H-09 IMPORTANTE | PA PERMISSIVE explícita; accessLogFile; APs L4 en redis y rabbitmq | T-1.1, T-5.4 | 0 STRICT; logs visibles; negativa en redis:6379 |
| H-10 IMPORTANTE | SA dedicado para VCO; censo de SA default | T-5.6 | Pod con SA correcto; rol vinculado; censo vacío |
| H-11 MENOR | Salida de Trivy acotada a FQDNs | T-5.5 | Escaneo exitoso; 443 no listado denegado |
| H-12 MENOR | Comentarios actualizados y conteo recalculado | T-1.6, T-4.4, T-6.4 | grep sin obsoletos; conteo coincide |
| H-13 MENOR | Auditoría de Vault en OpenSearch con rotación | T-6.3 | Entradas en k8s-logs; Vault healthy |

### 15.3 M3 — Artefactos del Anexo A del informe de soluciones → tareas

**Tabla 12. Censo de artefactos (9 modificar, 5 crear, 21 eliminar)**

| **Acción** | **Artefacto (ruta relativa a k8s/)** | **Tarea** | **Verificación** |
| --- | --- | --- | --- |
| Modificar | platform/components/service-mesh/istio/istiod-values.yaml | T-1.1, T-1.2 | E-06 + C-4 |
| Modificar | platform/config/ambient-enrollment/namespaces-add-ambient-labels.yaml | T-1.5, T-1.6 | E-10, E-11 |
| Modificar | platform/config/prometheus-stack/prometheus-scrape-network-policy.yaml | T-5.1 | E-30 |
| Modificar | platform/config/mailpit/mailpit-network-policy.yaml | T-5.2 | E-31 |
| Modificar | platform/components/security/trivy/trivy-network-policy.yaml | T-5.5 | E-34 |
| Modificar | platform/components/secrets-manager/vault-config-operator/values.yaml | T-5.6 | E-35 |
| Modificar | platform/config/vault-config-operator/bootstrap-sync/*.yaml (policy, kubernetes-auth-role, secret-engine-mount, vault-audit) | T-5.6 | E-35 |
| Modificar | platform/components/secrets-manager/vault/vault-values.yaml | T-6.3 | E-38 |
| Modificar | bootstrap/00-cilium/cilium-values.yaml (comentario y conteo) | T-4.4, T-6.4 | E-29, E-39 |
| Crear | platform/config/ambient-enrollment/02-istiod-xds-allow-ccnp.yaml | T-1.3 | E-08 + C-4 |
| Crear | platform/config/ambient-enrollment/03-probe-exceptions.yaml | T-1.4 | E-09 + C-2 |
| Crear | platform/config/ambient-enrollment/04-mesh-security.yaml (PA y APs) | T-5.4 | E-33 |
| Crear | platform/config/cilium/hubble-ui-network-policy.yaml | T-5.3 | E-32 |
| Crear | platform/ci/check-cnp-doors.py | T-7.2 | E-41 |
| Eliminar | platform/config/ambient-enrollment/*-network-policy-required-from-enrollment.yaml (20 ficheros: vault, vault-config-operator, postgres, redis, redis-insight, rabbitmq, prometheus-stack, opensearch, fluent-bit-collector, tempo, kiali, headlamp, jenkins, sonarqube, nexus, gitlab, mailpit, cert-manager, trivy, external-secrets) | T-4.1 | E-26, E-27 |
| Eliminar | platform/config/ambient-enrollment/ambient-dataplane-baseline-ccnp.yaml | T-4.1 | E-28 |

Además de los artefactos del Anexo A, el plan crea los artefactos secundarios que el prompt cita en sus fases: los ExternalSecrets nuevos de PostgreSQL por cliente (T-6.1), las rutas KV nuevas de Vault (T-6.1, T-6.2), el Job de creación de roles (T-6.1), los patches de sizing (T-1.2), las anotaciones inject:false en plantillas de Jobs (T-3.7), la regla de nacimiento en el README (T-7.2) y el informe de aceptación (T-7.3). Todos quedan dentro de los «nuevos permitidos» de la restricción de alcance.

### 15.4 M4 — Criterios de aceptación del prompt → verificación

**Tabla 13. Criterios de aceptación (bloque final del prompt)**

| **Criterio** | **Dónde se verifica** | **Evidencia** |
| --- | --- | --- |
| Todos los workloads del scope 2/2 (salvo excepciones documentadas) | T-3.9 (censo) | E-25 |
| cilium endpoint get: identidad de pod en vault, postgres, redis, external-secrets | T-4.2 + T-7.1 H-01a | E-27, E-40 |
| hubble observe --since 5m: flujos del plano material con identidad de pod | Compuerta c de P-L en cada lote | E-17..E-22 |
| cilium monitor: 0 drops de sondas; drops solo en pruebas negativas | C-2 + P-L d + T-7.1 | E-13, E-40 |
| Negativas: nettest → vault:8200, apiserver, alertmanager:9093, redis:6379, hubble-ui | T-7.1 (matriz 13/13) | E-40 |
| Positivas: ESO/VCO→Vault; GitLab/Sonar/Nexus/pgAdmin→PostgreSQL; GitLab/Insight→Redis; Prometheus→Alertmanager→Mailpit; Grafana/Kiali→Prometheus; Tempo→Prometheus; gateway→16 rutas | L2/L4/L5 (flujos por lote) + T-7.1 | E-17, E-19, E-20, E-40 |
| Istio: 0 PA STRICT; PA default PERMISSIVE; accessLogFile activo; APs presentes; pilot.cni.enabled=true; 0 pods con istio-init | T-5.4, T-1.1, C-1 | E-33, E-06, E-12 |
| Gobierno: check-cnp-doors.py pasa; conteo actualizado | T-7.2, T-4.4 | E-41, E-29 |
| Repo: git diff --stat coherente; sin ficheros *-required-from-enrollment | T-7.3, T-4.1 | E-42, E-26 |

### 15.5 M5 — Entregables del prompt → tareas

**Tabla 14. Los cuatro entregables**

| **Entregable** | **Producción** | **Soporte** |
| --- | --- | --- |
| 1. Commits/PRs por fase con los ficheros citados | PR-1 a PR-5 (§3.3) | Diff auditado contra las 45 fichas; auditoría de alcance (§13) |
| 2. Evidencia de ejecución: salidas de compuertas y de la matriz 7.1 | E-01..E-42 (Anexo A) | Convención de archivo §3.3; adjuntos al PR de cada fase |
| 3. Informe de aceptación por hallazgo (H-01..H-13) con evidencia asociada | T-7.3 | Fuente: E-40; índice: M2 |
| 4. check-cnp-doors.py funcionando y documentado | T-7.2 | Prueba de inyección que FAILea + README con regla de nacimiento |

### 15.6 M6 — Verificaciones de runtime pendientes (Anexo B de la evaluación) → cierre

**Tabla 15. Las seis comprobaciones que la evaluación dejó pendientes**

| **Comprobación pendiente (Anexo B)** | **Hallazgo** | **Tarea que la cierra** | **Momento** |
| --- | --- | --- | --- |
| cilium monitor durante un flujo hacia vault:8200 | H-01 | T-0.2 (antes: host→pod) y C-3/T-4.2 (después: identidad de pod) | Fase 0 y Fases 2-4 |
| Pod ambient → endpoint de salud del apiserver | H-02 | T-7.1 H-02 (negativa con nettest; positiva con ESO) | Fase 7 |
| POST al receptor remote-write de Prometheus desde un pod sin permiso | H-05 | T-7.1 H-05 | Fase 7 |
| Conexión a hubble-ui:80 desde un pod ambient | H-07 | T-5.3 (negativa) + port-forward (positiva) | Fase 5 |
| Lectura del rol vault-config-operator en Vault | H-10 | T-5.6 (vault read del rol) | Fase 5 |
| cilium endpoint get de un pod: identidad vigente | H-01 | T-0.2 (línea base) + compuerta b de P-L (después) | Fase 0 y Fase 3 |

## 16. Definition of Done: certificación del 100%

La certificación final se emite solo con los 18 ítems siguientes verificados con comando o artefacto. Cada ítem cita su fuente: es la re-verificación de cierre de las reglas R1-R7.

**Tabla 16. Checklist de certificación**

| **Nº** | **Ítem de certificación** | **Fuente** | **Prueba** |
| --- | --- | --- | --- |
| 1 | Compuertas GF-0..GF-7 pasadas y registradas | S1 (prompt, fases) | E-01..E-42 |
| 2 | 45 tareas completadas; ninguna con evidencia pendiente | S1 | Anexo A completo |
| 3 | Matriz de aceptación 13/13 con prueba positiva Y negativa | S4, §7.1 del prompt | E-40 |
| 4 | Cero pods del scope con 1 contenedor fuera de excepciones documentadas | Criterio de aceptación | E-25 |
| 5 | Cero reglas host→puerto de aplicación; solo sondas de 03-probe-exceptions | I-01, H-01 | E-27 + CI |
| 6 | grep 15001/15008/169.254 vacío en el clúster y en el repo | I-02, H-01 | E-28 + CI |
| 7 | Sin ficheros *-required-from-enrollment; kustomization coherente | §4.1 del prompt | E-26 + git diff |
| 8 | 12 NetworkPolicy default-deny intactas | Restricción del prompt | E-26 |
| 9 | 0 PeerAuthentication STRICT; PA default PERMISSIVE; accessLogFile activo; APs presentes | I-03, H-09 | E-33 |
| 10 | 0 pods con istio-init; pilot.cni.enabled=true operativo | Decisión C, C-1 | E-12, E-06 |
| 11 | VCO con SA vault-config-operator; rol de Vault vinculado; censo de SA default vacío o justificado | I-05, H-10 | E-35 |
| 12 | Roles PG por cliente y ACL Redis; acceso cruzado denegado | H-04 | E-36, E-37 |
| 13 | Auditoría de Vault en OpenSearch, rotada y con Vault healthy | H-13 | E-38 |
| 14 | Las 16 rutas del gateway responden; UIs con autenticación de aplicación | H-08 | E-22, E-40 |
| 15 | check-cnp-doors.py en CI en verde y con regla de nacimiento en README | §7.2 del prompt | E-41 |
| 16 | Conteo de políticas recalculado, reproducible y citado; grep de obsoletos vacío | I-09, H-12 | E-29, E-39 |
| 17 | Todo cambio duradero en Git; git diff --stat coherente con las fases | I-07, entregables | E-42 |
| 18 | Repositorio desplegable desde cero (recreate verificado sin pasos manuales) | I-10, entregable | E-42 |

Con los 18 ítems en verde, el plan certifica el 100% del cumplimiento de los objetivos del PROMPT-3 y de las dos documentaciones: todos los puntos tuvieron tarea, todas las tareas tuvieron fuente, todas las compuertas pasaron y todos los hallazgos quedaron cerrados con doble prueba. Cualquier ítem en rojo devuelve el plan a la tarea responsable indicada por las matrices, no al reinicio del plan.

## Anexo A. Registro maestro de evidencias (E-01..E-42)

Toda evidencia se archiva bajo evidencia/prompt3/fase<N>/ con salida literal de comando, fecha y SHA del commit vigente, y se adjunta al PR de su fase. Este registro es el entregable 2 del prompt.

**Tabla 17. Registro de evidencias**

| **ID** | **Tarea** | **Contenido exigido** |
| --- | --- | --- |
| E-01 | T-0.1 | Tag pre-prompt3-<fecha> y SHA del punto de partida |
| E-02 | T-0.2 | Línea base de identidad (cilium endpoint get + hubble observe) por componente material |
| E-03 | T-0.3 | Inventario de sondas de los 11 namespaces con clasificación httpGet/tcpSocket vs exec |
| E-04 | T-0.4 | Cálculo de capacidad: allocatable, overhead del proxy, holgura ≥ 20% |
| E-05 | T-0.5 | istio-cni Ready + campo pilot.cni del chart verificado (helm show values) |
| E-06 | T-1.1 | Diff de istiod-values + verificación de cada campo contra el chart |
| E-07 | T-1.2 | Sizing por workload (parejas request/límite) y excepciones justificadas |
| E-08 | T-1.3 | Label y puerto reales de istiod + fichero de la CCNP xDS |
| E-09 | T-1.4 | Puertos de sonda por namespace (origen E-03) y fichero final de excepciones |
| E-10 | T-1.5 | jsonpath de labels de los 11 namespaces tras el sync + método SSA empleado |
| E-11 | T-1.6 | Cabecera del fichero de labels antes/después (premisa TLS real) |
| E-12 | T-2.1/T-2.2 | C-1: pods 2/2 sin istio-init bajo PSA baseline |
| E-13 | T-2.3 | C-2: pods Ready, 0 drops de sonda en 5 min |
| E-14 | T-2.4 | C-3: handshake SMTP + flujos con identidad de pod (contraste con E-02) |
| E-15 | T-2.5 | C-4: log del istio-proxy con conexión xDS a istiod:15012 |
| E-16 | T-2.6 | Labels de los 11 namespaces tras el commit 1b (0 ambient) |
| E-17 | T-3.1 | L2 monitoring: compuerta a-e + alerta de extremo a extremo |
| E-18 | T-3.2 | L3 data-services: compuerta a-e + operadores reconciliando |
| E-19 | T-3.3 | L4 security+secrets-manager: compuerta a-e + ExternalSecrets Ready |
| E-20 | T-3.4 | L5 repositories+devops-tools: compuerta a-e + pruebas de humo de clientes |
| E-21 | T-3.5 | L6 cert-manager: compuerta a-e + admisión de recurso de prueba |
| E-22 | T-3.6 | L7 headlamp+kiali-operator+microservices: compuerta a-e + censo de las 16 rutas |
| E-23 | T-3.7 | Jobs: plantillas anotadas, Jobs completando, soporte de anotación del operador Trivy |
| E-24 | T-3.8 | Webhooks: configuraciones presentes, pods Ready, recursos de prueba admitidos |
| E-25 | T-3.9 | Censo final de pods con excepciones justificadas |
| E-26 | T-4.1 | Diff de los 21 borrados + recuento de las 12 default-deny intactas |
| E-27 | T-4.2 | Política efectiva por destino material: solo sonda + identidad |
| E-28 | T-4.3 | grep 15001/15008/169.254 vacío con fecha y SHA |
| E-29 | T-4.4 | Inventario recalculado + comentario final de cilium-values.yaml |
| E-30 | T-5.1 | Reglas añadidas a 9090 + métricas RED de Tempo + consulta de Grafana |
| E-31 | T-5.2 | Mailpit: entrega de alerta + prueba negativa denegada |
| E-32 | T-5.3 | hubble-ui: port-forward OK + acceso de pod denegado |
| E-33 | T-5.4 | PA PERMISSIVE + APs con prueba positiva y negativa + logs de acceso |
| E-34 | T-5.5 | Trivy: escaneo exitoso + 443 no listado denegado + lista final de FQDNs |
| E-35 | T-5.6 | VCO con SA nuevo + rol vinculado + censo de SA default del plano material |
| E-36 | T-6.1 | Roles PG: Job ejecutado + conexiones por rol + acceso cruzado denegado |
| E-37 | T-6.2 | ACL Redis: usuarios por cliente + patrón cruzado denegado + excepciones |
| E-38 | T-6.3 | Auditoría en OpenSearch + rotación + Vault healthy |
| E-39 | T-6.4 | Censo H-12: grep antes/después + correcciones fichero:línea |
| E-40 | T-7.1 | Matriz de aceptación 13/13 con doble prueba (comandos y salidas) |
| E-41 | T-7.2 | CI en verde + prueba de inyección que FAILea + entrada de README |
| E-42 | T-7.3 | Despliegue desde cero + informe de aceptación + diff --stat final |

## Anexo B. Camino crítico y orden de dependencias

El camino crítico del plan es estrictamente secuencial en las fases y en los lotes; los paralelismos son acotados y están listados al final. La cadena obligatoria es la siguiente:

**Tabla 18. Cadena de dependencias del camino crítico**

| **Paso** | **Bloque** | **Depende de** |
| --- | --- | --- |
| 1 | T-0.1 (tag y SHA) | — |
| 2 | T-0.2, T-0.3, T-0.4, T-0.5 (paralelas) | T-0.1 |
| 3 | GF-0 | Paso 2 completo |
| 4 | T-1.1..T-1.7 (preparación Git de Fase 1) | GF-0 |
| 5 | GF-1 | Paso 4 |
| 6 | T-2.1 → C-1 → C-2 → C-3 → C-4 → T-2.6 (secuencia interna estricta) | GF-1 |
| 7 | GF-2 | Paso 6 |
| 8 | L2 (T-3.1) → L3 (T-3.2) → L4 (T-3.3) → L5 (T-3.4) → L6 (T-3.5) → L7 (T-3.6), cada uno con su compuerta de lote | GF-2 y lote anterior |
| 9 | T-3.7, T-3.8 (durante sus lotes) y T-3.9 (censo) | Paso 8 |
| 10 | GF-3 | Paso 9 |
| 11 | T-4.1 → T-4.2 → T-4.3 → T-4.4 | GF-3 |
| 12 | GF-4 | Paso 11 |
| 13 | T-5.1..T-5.6 (entre sí independientes; mismo PR-3) | GF-4 (recomendado) o GF-3 |
| 14 | GF-5 | Paso 13 |
| 15 | T-6.1..T-6.4 (T-6.1 requiere T-3.7) | GF-5 |
| 16 | GF-6 | Paso 15 |
| 17 | T-7.1 → T-7.2 → T-7.3 (T-7.2 puede prepararse en paralelo con T-7.1) | GF-6 |
| 18 | GF-7 y certificación DoD 18/18 | Paso 17 |

Paralelismos permitidos: las cuatro tareas de medición de la Fase 0 entre sí; la preparación de ficheros Git de una fase posterior mientras la anterior pasa sus compuertas (nunca su sync); T-1.6 y T-1.2 dentro de la Fase 1; T-7.2 durante T-7.1. Paralelismos prohibidos: los lotes entre sí (orden obligatorio L2→L7), el sync de la Fase 4 antes de GF-3, y cualquier avance de fase con compuerta pendiente.

Con esta cadena, el plan es ejecutable por un operador único con un clúster recreable de un nodo, y auditable por un revisor que solo tenga el repositorio y el árbol de evidencias.


---

## Anexo C. Registro de ejecución — estado al 18 de diciembre de 2026

Este anexo separa lo **completado en Git** (auditable en el repo) de lo
**pendiente de runtime** (ningún comando contra el clúster se ejecutó en esta
sesión; todas las compuertas GF-* y la matriz de aceptación H-* siguen
pendientes de evidencia).

**Tabla 19. Estado por fase**

| **Fase** | **Hecho en Git** | **Pendiente** |
| --- | --- | --- |
| Fase 0 | Tag `pre-prompt3-20261218` sobre `8e3071d` | T-0.2..T-0.5 (línea base, inventario de sondas y SAs): sin runtime |
| Fase 1 | `istiod-values.yaml` (cni.enabled, recursos pilot/proxy, accessLogFile, holdUntilProxy) · `02-istiod-xds-allow-ccnp.yaml` (selector `app: istiod` **VERIFICADO** upstream 1.32.1) · `03-probe-exceptions.yaml` · labels de los 11 ns a `istio-injection=enabled` | T-1.2 sizing: **deferido** (requiere `kubectl top` runtime). Puertos de sonda parcialmente verificados en Git; inventario E-03 pendiente |
| Fase 2/3 | — | Todo el flip runtime (canary C-1..C-4, lotes L2-L7, reinicios, censo): **sin ejecutar** |
| Fase 4 | Eliminados los 21 ficheros del peaje (baseline + 20 `*-required-from-enrollment`) · kustomization de ambient-enrollment actualizado (02, 03, labels, 04) · comentarios stale de postgres/fluent-bit corregidos | Sync de la Fase 4 y verificación 4.3 (grep 15001/15008/169.254 en clúster): **sin ejecutar** — las políticas borradas siguen activas en runtime hasta el sync |
| Fase 5 | `prometheus-scrape-network-policy.yaml` (+Grafana/+Tempo) · `hubble-ui-network-policy.yaml` (host→8081 **VERIFICADO upstream**: pods `k8s-app=hubble-ui`, containerPort 8081 en cilium 1.20.5 — versión fijada por bootstrap.sh) · VCO corregido: el chart 1.0.7 **no expone `serviceAccount`** — `manager.yaml` hardcodea `vault-config-operator-controller-manager`; binding de Vault y los 4 bootstrap-sync ligados a ese SA real (campo muerto retirado de values) | Políticas runtime pendientes; el SA `vault-config-operator-controller-manager` ya lo crea el chart en el mismo sync |
| Fase 6 | GitLab→`secret/data/platform/databases/gitlab` (ES x2 + seed en `bootstrap.sh`) · **Vault audit-shipper**: `server.extraContainers` y claim `audit` verificados en el tgz vault-helm 0.35.0 · **Redis ACL IMPLEMENTADO** (corrección: el chart 0.16.9 **sí** expone `acl.secret.secretName` — verificado en el tgz): `redis-acl-es.yaml` compone `user.acl` (default + gitlab + redis-insight) desde `databases/redis`; `ensure_key` en bootstrap.sh crea las claves per-client sin rotar las existentes · **GitLab migrado** a usuario `gitlab` (global.redis.user verificado en chart 10.6.3; ES lee property `gitlab`) · **Rotación pendiente**: la contraseña GitLab de PostgreSQL requiere rotación coordinada con el rol `gitlab` del Job init | Rollout de Vault (StatefulSet) · sync de redis con el nuevo Secret/CR · reconfig manual de Redis Insight a su usuario tras recreate (config en emptyDir) |
| Fase 7 | `platform/ci/check-cnp-doors.py` (FAIL/WARN/inventario según spec 7.2; excepción host endurecida: toPorts obligatorio + 8081 único en hubble-ui; WARN de sondas implementado sobre texto crudo) · barrido de comentarios ambient stale (wrappers ArgoCD 121/200, VCO CNP, sonarqube/kiali values, istio-monitors, kustomization istio) | **Sin Python local** — el check no se ejecutó; requiere CI. Matriz 7.1 completa pendiente de runtime |

**Bloqueos/abordajes abiertos registrados:**

- `03-probe-exceptions.yaml`: verificados en Git mailpit 8025+8080 (auth sidecar), redis-insight 8080 (auth-proxy), prometheus/alertmanager 9080 (auth-proxy), pgadmin→80 (chart runix). Resto derivado de defaults de chart — auditar contra `kubectl get` de probes antes del flip (E-03 runtime).
- `04-mesh-security.yaml`: selector redis corregido a `app: redis`+`redis_setup_type: standalone` (alineado con la CNP del componente); selectors rabbitmq/redis consistentes con sus CNPs. Principals gitlab-webservice/sidekiq/migrations/toolbox tienen respaldo Git (nombres referenciados en gitlab-network-policy/kustomization); redis-operator, prometheus SA y redis-insight quedan pendientes de existencia runtime.
- Jobs e inyección (I-06): se optó por exclusión mesh-side — `pilot.sidecarInjectorWebhook.neverInjectSelector` (verificado upstream 1.32.1) con `batch.kubernetes.io/job-name Exists` excluye TODOS los Jobs sin tocar componentes. Retiradas las anotaciones `inject:false` de `postgres-app-init-job.yaml` y `prometheus-stack-admission-hook-patch.yaml`; workarounds documentados de nexus/trivy quedan cubiertos. Runtime: verificar el ConfigMap `istio-sidecar-injector` tras sync y que los Jobs corren sin `istio-proxy`.
- `k8s/apps/microservices/server/auth-server`: modificación previa no relacionada con este prompt (sin tocar).
- Vault audit-shipper: `server.extraContainers` y volumen `audit` (volumeClaimTemplate de auditStorage) verificados en vault-helm 0.35.0; comportamiento de tail/fluent-bit pendiente de runtime.
- Redis ACL: `acl.secret` implementado (chart 0.16.9 verificado en el tgz). `redis-acl-es.yaml` compone `user.acl` (default + gitlab + redis-insight) y **fusiona** el antiguo `redis-es.yaml` (borrado): el Secret `redis-acl` lleva además la key `password` suelta que consume `redisStandalone.redisSecret` (operator/exporter, sin campo username → credencial de infra). **GitLab migrado** a `global.redis.user: gitlab` (verificado upstream 10.6.3) + ES apunta a property `gitlab`. Pendientes: operator OT monte `user.acl` en runtime; reconfig manual de Redis Insight a su usuario tras recreate.
- Limpieza manual (usuario): eliminados duplicados auth en `config/prometheus-stack`/`config/mailpit`/`config/redis-insight` (los vivos están en `components/*`), duplicados `hubble-monitors`/`hubble-drop-alerts` (canónicos en `config/cilium`), el dir `config/edge-auth` + wrapper `03-platform-orchestration/113-config-edge-auth.yaml`, `redis-insight-network-policy.yaml.new`, `redis/redis-waypoint-binding.yaml` y los dos `-required-from-enrollment` restantes (edge-auth, redis-insight). `redis-acl-es.yaml` se perdió en ese lote y se recreó (era referencia del kustomization → build roto). Resto de referencias verificadas: ninguna rota.

**Queda prohibido dar por cerrada cualquier compuerta GF-* o hallazgo H-* sin la
evidencia runtime correspondiente.**

