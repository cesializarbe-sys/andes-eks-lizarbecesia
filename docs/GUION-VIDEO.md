# Guion del video (unos 7 minutos, ejecución local en minikube)

**Antes de grabar**

```powershell
minikube start -p andes
kubectl config use-context andes
kubectl set image deployment/api api=andes-api:v1.0.0 -n andes-prod
kubectl rollout status deployment/api -n andes-prod
```

En una terminal aparte, y sin cerrarla:

```powershell
kubectl port-forward -n ingress-nginx service/ingress-nginx-controller 8081:80
```

Abre http://localhost:8081, el diagrama y `.github/workflows/deploy-api.yml`. Deja tres terminales listas (A, B y C).

---

## 0:00 · Presentación (diagrama en pantalla)

**Di:** "Soy Cesia Belén Lizarbe Mesajil, código [código]. Esta es la práctica de Andes Market: una tienda con tres capas, que son un frontend en Nginx, una API en Node.js y una base de datos PostgreSQL. No pude desplegarla en AWS, así que la demuestro en local con minikube. El código de Terraform para la VPC y EKS está en el repositorio, pero no lo ejecuté. En el diseño para AWS, el balanceador va en subredes públicas, y los nodos y la base de datos en subredes privadas, que salen a Internet por un NAT Gateway."

## 0:45 · Clúster y aplicación

```powershell
kubectl get nodes -o wide
kubectl get all -n andes-prod
kubectl get pvc,configmap,secret -n andes-prod
kubectl describe ingress andes -n andes-prod
```

**Di:** "El nodo está Ready. En el namespace andes-prod tengo dos réplicas del frontend, dos de la API y la base de datos como StatefulSet, con un volumen de 5 Gi. La configuración está en un ConfigMap y las credenciales en un Secret que no se sube a Git. El Ingress envía `/` al frontend y `/api` a la API. En local uso Ingress NGINX en lugar del ALB."

**En el navegador:** crea un producto.
**Di:** "Al crear el producto, la petición pasa por el Ingress, el Service, un pod de la API y llega a PostgreSQL."

## 2:00 · Escalado automático

```powershell
# Terminal A
kubectl get hpa api -n andes-prod -w
# Terminal B
Get-Content load-test/k6.js -Raw | kubectl run k6 -n default --rm -i --restart=Never --image=grafana/k6 -- run -e BASE_URL=http://api.andes-prod -
# Terminal C, un minuto después
kubectl get pods -n andes-prod -l app=api
```

**Di:** "El HPA mantiene entre 2 y 6 réplicas, con un objetivo de 60 % de CPU. El porcentaje se calcula sobre el request de CPU, que es de 100 milicores. Ahora k6 genera hasta 60 usuarios virtuales durante 5 minutos. Cuando la CPU supera el objetivo, Kubernetes crea más pods."

## 3:00 · Pipeline (mientras corre la carga)

**En pantalla:** `deploy-api.yml`.

**Di:** "Este pipeline de GitHub Actions se activa con cada push a main. Pide credenciales temporales a AWS mediante OIDC, así que no guarda llaves. Construye la imagen de la API, la etiqueta con la versión y el commit, la sube a ECR y actualiza el Deployment. Luego espera a que termine el despliegue. El rol solo puede modificar el namespace andes-prod. No lo ejecuté contra AWS."

**Vuelve a la terminal A.**
**Di:** "Aquí se ve cómo subieron las réplicas."

*Pausa la grabación hasta que termine k6.* Anota el resumen que muestra. Si quieres enseñar la bajada, espera unos 4 minutos más, hasta que vuelva a 2.

**Di:** "Al terminar la carga, las réplicas bajan gradualmente hasta 2. En mi primera prueba la base de datos se reinició porque su comprobación de vida solo esperaba 1 segundo; la subí a 5 segundos y al repetir la carga hubo 0 errores y ningún reinicio."

## 4:30 · Actualización sin cortes

```powershell
# Terminal A (cierra antes el -w con Ctrl+C)
./load-test/curl-loop.ps1 -Url http://localhost:8081 -Seconds 90
# Terminal B
kubectl set image deployment/api api=andes-api:v1.1.0 -n andes-prod
kubectl rollout status deployment/api -n andes-prod
```

**Di:** "Con maxUnavailable en 0 y maxSurge en 1, primero se crea un pod nuevo y, cuando está listo, se retira uno antiguo. El bucle pasa de la versión 1.0.0 a la 1.1.0." Lee el total y los errores que muestre el resumen.

## 5:45 · Versión rota y rollback

```powershell
kubectl set image deployment/api api=andes-api:v1.2.0 -n andes-prod
kubectl rollout status deployment/api -n andes-prod --timeout=60s
kubectl get pods -n andes-prod
$bad = kubectl get pods -n andes-prod -l app=api --sort-by=.metadata.creationTimestamp -o name | Select-Object -Last 1
kubectl describe -n andes-prod $bad
kubectl logs -n andes-prod $bad
```

**Di:** "La imagen 1.2.0 no existe, por eso el pod queda en ErrImagePull o ImagePullBackOff. En los eventos del describe se ve que no se pudo descargar. Los logs no muestran nada de la aplicación porque el contenedor nunca arrancó. La tienda sigue funcionando porque los pods anteriores no se eliminan."

```powershell
kubectl rollout undo deployment/api -n andes-prod
kubectl rollout status deployment/api -n andes-prod
kubectl rollout history deployment/api -n andes-prod
```

**Di:** "Con rollout undo vuelvo a la versión anterior, la 1.1.0."

## 6:45 · Persistencia y cierre

```powershell
kubectl delete pod db-0 -n andes-prod
kubectl get pods -n andes-prod -w
```

Cuando `db-0` esté `1/1`, pulsa Ctrl+C y recarga la página.

**Di:** "Borré el pod de la base de datos y los productos siguen ahí, porque los datos están en un volumen persistente que el StatefulSet vuelve a conectar. En resumen, demostré en local el despliegue, el Ingress, el escalado, la actualización y el rollback. Quedaron sin ejecutar las partes propias de AWS. Gracias."
