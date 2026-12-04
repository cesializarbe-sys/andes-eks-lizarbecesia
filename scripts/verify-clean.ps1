#Requires -Version 7
# Comprueba que no queden recursos que consuman creditos. Solo lee, no borra nada.
param([string]$Region = 'us-east-1')
. "$PSScriptRoot/common.ps1"
Assert-Tools aws

$checks = [ordered]@{
    'Clusteres EKS'      = @('eks', 'list-clusters', '--query', 'clusters')
    'Balanceadores'      = @('elbv2', 'describe-load-balancers', '--query', 'LoadBalancers[].LoadBalancerName')
    'Target groups'      = @('elbv2', 'describe-target-groups', '--query', 'TargetGroups[].TargetGroupName')
    'NAT Gateways'       = @('ec2', 'describe-nat-gateways', '--filter', 'Name=state,Values=pending,available,deleting', '--query', 'NatGateways[].NatGatewayId')
    'Volumenes EBS'      = @('ec2', 'describe-volumes', '--query', 'Volumes[].VolumeId')
    'IPs elasticas'      = @('ec2', 'describe-addresses', '--query', 'Addresses[].PublicIp')
    'Instancias EC2'     = @('ec2', 'describe-instances', '--filters', 'Name=instance-state-name,Values=pending,running,stopping,stopped', '--query', 'Reservations[].Instances[].InstanceId')
    'VPC del proyecto'   = @('ec2', 'describe-vpcs', '--filters', 'Name=tag:Proyecto,Values=AP7', '--query', 'Vpcs[].VpcId')
    'Repositorios ECR'   = @('ecr', 'describe-repositories', '--query', 'repositories[].repositoryName')
    'Logs de Containers' = @('logs', 'describe-log-groups', '--log-group-name-prefix', '/aws/containerinsights', '--query', 'logGroups[].logGroupName')
    'Logs de EKS'        = @('logs', 'describe-log-groups', '--log-group-name-prefix', '/aws/eks', '--query', 'logGroups[].logGroupName')
}

Write-Host "Verificacion de limpieza en $Region - $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz')"
$pending = 0
foreach ($name in $checks.Keys) {
    $cmd = $checks[$name]
    $result = Invoke-Checked { aws @cmd --region $Region --output json } | Out-String | ConvertFrom-Json
    $items = @($result | Where-Object { $_ })
    if ($items.Count -eq 0) {
        Write-Host ("[LIMPIO] {0}" -f $name) -ForegroundColor Green
    } else {
        $pending++
        Write-Host ("[QUEDAN] {0}: {1}" -f $name, ($items -join ', ')) -ForegroundColor Red
    }
}

if ($pending) { Write-Warning "Hay $pending categorias con recursos. Revisalas en la consola." }
else { Write-Host 'No quedan recursos.' -ForegroundColor Green }
