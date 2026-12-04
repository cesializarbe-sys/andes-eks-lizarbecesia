#Requires -Version 7
# Crea todo el ambiente desde cero: infraestructura, complementos, imagenes y aplicacion
param([switch]$AutoApprove)
. "$PSScriptRoot/common.ps1"
Assert-Tools aws, terraform, kubectl, helm, docker

if (-not (Test-Path "$Infra/terraform.tfvars")) { throw 'Falta infra/terraform.tfvars (copia terraform.tfvars.example y completalo).' }
Invoke-Checked { docker info --format '{{.ServerVersion}}' } | Out-Null
Invoke-Checked { aws sts get-caller-identity --query Account --output text } | Out-Null

$timer = [System.Diagnostics.Stopwatch]::StartNew()

Write-Host '== 1/4 Infraestructura con Terraform ==' -ForegroundColor Cyan
Invoke-Checked { terraform "-chdir=$Infra" init -input=false }
$applyArgs = @("-chdir=$Infra", 'apply')
if ($AutoApprove) { $applyArgs += '-auto-approve' }
Invoke-Checked { terraform @applyArgs }

$region = Get-TfOutput region
$cluster = Get-TfOutput cluster_name
$vpcId = Get-TfOutput vpc_id
$alumno = Get-TfOutput alumno
Invoke-Checked { aws eks update-kubeconfig --region $region --name $cluster }

Write-Host '== 2/4 Complementos con Helm ==' -ForegroundColor Cyan
Invoke-Checked { helm repo add metrics-server https://kubernetes-sigs.github.io/metrics-server/ --force-update }
Invoke-Checked { helm repo add eks https://aws.github.io/eks-charts --force-update }
Invoke-Checked { helm repo update }

Invoke-Checked {
    helm upgrade --install metrics-server metrics-server/metrics-server `
        --namespace kube-system --version 3.14.0 --wait
}
Invoke-Checked {
    helm upgrade --install aws-load-balancer-controller eks/aws-load-balancer-controller `
        --namespace kube-system --version 3.7.0 --wait `
        --set clusterName=$cluster `
        --set region=$region `
        --set vpcId=$vpcId `
        --set serviceAccount.create=true `
        --set serviceAccount.name=aws-load-balancer-controller `
        --set defaultTags.Proyecto=AP7 `
        --set defaultTags.Alumno=$alumno
}

Write-Host '== 3/4 Imagenes v1.0.0 en ECR ==' -ForegroundColor Cyan
& "$PSScriptRoot/build-push.ps1" -Tag v1.0.0

Write-Host '== 4/4 Aplicacion ==' -ForegroundColor Cyan
& "$PSScriptRoot/deploy.ps1"

Write-Host ("Ambiente creado en {0:mm\:ss} (la consigna pide menos de 30 min)" -f $timer.Elapsed) -ForegroundColor Green
Write-Host "Variable para GitHub: AWS_ROLE_ARN = $(Get-TfOutput github_actions_role_arn)"
Write-Host 'Recuerda ejecutar ./scripts/down.ps1 al terminar la jornada.' -ForegroundColor Yellow
