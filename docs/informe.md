# S09 · AP7: Despliegue de infraestructura Kubernetes

**Estudiante:** Cesia Belén Lizarbe Mesajil
**Código:** _código de estudiante_
**Curso:** Orquestadores y Automatización de Software
**Repositorio:** https://github.com/cesializarbe-sys/andes-eks-lizarbecesia · **Video:** https://youtu.be/IYtyP-q2YIY

> **Alcance:** la solución se ejecutó en local con minikube, no en AWS. El código de AWS (Terraform, Ingress ALB y pipeline) está en el repositorio, pero **no se ejecutó**.

<div style="page-break-after: always"></div>

## 1. Arquitectura

Diseño propuesto para AWS:

![Arquitectura](arquitectura.svg)

Ejecución local: Ingress NGINX (en lugar del ALB) → Services `frontend` y `api` → PostgreSQL (StatefulSet con PVC de 5 Gi, StorageClass `standard` en lugar de `gp3`), en el namespace `andes-prod`.

## 2. Evidencias

Las salidas completas están en `docs/evidencias/`.

### Fase 1 · Red base
No ejecutada en AWS. La VPC, las 4 subredes, el NAT Gateway y las etiquetas están definidos en `infra/vpc.tf`.

### Fase 2 · Clúster
No se creó EKS (definido en `infra/eks.tf`). En local: un nodo minikube `Ready`, Kubernetes v1.35.1 (`fase2-3-cluster.txt`).

![Nodo, consumo y recursos de andes-prod](evidencias/fase2-3-5-nodos-y-app.png)

### Fase 3 · Complementos
metrics-server e Ingress NGINX como complementos de minikube. No se instalaron AWS Load Balancer Controller ni EBS CSI.

El consumo del nodo (`kubectl top nodes`) aparece en la captura de la fase 2.

### Fase 4 · Imágenes
Se construyeron `andes-api` y `andes-frontend` con Dockerfile multi-stage y usuario no root. No se publicaron en ECR (`fase4-imagenes.txt`).

### Fase 5 · Aplicación
Frontend y API con 2 réplicas, base de datos con 1. Se creó el producto "Quinua 1 kg" por la API y se comprobó con `psql` en la base de datos (`fase5-app.txt`).

Los pods y Services (`kubectl get all`) aparecen en la captura de la fase 2.

### Fase 6 · Ingress
Rutas `/` al frontend y `/api` a la API con Ingress NGINX (`fase6-ingress.txt`).

![Tienda en localhost:8081](evidencias/fase6-tienda.png)

### Fase 7 · Escalado automático
HPA de 2 a 6 réplicas con objetivo de 60 % de CPU; carga con k6 de hasta 60 usuarios virtuales durante 5 minutos (`fase7-hpa-watch.txt`).

| Momento (primera carga) | CPU | Réplicas |
|---|---|---|
| Antes de la carga | 13 % | 2 |
| Pico | 249 % | 4, luego 6 |
| Después de la carga | 2 % | 2 |

| Resultado de k6 | Antes del arreglo | Después del arreglo |
|---|---|---|
| Peticiones | 269 947 | 318 145 |
| Errores | 1,06 % | 0 % |
| Latencia p95 | 108,58 ms | 102,66 ms |

Capturas de una corrida posterior:

![Inicio de la carga con k6](evidencias/fase7-k6-inicio.png)

![HPA subiendo de 2 a 6 réplicas](evidencias/fase7-hpa.png)

### Fase 8 · Actualización y rollback
- **Sin cortes:** al pasar de v1.0.0 a v1.1.0, el bucle de `curl` hizo 139 peticiones con 0 errores (`fase8-curl-loop.txt`).
- **Fallo:** v1.2.0 no existe y el pod quedó en `ErrImagePull`. Los eventos de `describe` muestran `Failed to pull image "andes-api:v1.2.0"`. `logs` no muestra la aplicación porque el contenedor nunca arrancó. Los pods v1.1.0 siguieron atendiendo.
- **Rollback:** `kubectl rollout undo` volvió a v1.1.0 (revisión 4 del historial) (`fase8-rollout.txt`).

Salida de la terminal (extracto):

```text
NAME                        READY   STATUS         RESTARTS      AGE
api-69dd5f4b8d-lkjnt        0/1     ErrImagePull   0             62s
api-79f8fdcb85-64cf9        1/1     Running        0             2m10s
api-79f8fdcb85-7tfc5        1/1     Running        0             2m23s

Warning  Failed  Failed to pull image "andes-api:v1.2.0": ... pull access denied for andes-api,
                 repository does not exist or may require 'docker login'

REVISION  CHANGE-CAUSE
1         v1.0.0 despliegue inicial
3         v1.2.0-rota
4         v1.1.0
```

### Fase 9 · CI/CD, observabilidad y limpieza
El workflow `.github/workflows/deploy-api.yml` (OIDC, ECR y actualización del Deployment) está escrito pero no se ejecutó contra AWS. No hay logs en CloudWatch. Desde este proyecto no se creó infraestructura en AWS.

## 3. Preguntas de comprensión

