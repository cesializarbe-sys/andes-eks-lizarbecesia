#Requires -Version 7
# Prueba gratuita en minikube (perfil "andes", independiente de otros clusteres locales)
. "$PSScriptRoot/common.ps1"
Assert-Tools minikube, docker, kubectl

Invoke-Checked { minikube start -p andes --cpus=2 --memory=3072 }
Invoke-Checked { minikube addons enable metrics-server -p andes }

foreach ($name in 'api', 'frontend') {
    Invoke-Checked { docker build -t "andes-${name}:v1.0.0" --build-arg APP_VERSION=v1.0.0 "$Root/apps/$name" }
    Invoke-Checked { minikube image load "andes-${name}:v1.0.0" -p andes }
}

Invoke-Checked { kubectl config use-context andes }
Invoke-Checked { kubectl apply -f "$Root/k8s/base/namespace.yaml" }
& "$PSScriptRoot/create-secret.ps1"
Invoke-Checked { kubectl apply -k "$Root/k8s/overlays/local" }
Invoke-Checked { kubectl rollout status statefulset/db -n $Namespace --timeout=5m }
Invoke-Checked { kubectl rollout status deployment/api -n $Namespace --timeout=5m }
Invoke-Checked { kubectl rollout status deployment/frontend -n $Namespace --timeout=5m }

Write-Host 'Listo. Ejecuta y abre http://localhost:8080 :' -ForegroundColor Green
Write-Host '  kubectl port-forward -n andes-prod service/frontend 8080:80'
Write-Host 'Para apagarlo: minikube stop -p andes'
