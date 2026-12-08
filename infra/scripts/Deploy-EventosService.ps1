#Requires -Version 5.1
[CmdletBinding()]
param(
    [switch]$PlanOnly,
    [switch]$AutoApprove,
    [switch]$RebuildWorker,
    [switch]$SkipInit,
    [string]$PluginDir = ""
)

$ErrorActionPreference = "Stop"

$repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot "..\.."))
$terraformDir = Join-Path $repoRoot "infra\terraform"
$envFile = Join-Path $repoRoot ".env"

# Same simple parser style as Pedidos360 infra/scripts/_comun.ps1.
function Read-EnvFile {
    param([Parameter(Mandatory)][string]$Path)

    $values = @{}

    foreach ($line in Get-Content -LiteralPath $Path) {
        if ($null -eq $line) { continue }

        $trimmed = $line.Trim()
        if ($trimmed -eq "" -or $trimmed.StartsWith("#")) { continue }
        if ($trimmed.StartsWith("export ")) { $trimmed = $trimmed.Substring(7).TrimStart() }

        $idx = $trimmed.IndexOf("=")
        if ($idx -lt 1) { continue }

        $key = $trimmed.Substring(0, $idx).Trim()
        $value = $trimmed.Substring($idx + 1).Trim()

        if ($value.StartsWith("#")) {
            $value = ""
        }
        else {
            $commentIdx = $value.IndexOf(" #")
            if ($commentIdx -ge 0) { $value = $value.Substring(0, $commentIdx).Trim() }
        }

        if ($value.Length -ge 2) {
            $first = $value[0]
            $last = $value[$value.Length - 1]

            if (($first -eq '"' -and $last -eq '"') -or ($first -eq "'" -and $last -eq "'")) {
                $value = $value.Substring(1, $value.Length - 2)
            }
        }

        $values[$key] = $value
    }

    return $values
}

function Get-TerraformExe {
    $command = Get-Command terraform.exe -ErrorAction SilentlyContinue
    if ($command) { return $command.Source }

    $command = Get-Command terraform -ErrorAction SilentlyContinue
    if ($command) { return $command.Source }

    throw "No encontre terraform. Agrega terraform al PATH."
}

function Invoke-Terraform {
    param([Parameter(Mandatory)][string[]]$Arguments)

    & $script:terraformExe "-chdir=$script:terraformDir" @Arguments

    if ($LASTEXITCODE -ne 0) {
        throw "terraform $($Arguments[0]) fallo con codigo $LASTEXITCODE."
    }
}

$script:terraformExe = Get-TerraformExe
$script:terraformDir = $terraformDir

if (Test-Path -LiteralPath $envFile -PathType Leaf) {
    $envValues = Read-EnvFile -Path $envFile

    foreach ($key in $envValues.Keys) {
        $currentValue = [Environment]::GetEnvironmentVariable($key, "Process")

        if ([string]::IsNullOrEmpty($currentValue) -and -not [string]::IsNullOrEmpty($envValues[$key])) {
            [Environment]::SetEnvironmentVariable($key, $envValues[$key], "Process")
        }
    }
}

if (-not $env:AWS_REGION) { $env:AWS_REGION = "us-east-1" }
if (-not $env:AWS_DEFAULT_REGION) { $env:AWS_DEFAULT_REGION = $env:AWS_REGION }

# Copia el zip NATIVO del worker Quarkus antes del plan (aws_lambda_function usa filebase64sha256).
$workerDir = Join-Path $repoRoot "backend\ms-java21-quarkus-tickets-worker-v1"
$workerZipSource = Join-Path $workerDir "target\function.zip"
$lambdaBuildDir = Join-Path $terraformDir "build"
$lambdaZip = Join-Path $lambdaBuildDir "tickets-worker.zip"

if ($RebuildWorker -or -not (Test-Path -LiteralPath $workerZipSource -PathType Leaf)) {
    & (Join-Path $PSScriptRoot "Build-TicketsWorkerLambda.ps1")
}

if (-not (Test-Path -LiteralPath $workerZipSource -PathType Leaf)) {
    throw "No existe $workerZipSource. Ejecuta infra/scripts/Build-TicketsWorkerLambda.ps1."
}

if (-not (Test-Path -LiteralPath $lambdaBuildDir -PathType Container)) {
    New-Item -ItemType Directory -Path $lambdaBuildDir -Force | Out-Null
}

Copy-Item -LiteralPath $workerZipSource -Destination $lambdaZip -Force
Write-Host "Lambda nativa lista: $lambdaZip ($([math]::Round((Get-Item $lambdaZip).Length / 1MB, 1)) MB)"

$planFile = "tfplan"
$planPath = Join-Path $terraformDir $planFile

try {
    Invoke-Terraform @("fmt", "-check", "-recursive")

    $initArguments = @("init", "-input=false")
    if (-not [string]::IsNullOrWhiteSpace($PluginDir)) {
        $initArguments += "-plugin-dir=$PluginDir"
    }

    if (-not $SkipInit) {
        Invoke-Terraform @($initArguments)
    }
    else {
        Write-Host "Init omitido (-SkipInit): se reutiliza infra/terraform/.terraform."
    }
    Invoke-Terraform @("validate")
    Invoke-Terraform @("plan", "-input=false", "-out=$planFile")

    if ($PlanOnly) {
        Write-Host "Plan terminado. No se aplico ningun cambio."
        return
    }

    if (-not $AutoApprove) {
        Write-Host ""
        Write-Host "Revisa el plan anterior. Escribe APPLY para aplicar, cualquier otra cosa cancela."
        $answer = Read-Host "Confirmar"

        if ($answer -ne "APPLY") {
            Write-Host "Cancelado. No se aplico ningun cambio."
            return
        }
    }

    Invoke-Terraform @("apply", "-input=false", $planFile)
}
finally {
    if (Test-Path -LiteralPath $planPath -PathType Leaf) {
        Remove-Item -LiteralPath $planPath -Force
    }
}
