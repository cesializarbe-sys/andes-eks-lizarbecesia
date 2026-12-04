# Guía de ejecución y evidencias

Antes de empezar una sesión, graba la salida de la terminal:

```powershell
Start-Transcript -Path "docs/evidencias/sesion-$(Get-Date -Format yyyyMMdd-HHmm).txt"
$ns  = 'andes-prod'
```

Revisa cada transcripción antes de subirla: no debe contener claves ni tokens. No ejecutes `kubectl get secret -o yaml`.

## Fase 1 · Red

```powershell
terraform -chdir=infra init
terraform -chdir=infra plan          # guardar ANTES de ejecutar up.ps1
```
- [ ] Salida del `plan`
- [ ] Consola: VPC > *Resource map* (2 subredes públicas, 2 privadas, 1 NAT)
- [ ] Consola: etiquetas `kubernetes.io/role/...` de las subredes

Ahora ejecuta `./scripts/up.ps1`.

- [ ] Línea final con el tiempo de creación (menos de 30 min)
- [ ] Consola: AWS Budgets con la alerta de 10 USD

## Fase 2 · Clúster

```powershell
kubectl get nodes -o wide
aws eks describe-cluster --name andes-eks-lizarbe --query "cluster.[version,status]"
aws eks list-pod-identity-associations --cluster-name andes-eks-lizarbe
```
- [ ] Nodos `Ready`, solo con IP interna

## Fase 3 · Complementos

```powershell
helm list -n kube-system
kubectl get pods -n kube-system
kubectl top nodes
kubectl get storageclass
```

## Fase 4 · Imágenes

```powershell
foreach ($r in 'andes-api','andes-frontend') {
  aws ecr describe-images --repository-name $r --query "imageDetails[].[imageTags[0],imageScanStatus.status]" --output table
  aws ecr describe-image-scan-findings --repository-name $r --image-id imageTag=v1.0.0 --query "imageScanFindings.findingSeverityCounts"
}
```
- [ ] Consola: repositorios con etiqueta `v1.0.0` y resultado del escaneo

## Fase 5 · Aplicación

```powershell
$alb = kubectl get ingress andes -n $ns -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'
kubectl get all -n $ns
kubectl get pvc,configmap,secret -n $ns
Invoke-RestMethod "http://$alb/api/products" -Method Post -ContentType application/json -Body '{"name":"Quinua 1 kg","price":14.9}'
Invoke-RestMethod "http://$alb/api/products" | ConvertTo-Json -Depth 4
kubectl exec -n $ns db-0 -- sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "SELECT * FROM products ORDER BY id"'
```
- [ ] El producto creado aparece en la API y en la base de datos

## Fase 6 · Ingress

```powershell
kubectl describe ingress andes -n $ns
"http://$alb"
```
- [ ] Navegador con la URL visible; crear un producto desde la página

## Fase 7 · HPA

Usa tres terminales:

```powershell
# Terminal 1 (déjala hasta que vuelva a 2 réplicas)
kubectl get hpa api -n andes-prod -w
# Terminal 2
k6 run -e BASE_URL=http://$alb --summary-export docs/evidencias/k6-resumen.json load-test/k6.js
# Terminal 3, durante la carga
kubectl get pods -n andes-prod -l app=api
kubectl top pods -n andes-prod
```
- [ ] Subida de réplicas
- [ ] Bajada a 2 réplicas (unos 4 o 5 minutos después de la carga)
- [ ] Resumen de k6
- [ ] `kubectl describe hpa api -n andes-prod` (eventos de escalado)

## Fase 8 · Actualización y rollback

**Actualización sin cortes.** Terminal 1:
```powershell
./load-test/curl-loop.ps1 -Url http://$alb -Seconds 180
```
Terminal 2:
```powershell
./scripts/build-push.ps1 -Tag v1.1.0 -Service api
$reg = terraform -chdir=infra output -raw ecr_registry
kubectl set image deployment/api api="$reg/andes-api:v1.1.0" -n andes-prod
kubectl annotate deployment/api -n andes-prod --overwrite kubernetes.io/change-cause="v1.1.0"
kubectl rollout status deployment/api -n andes-prod
```
- [ ] El bucle pasa de `version=v1.0.0` a `v1.1.0` con 0 errores

