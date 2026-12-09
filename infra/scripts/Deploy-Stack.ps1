#Requires -Version 5.1
<#
.SYNOPSIS
    Despliega la arquitectura completa de EventPass en AWS (ECS Fargate).
.DESCRIPTION
    Wrapper de infra/scripts/Deploy-EventosService.ps1: carga .env, construye el
    zip nativo del worker si hace falta y ejecuta init/fmt/validate/plan/apply
    sobre todo infra/terraform.
.EXAMPLE
    .\infra\scripts\Deploy-Stack.ps1 -PlanOnly
    .\infra\scripts\Deploy-Stack.ps1 -AutoApprove
#>
[CmdletBinding()]
param(
    [switch]$PlanOnly,
    [switch]$AutoApprove,
    [switch]$RebuildWorker,
    [switch]$SkipInit,
    [string]$PluginDir = ""
)

$deployScript = Join-Path $PSScriptRoot "Deploy-EventosService.ps1"

& $deployScript @PSBoundParameters
