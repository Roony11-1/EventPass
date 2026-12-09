# Prueba E2E contra la arquitectura cloud (API Gateway -> ALB -> ECS).
# Uso: pwsh -NoProfile -File .\infra\scripts\Test-CloudE2E.ps1
param(
    [string]$BaseUrl = ""
)

$ErrorActionPreference = 'Stop'

if ([string]::IsNullOrWhiteSpace($BaseUrl)) {
    $BaseUrl = (& terraform -chdir=infra/terraform output -raw api_gateway_url).Trim()
    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($BaseUrl)) {
        throw "No pude leer api_gateway_url de Terraform. Pasa -BaseUrl o corre terraform apply."
    }
}

$BaseUrl = $BaseUrl.TrimEnd('/')
function Show($label, $obj) {
    $json = if ($obj -is [string]) { $obj } else { $obj | ConvertTo-Json -Depth 6 -Compress }
    if ($json.Length -gt 400) { $json = $json.Substring(0, 400) + '...' }
    Write-Host "$label -> $json"
}

function Invoke-Json {
    param([string]$Method, [string]$Path, $Body)
    $args = @{ Uri = "$BaseUrl$Path"; Method = $Method; SkipHttpErrorCheck = $true; TimeoutSec = 60 }
    if ($null -ne $Body) {
        $args.ContentType = 'application/json; charset=utf-8'
        $args.Body = ($Body | ConvertTo-Json -Depth 6 -Compress)
    }
    $r = Invoke-WebRequest @args
    $text = [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray())
    $parsed = $null
    try { $parsed = $text | ConvertFrom-Json } catch { }
    [pscustomobject]@{ Status = [int]$r.StatusCode; Text = $text; Body = $parsed }
}

$email = "e2e-cloud@test.com"
$password = "123456"

Write-Host "== 1. Registro =="
$reg = Invoke-Json GET '/api/eventos'  # warm-up
$reg = Invoke-Json POST '/api/auth/registro' @{ nombre = 'Usuario Cloud E2E'; email = $email; password = $password; rol = 'COMPRADOR' }
Show "registro($($reg.Status))" $reg.Text

Write-Host "== 2. Login =="
$login = Invoke-Json POST '/api/auth/login' @{ email = $email; password = $password }
Show "login($($login.Status))" $login.Text
if ($login.Status -ne 200) { exit 1 }

Write-Host "== 3. Crear evento =="
$evento = Invoke-Json POST '/api/eventos' @{
    nombre      = "Festival Cloud E2E $(Get-Date -Format HHmmss)"
    descripcion = 'Camino completo contra ECS Fargate + MongoDB en EC2 + SQS'
    fecha       = '2026-12-20T20:00:00'
    lugar       = 'Arena'
    aforoTotal  = 10
    tiposEntrada = @(@{ nombre = 'General'; precio = 15000 })
}
Show "crearEvento($($evento.Status))" $evento.Text
if ($evento.Status -notin 200, 201) { exit 1 }
$eventoId = $evento.Body.id
$tipoEntradaId = $evento.Body.tiposEntrada[0].id

Write-Host "== 4. Crear orden (3 tickets) =="
$orden = Invoke-Json POST '/api/v1/ordenes' @{
    eventoId    = $eventoId
    compradorId = 1
    items       = @(@{ tipoEntradaId = $tipoEntradaId; cantidad = 3 })
}
Show "crearOrden($($orden.Status))" $orden.Text
if ($orden.Status -notin 200, 201, 202) { exit 1 }
$ordenId = $orden.Body.id

Write-Host "== 5. Esperar emision asincrona (SQS + Lambda) =="
$tickets = $null
for ($i = 1; $i -le 12; $i++) {
    Start-Sleep -Seconds 5
    $t = Invoke-Json GET "/api/v1/tickets/por-orden/$ordenId"
    Show "tickets intento $i($($t.Status))" $t.Text
    if ($t.Body -and $t.Body.Count -ge 3) { $tickets = $t.Body; break }
}
if (-not $tickets) { Write-Host 'FALLO: no se emitieron los tickets'; exit 1 }

Write-Host "== 6. Orden EMITIDA =="
$o = Invoke-Json GET "/api/v1/ordenes/$ordenId"
Show "orden($($o.Status))" $o.Text

Write-Host "== 7. Validar ticket 1 =="
$v1 = Invoke-Json POST "/api/v1/tickets/$($tickets[0].codigo)/validar" $null
Show "validar1($($v1.Status))" $v1.Text

Write-Host "== 8. Revalidar ticket 1 (esperado 409) =="
$v2 = Invoke-Json POST "/api/v1/tickets/$($tickets[0].codigo)/validar" $null
Show "revalidar($($v2.Status))" $v2.Text

Write-Host "== 9. Ticket por codigo =="
$c = Invoke-Json GET "/api/v1/tickets/por-codigo/$($tickets[0].codigo)"
Show "porCodigo($($c.Status))" $c.Text

Write-Host "== 10. Errores esperados =="
$e1 = Invoke-Json GET '/api/v1/tickets/000000000000000000000000'
Show "ticket404($($e1.Status))" $e1.Text
$e2 = Invoke-Json GET '/api/v1/ordenes/000000000000000000000000'
Show "orden404($($e2.Status))" $e2.Text
$e3 = Invoke-Json GET '/api/eventos/999999'
Show "evento404($($e3.Status))" $e3.Text

Write-Host ''
Write-Host 'E2E FINALIZADO'
