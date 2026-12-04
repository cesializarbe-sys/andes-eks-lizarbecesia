# Utilidades compartidas por los scripts
$ErrorActionPreference = 'Stop'
$Root = Split-Path $PSScriptRoot -Parent
$Infra = Join-Path $Root 'infra'
$Namespace = 'andes-prod'

function Invoke-Checked {
    param([Parameter(Mandatory)][scriptblock]$Command)
    & $Command
    if ($LASTEXITCODE -ne 0) { throw "Fallo (codigo $LASTEXITCODE): $($Command.ToString().Trim())" }
}

function Assert-Tools {
    param([string[]]$Names)
    $missing = $Names | Where-Object { -not (Get-Command $_ -ErrorAction SilentlyContinue) }
    if ($missing) { throw "Faltan herramientas en el PATH: $($missing -join ', '). Abre una terminal nueva o instalalas." }
}

function Get-TfOutput {
    param([Parameter(Mandatory)][string]$Name)
    $value = terraform "-chdir=$Infra" output -raw $Name
    if ($LASTEXITCODE -ne 0 -or -not $value) { throw "No se pudo leer el output '$Name'. Se ejecuto terraform apply?" }
    return $value
}
