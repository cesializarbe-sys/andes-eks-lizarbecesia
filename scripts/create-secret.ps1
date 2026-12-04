#Requires -Version 7
# Crea el Secret de la base de datos con una clave aleatoria. La clave nunca se escribe en Git.
. "$PSScriptRoot/common.ps1"

$existing = Invoke-Checked { kubectl get secret db-credentials -n $Namespace --ignore-not-found -o name }
if ($existing) {
    Write-Host 'El Secret db-credentials ya existe: se conserva (cambiarlo romperia el acceso al volumen).'
    return
}

$chars = 'abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789'
$password = -join (1..32 | ForEach-Object { $chars[[System.Security.Cryptography.RandomNumberGenerator]::GetInt32($chars.Length)] })

Invoke-Checked {
    kubectl create secret generic db-credentials -n $Namespace `
        --from-literal=POSTGRES_USER=andes `
        --from-literal=POSTGRES_PASSWORD=$password `
        --from-literal=POSTGRES_DB=andes
}