### 1. ¿Por qué los nodos están en subredes privadas y qué función cumple el NAT Gateway? ¿Qué dejaría de funcionar si lo eliminas con el clúster activo?
Los nodos no necesitan recibir conexiones desde Internet: sin IP pública se reduce la superficie de ataque y la entrada de usuarios es solo el ALB. El NAT Gateway permite que los nodos salgan a Internet sin que se puedan iniciar conexiones hacia ellos. Si se elimina, los pods en ejecución seguirían y el ALB seguiría enviando tráfico, pero fallarían las descargas de imágenes nuevas, las llamadas a las APIs de AWS (credenciales de Pod Identity, balanceador, volúmenes) y el envío de logs a CloudWatch, porque este diseño no tiene VPC endpoints. (Respuesta teórica: no se probó en AWS.)

### 2. Quita los requests de CPU del Deployment de api. ¿El HPA sigue escalando? Explica por qué y demuéstralo.
Depende del `limit`. Si quito solo el request, Kubernetes copia el límite como request (500m), así que el HPA sigue calculando (`ValidMetricFound`), aunque escalaría más tarde porque el 60 % ahora es de 500m y no de 100m. Si quito también el límite, el HPA muestra `<unknown>` y no puede escalar: `missing request for cpu in container api`. El porcentaje de uso se calcula sobre el request (`pregunta2-hpa-sin-requests.txt`).

```text
api    Deployment/api   cpu: <unknown>/60%   2         6         2
ScalingActive   False   FailedGetResourceMetric  ... failed to get cpu utilization:
                        missing request for cpu in container api
```

### 3. Borra el pod de la base de datos. ¿Se pierden los productos? ¿Qué objetos de Kubernetes lo evitan y cómo?
No. Borré `db-0`, el StatefulSet lo recreó con el mismo nombre y volvió a montar el mismo volumen; el producto "Quinua 1 kg" seguía ahí. Lo permiten el StatefulSet (identidad estable), el PersistentVolumeClaim creado con `volumeClaimTemplates` y el PersistentVolume, que existe aparte del pod. Si se borrara el PVC, con `reclaimPolicy: Delete` sí se perderían (`pregunta3-persistencia.txt`).

![Recreación del pod db-0](evidencias/pregunta3-persistencia.png)

### 4. ¿Qué diferencia hay entre readinessProbe y livenessProbe? ¿Qué pasaría en tu aplicación si configuras mal cada una?
`readinessProbe` decide si un pod recibe tráfico; si falla, sale del Service sin reiniciarse. `livenessProbe` decide si el contenedor se reinicia. En mi API, readiness consulta la base de datos (`/readyz`) y liveness solo el proceso (`/healthz`). Con una readiness mal configurada, ningún pod recibiría tráfico y los despliegues quedarían detenidos. Con una liveness mal configurada habría reinicios innecesarios: la liveness de PostgreSQL tenía 1 s de espera y bajo carga reinició la base de datos.

### 5. ¿Por qué usar IRSA (o Pod Identity) y OIDC en lugar de llaves de acceso, en el clúster y en el pipeline?
Porque entregan credenciales temporales que se renuevan solas, así que no hay llaves fijas que puedan filtrarse en Git, imágenes o variables. Además, cada componente recibe un rol con solo sus permisos. En mi diseño, Pod Identity sirve al balanceador, a EBS y a CloudWatch, y el rol del pipeline solo puede asumirse desde la rama `main` del repositorio.

### 6. ¿Cuánto costaría tu ambiente 24/7 durante un mes y qué dos cambios harías para reducirlo?
Aproximadamente USD 261 al mes más tráfico y logs (tabla de la sección 5). Dos cambios: (1) destruir el ambiente fuera del horario de uso: con 8 horas diarias en 22 días serían 176 de 730 horas, cerca del 24 % del costo por hora; (2) usar nodos Spot para las capas sin estado, manteniendo la base de datos en un nodo estable o en un servicio administrado.

## 4. Problemas encontrados y soluciones

| Problema | Causa | Solución |
|---|---|---|
| 1,06 % de errores en la carga y reinicio de `db-0` | La liveness probe de PostgreSQL expiraba en 1 s durante la carga | `timeoutSeconds: 5` en las probes; al repetir, 0 % de errores |
| El HPA mostraba `<unknown>` justo después de cambiar el Deployment | Los pods nuevos aún no tenían métricas | Esperar antes de medir |
| No se desplegó en AWS | _explica qué te ocurrió_ | Ejecución local con minikube |

## 5. Costo mensual estimado (730 h, us-east-1)

Precios de referencia **sin verificar** en AWS Pricing Calculator.

| Recurso | Cálculo | USD/mes |
|---|---|---|
| Plano de control EKS | 0,10 × 730 | 73,00 |
| 2 nodos c7i-flex.large | 2 × 0,08479 × 730 | 123,79 |
| NAT Gateway (sin tráfico) | 0,045 × 730 | 32,85 |
| ALB (sin LCU) | 0,0225 × 730 | 16,43 |
| 3 IPv4 públicas | 3 × 0,005 × 730 | 10,95 |
| EBS gp3 (45 GB) | 45 × 0,08 | 3,60 |
| **Total base** (sin CloudWatch, ECR ni datos) | | **260,62** |
