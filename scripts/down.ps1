#Requires -Version 7
# Destruye el ambiente en el orden correcto para no dejar ALB ni volumenes huerfanos
param([switch]$AutoApprove)
. "$PSScriptRoot/common.ps1"
Assert-Tools aws, terraform, kubectl, helm

if (-not $AutoApprove) {
    $answer = Read-Host 'Se borrara TODO el ambiente, incluida la base de datos. Escribe destruir para continuar'
    if ($answer -ne 'destruir') { Write-Host 'Cancelado.'; return }
}

$region = Get-TfOutput region
$cluster = Get-TfOutput cluster_name

$clusters = (Invoke-Checked { aws eks list-clusters --region $region --query 'clusters' --output text }) -split '\s+'
if ($clusters -contains $cluster) {
    Invoke-Checked { aws eks update-kubeconfig --region $region --name $cluster }

    Write-Host '== Borrando el Ingress (el controlador elimina el ALB) ==' -ForegroundColor Cyan
    Invoke-Checked { kubectl delete ingress --all -n $Namespace --ignore-not-found --timeout=5m }

    Write-Host '== Borrando la aplicacion y sus volumenes ==' -ForegroundColor Cyan
    Invoke-Checked { kubectl delete namespace $Namespace --ignore-not-found --timeout=5m }
    foreach ($i in 1..60) {
        $volumes = Invoke-Checked { kubectl get pv -o name }
        if (-not $volumes) { break }
        Start-Sleep -Seconds 5
    }
    if (Invoke-Checked { kubectl get pv -o name }) { throw 'Quedan PersistentVolumes. Revisalos antes de destruir el cluster.' }

    $releases = Invoke-Checked { helm list -n kube-system -q }
    if ($releases -contains 'aws-load-balancer-controller') {
        Invoke-Checked { helm uninstall aws-load-balancer-controller -n kube-system --wait }
    }
}

Write-Host '== terraform destroy ==' -ForegroundColor Cyan
$destroyArgs = @("-chdir=$Infra", 'destroy')
if ($AutoApprove) { $destroyArgs += '-auto-approve' }
Invoke-Checked { terraform @destroyArgs }

# Grupos de logs que los agentes pueden volver a crear durante el borrado
foreach ($prefix in "/aws/containerinsights/$cluster/", "/aws/eks/$cluster/") {
    $groups = (aws logs describe-log-groups --region $region --log-group-name-prefix $prefix --query 'logGroups[].logGroupName' --output text) -split '\s+' | Where-Object { $_ }
    foreach ($group in $groups) { Invoke-Checked { aws logs delete-log-group --region $region --log-group-name $group } }
}

& "$PSScriptRoot/verify-clean.ps1" -Region $region