**Versión rota** (la imagen `v1.2.0` no existe):
```powershell
kubectl set image deployment/api api="$reg/andes-api:v1.2.0" -n andes-prod
kubectl annotate deployment/api -n andes-prod --overwrite kubernetes.io/change-cause="v1.2.0 rota"
kubectl rollout status deployment/api -n andes-prod --timeout=60s
kubectl get pods -n andes-prod
$bad = kubectl get pods -n andes-prod -l app=api --sort-by=.metadata.creationTimestamp -o name | Select-Object -Last 1
kubectl describe -n andes-prod $bad
kubectl logs -n andes-prod $bad
Invoke-RestMethod "http://$alb/api/products" | Select-Object version
```
- [ ] `ErrImagePull` o `ImagePullBackOff`
- [ ] Diagnóstico en tus palabras: qué dicen los eventos, por qué `logs` no muestra nada y por qué la tienda sigue respondiendo

**Rollback:**
```powershell
kubectl rollout history deployment/api -n andes-prod
kubectl rollout undo deployment/api -n andes-prod
kubectl rollout status deployment/api -n andes-prod
kubectl rollout history deployment/api -n andes-prod
```

Al terminar, cambia `apps/api/VERSION` a `v1.1.0`. Así el pipeline no regresa la versión anterior.

## Fase 9 · CI/CD, logs y limpieza

1. Haz commit del cambio de `VERSION` y `git push`.
```powershell
gh run watch
kubectl get deployment api -n andes-prod -o jsonpath='{.spec.template.spec.containers[0].image}'
aws logs tail /aws/containerinsights/andes-eks-lizarbe/application --since 10m --filter-pattern '"andes-prod"'
```
Consola: CloudWatch > Logs Insights, grupo `/aws/containerinsights/andes-eks-lizarbe/application`:
```
fields @timestamp, log
| filter kubernetes.namespace_name = "andes-prod" and kubernetes.container_name = "api"
| sort @timestamp desc
| limit 30
```
- [ ] Pipeline en verde, imagen con el SHA del commit, logs de la API, Container Insights

2. Después de las preguntas 2 y 3 y del video: `./scripts/down.ps1`
- [ ] Salida de `destroy`, líneas `[LIMPIO]` y consola vacía (EKS, EC2, Load Balancers, NAT, Volumes)

## Demostraciones para las preguntas

**Pregunta 2 (HPA sin `requests` de CPU).** Ojo: si quitas solo el `request` y queda el `limit`, Kubernetes copia el límite como request. Prueba los dos casos y explica la diferencia.

```powershell
# Caso A: quitar solo el request
kubectl patch deployment api -n andes-prod --type=json -p '[{"op":"remove","path":"/spec/template/spec/containers/0/resources/requests/cpu"}]'
kubectl rollout status deployment/api -n andes-prod
kubectl get pods -n andes-prod -l app=api -o jsonpath='{.items[0].spec.containers[0].resources}'
kubectl get hpa api -n andes-prod
# Caso B: quitar además el limit
kubectl patch deployment api -n andes-prod --type=json -p '[{"op":"remove","path":"/spec/template/spec/containers/0/resources/limits/cpu"}]'
kubectl rollout status deployment/api -n andes-prod
kubectl get hpa api -n andes-prod
kubectl describe hpa api -n andes-prod
# Restaurar (vuelve dos revisiones atrás: revisa el número en history)
kubectl rollout history deployment/api -n andes-prod
kubectl rollout undo deployment/api -n andes-prod --to-revision=N
```

**Pregunta 3 (persistencia).**
```powershell
Invoke-RestMethod "http://$alb/api/products" | ConvertTo-Json -Depth 4
kubectl get pvc,pv -n andes-prod
kubectl delete pod db-0 -n andes-prod
kubectl get pods -n andes-prod -w
Invoke-RestMethod "http://$alb/api/products" | ConvertTo-Json -Depth 4
```
