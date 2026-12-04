#Requires -Version 7
# Bucle de curl contra /api para demostrar la actualizacion sin cortes (Fase 8)
# Uso: ./load-test/curl-loop.ps1 -Url http://<dns-del-alb> -Seconds 180
param(
    [Parameter(Mandatory)][string]$Url,
    [int]$Seconds = 180
)

$end = (Get-Date).AddSeconds($Seconds)
$ok = 0
$errors = 0
try {
    while ((Get-Date) -lt $end) {
        $raw = curl.exe -s --max-time 5 -w "`n%{http_code}" "$Url/api/products"
        $lines = @($raw)
        $code = $lines[-1]
        $version = if ("$raw" -match '"version":"([^"]+)"') { $Matches[1] } else { '-' }
        if ($code -eq '200') { $ok++; $color = 'Green' } else { $errors++; $color = 'Red' }
        Write-Host ("{0}  HTTP {1}  version={2}" -f (Get-Date -Format 'HH:mm:ss.fff'), $code, $version) -ForegroundColor $color
        Start-Sleep -Milliseconds 500
    }
} finally {
    # Se imprime tambien si se interrumpe con Ctrl+C
    Write-Host "RESUMEN: $($ok + $errors) peticiones, $ok correctas, $errors con error"
}
