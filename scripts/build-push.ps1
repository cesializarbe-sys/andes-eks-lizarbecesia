#Requires -Version 7
# Construye y publica imagenes en ECR. Ejemplo: ./scripts/build-push.ps1 -Tag v1.1.0 -Service api
param(
    [Parameter(Mandatory)][ValidatePattern('^v\d+\.\d+\.\d+$')][string]$Tag,
    [ValidateSet('api', 'frontend', 'all')][string]$Service = 'all'
)
. "$PSScriptRoot/common.ps1"
Assert-Tools aws, docker, terraform

$registry = Get-TfOutput ecr_registry
$region = Get-TfOutput region

Invoke-Checked { aws ecr get-login-password --region $region | docker login --username AWS --password-stdin $registry }

$services = if ($Service -eq 'all') { 'api', 'frontend' } else { , $Service }
foreach ($name in $services) {
    $image = "$registry/andes-${name}:$Tag"
    # --provenance=false publica un manifiesto simple, que ECR puede escanear
    Invoke-Checked { docker build --platform linux/amd64 --provenance=false --build-arg "APP_VERSION=$Tag" -t $image "$Root/apps/$name" }
    Invoke-Checked { docker push $image }
    Write-Host "Publicada $image" -ForegroundColor Green
}
