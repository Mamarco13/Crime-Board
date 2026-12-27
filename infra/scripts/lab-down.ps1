# =============================================================================
# OpenCrime - Hito 3
# Apaga y destruye la infraestructura AWS del laboratorio.
# =============================================================================
# Uso:
#   .\infra\scripts\lab-down.ps1
#   .\infra\scripts\lab-down.ps1 -KeepBackend   # conserva el bucket de estado
#
# Por defecto destruye tambien el backend S3 para dejar coste cero.
# El budget de alertas NO se elimina: es gratuito y sigue vigilando la cuenta.
# =============================================================================

[CmdletBinding()]
param(
    [switch]$KeepBackend,
    [switch]$DryRun
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$BootstrapDir = Join-Path $RepoRoot "infra\bootstrap"
$LabDir = Join-Path $RepoRoot "infra\environments\lab"
$BackendFile = Join-Path $LabDir "backend.hcl"

function Require-Tool {
    param([string]$Name)
    if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) {
        throw "No se encuentra '$Name' en PATH."
    }
}

function Invoke-Terraform {
    param([string]$Directory, [string[]]$Arguments)
    Write-Host ("  terraform " + ($Arguments -join " ")) -ForegroundColor DarkGray
    if ($DryRun) { return }
    & terraform "-chdir=$Directory" @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "terraform fallo con codigo $LASTEXITCODE"
    }
}

function Test-S3Bucket {
    param([string]$Bucket)
    $previous = $ErrorActionPreference
    $ErrorActionPreference = "SilentlyContinue"
    aws s3api head-bucket --bucket $Bucket 2>$null | Out-Null
    $ok = ($LASTEXITCODE -eq 0)
    $ErrorActionPreference = $previous
    return $ok
}

Require-Tool terraform
Require-Tool aws

# -----------------------------------------------------------------------------
# 1. Destruir el laboratorio si el backend sigue disponible
# -----------------------------------------------------------------------------
$backendAvailable = $false
if (Test-Path $BackendFile) {
    $line = Get-Content $BackendFile | Where-Object { $_ -match '^\s*bucket\s*=' } | Select-Object -First 1
    $m = if ($null -ne $line) { [regex]::Match($line, '"([^"]+)"') } else { $null }
    if ($null -ne $m -and $m.Success) {
        $bucket = $m.Groups[1].Value
        $backendAvailable = Test-S3Bucket -Bucket $bucket
    }
}

if ($backendAvailable) {
    Write-Host "==> Destruyendo laboratorio (Terraform destroy)" -ForegroundColor Cyan
    Invoke-Terraform $LabDir @("init", "-reconfigure", "-backend-config=$BackendFile")
    Invoke-Terraform $LabDir @("destroy", "-auto-approve", "-input=false")
} else {
    Write-Host "==> Backend remoto no disponible; se omite el destroy del laboratorio." -ForegroundColor Yellow
    $left = (@(aws ec2 describe-instances --filters "Name=tag:Project,Values=crime-board" "Name=instance-state-name,Values=pending,running,stopping,stopped" --query "Reservations[].Instances[].InstanceId" --output text) -join "").Trim()
    if ($left -and $left -ne "None") {
        Write-Warning "Hay instancias del proyecto sin backend: $left"
        Write-Warning "No se pueden destruir sin el state. Revisa AWS antes de continuar."
    }
}

# -----------------------------------------------------------------------------
# 2. Destruir el backend remoto (coste cero) salvo -KeepBackend
# -----------------------------------------------------------------------------
if (-not $KeepBackend) {
    Write-Host "==> Destruyendo backend S3 (force_destroy)" -ForegroundColor Cyan
    Invoke-Terraform $BootstrapDir @("init", "-input=false")
    if ($backendAvailable) {
        # El bucket versionado conserva versiones y delete markers. Hay que
        # actualizar force_destroy en el estado antes de destruirlo para que
        # Terraform elimine todas las versiones y no falle con BucketNotEmpty.
        Invoke-Terraform $BootstrapDir @("apply", "-auto-approve", "-input=false", "-var=force_destroy_state_bucket=true")
    }
    Invoke-Terraform $BootstrapDir @("destroy", "-auto-approve", "-input=false", "-var=force_destroy_state_bucket=true")
    if (-not $DryRun) {
        Remove-Item $BackendFile -Force -ErrorAction SilentlyContinue
    }
} else {
    Write-Host "==> Backend S3 conservado (-KeepBackend). Coste residual: ~0.001 USD/mes." -ForegroundColor Yellow
}

if ($DryRun) {
    Write-Host "[dry-run] No se ha modificado nada." -ForegroundColor Yellow
    return
}

# -----------------------------------------------------------------------------
# 3. Verificacion de apagado
# -----------------------------------------------------------------------------
Write-Host "==> Verificando que no quedan recursos" -ForegroundColor Cyan
$instances = (@(aws ec2 describe-instances --filters "Name=tag:Project,Values=crime-board" "Name=instance-state-name,Values=pending,running,stopping,stopped" --query "Reservations[].Instances[].InstanceId" --output text) -join "").Trim()
$volumes = (@(aws ec2 describe-volumes --filters "Name=tag:Project,Values=crime-board" --query "Volumes[].VolumeId" --output text) -join "").Trim()
$secrets = (@(aws secretsmanager list-secrets --query "SecretList[?starts_with(Name,'crime-board-hito3-lab')].Name" --output text) -join "").Trim()
$vpcs = (@(aws ec2 describe-vpcs --filters "Name=tag:Project,Values=crime-board" --query "Vpcs[].VpcId" --output text) -join "").Trim()
$iamRoles = (@(aws iam list-roles --query "Roles[?starts_with(RoleName,'crime-board')].RoleName" --output text) -join "").Trim()
$iamProfiles = (@(aws iam list-instance-profiles --query "InstanceProfiles[?starts_with(InstanceProfileName,'crime-board')].InstanceProfileName" --output text) -join "").Trim()
$stateBuckets = if ($KeepBackend) { "" } else { (@(aws s3api list-buckets --query "Buckets[?starts_with(Name,'crime-board-tfstate-')].Name" --output text) -join "").Trim() }

$remaining = @()
if ($instances -and $instances -ne "None") { $remaining += "EC2: $instances" }
if ($volumes -and $volumes -ne "None") { $remaining += "EBS: $volumes" }
if ($secrets -and $secrets -ne "None") { $remaining += "Secrets: $secrets" }
if ($vpcs -and $vpcs -ne "None") { $remaining += "VPC: $vpcs" }
if ($iamRoles -and $iamRoles -ne "None") { $remaining += "IAM roles: $iamRoles" }
if ($iamProfiles -and $iamProfiles -ne "None") { $remaining += "IAM profiles: $iamProfiles" }
if ($stateBuckets -and $stateBuckets -ne "None") { $remaining += "S3 state: $stateBuckets" }

if ($remaining.Count -gt 0) {
    Write-Host "Quedan recursos:" -ForegroundColor Red
    $remaining | ForEach-Object { Write-Host "  $_" -ForegroundColor Red }
    throw "El apagado no esta completo. Revisa los recursos anteriores."
}

Write-Host ""
Write-Host "Sistema apagado. No quedan EC2, EBS, secretos ni VPC del Hito 3." -ForegroundColor Green
if (-not $KeepBackend) {
    Write-Host "Backend S3 destruido. Coste recurrente: 0 USD." -ForegroundColor Green
}
Write-Host "El budget 'crime-board-lab' sigue activo (gratuito) con alertas > 0.5 USD." -ForegroundColor Green
