#Requires -Version 5.1
[CmdletBinding()]
param(
    [switch]$Clean
)

# -----------------------------------------------------------------------------
# Construye el tickets-worker como Lambda NATIVA de Quarkus y deja el zip en
# infra/terraform/build/tickets-worker.zip (lo consume worker.tf).
#
# Requisitos:
#   - Docker Desktop corriendo (el build nativo usa el contenedor Mandrel).
#   - El profile `lambda` (application-lambda.yml) ya esta en el repo.
#
# Uso:
#   .\infra\scripts\Build-TicketsWorkerLambda.ps1
#   .\infra\scripts\Build-TicketsWorkerLambda.ps1 -Clean
#
# Tarda varios minutos la primera vez (descarga la imagen Mandrel y compila).
# -----------------------------------------------------------------------------

$ErrorActionPreference = "Stop"

$repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot "..\.."))
$workerDir = Join-Path $repoRoot "backend\ms-java21-quarkus-tickets-worker-v1"
$zipSource = Join-Path $workerDir "target\function.zip"
$buildDir = Join-Path $repoRoot "infra\terraform\build"
$zipTarget = Join-Path $buildDir "tickets-worker.zip"

if (-not (Test-Path -LiteralPath $workerDir -PathType Container)) {
    throw "No existe el modulo del worker: $workerDir"
}

# Docker es obligatorio para el build nativo (quarkus.native.container-build=true).
$docker = Get-Command docker -ErrorAction SilentlyContinue
if (-not $docker) {
    throw "No encontre docker. Instala/abre Docker Desktop para compilar la imagen nativa."
}

& $docker.Source info --format "{{.ServerVersion}}" *> $null
if ($LASTEXITCODE -ne 0) {
    throw "Docker no responde. Abre Docker Desktop y espera a que termine de iniciar."
}

Push-Location $workerDir

try {
    $goals = if ($Clean) { @("clean", "package") } else { @("package") }
    $mavenArgs = @("-B", "-ntp") + $goals + @(
        "-Dnative",
        "-DskipTests",
        "-Dquarkus.profile=lambda",
        "-Dquarkus.native.container-build=true"
    )

    Write-Host "Compilando worker nativo (profile lambda)..."
    & ".\mvnw.cmd" @mavenArgs

    if ($LASTEXITCODE -ne 0) {
        throw "El build nativo fallo con codigo $LASTEXITCODE."
    }
}
finally {
    Pop-Location
}

if (-not (Test-Path -LiteralPath $zipSource -PathType Leaf)) {
    throw "El build termino pero no genero $zipSource."
}

if (-not (Test-Path -LiteralPath $buildDir -PathType Container)) {
    New-Item -ItemType Directory -Path $buildDir -Force | Out-Null
}

Copy-Item -LiteralPath $zipSource -Destination $zipTarget -Force
$sizeMb = [math]::Round((Get-Item -LiteralPath $zipTarget).Length / 1MB, 1)

Write-Host ""
Write-Host "Listo: $zipTarget ($sizeMb MB)" -ForegroundColor Green
if ($sizeMb -gt 50) {
    Write-Warning "El zip supera 50 MB: AWS no acepta subida directa; habria que usar S3."
}
