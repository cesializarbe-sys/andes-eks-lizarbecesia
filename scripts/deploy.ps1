#Requires -Version 7
# Aplica los manifiestos en EKS y muestra la URL publica
param([string]$ApiTag = 'v1.0.0')
. "$PSScriptRoot/common.ps1"
Assert-Tools kubectl, terraform

$registry = Get-TfOutput ecr_registry

$manifests = (Invoke-Checked { kubectl kustomize "$Root/k8s/overlays/eks" }) -join "`n"
$manifests = $manifests.Replace('ECR_REGISTRY', $registry)
$manifests = $manifests.Replace("$registry/andes-api:v1.0.0", "$registry/andes-api:$ApiTag")

# El namespace y el Secret deben existir antes que los pods
Invoke-Checked { kubectl apply -f "$Root/k8s/base/namespace.yaml" }
& "$PSScriptRoot/create-secret.ps1"

Invoke-Checked { $manifests | kubectl apply -f - }

Invoke-Checked { kubectl rollout status statefulset/db -n $Namespace --timeout=5m }
Invoke-Checked { kubectl rollout status deployment/api -n $Namespace --timeout=5m }
Invoke-Checked { kubectl rollout status deployment/frontend -n $Namespace --timeout=5m }

Write-Host 'Esperando la URL del ALB...'
$hostName = $null
foreach ($i in 1..60) {
    $hostName = kubectl get ingress andes -n $Namespace -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'
    if ($hostName) { break }
    Start-Sleep -Seconds 5
}
if (-not $hostName) { throw 'El ALB no se creo. Revisa: kubectl describe ingress andes -n andes-prod' }

Write-Host 'Esperando que el ALB responda (suele tardar 2 a 3 minutos)...'
foreach ($i in 1..60) {
    try {
        $null = Invoke-RestMethod "http://$hostName/api/products" -TimeoutSec 5
        Write-Host "Tienda disponible en http://$hostName" -ForegroundColor Green
        return
    } catch { Start-Sleep -Seconds 5 }
}
Write-Warning "El ALB aun no responde: http://$hostName"
