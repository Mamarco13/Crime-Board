# =============================================================================
# OpenCrime - Hito 3
# Enciende la infraestructura AWS del laboratorio y configura la alerta de gasto.
# =============================================================================
# Uso:
#   .\infra\scripts\lab-up.ps1 -AlertEmail tu@email.com
#   .\infra\scripts\lab-up.ps1 -AlertEmail tu@email.com -InstanceType t3.small
#   .\infra\scripts\lab-up.ps1 -AlertEmail tu@email.com -BudgetOnly
#   .\infra\scripts\lab-up.ps1 -AlertEmail tu@email.com -DryRun
#
# Requisitos: Terraform >= 1.10, AWS CLI v2 con credenciales, PowerShell 5.1+.
# El script crea recursos facturables (EC2, EBS, IPv4, Secrets Manager).
# =============================================================================

[CmdletBinding()]
param(
    [string]$AlertEmail = $env:BUDGET_ALERT_EMAIL,
    [string]$Region = "eu-west-1",
    [string]$InstanceType = "t3.micro",
    [string]$ImageTag = "sha-eb9556e",
    [switch]$NoBudget,
    [switch]$BudgetOnly,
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

function Write-JsonFile {
    param([string]$Path, $Value)
    $json = ConvertTo-Json -InputObject $Value -Depth 10
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    [IO.File]::WriteAllText($Path, $json, $utf8)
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

function Ensure-Budget {
    param([string]$AccountId, [string]$Email)

    $budgetName = "crime-board-lab"
    $budget = @{
        BudgetName  = $budgetName
        BudgetLimit = @{ Amount = "1"; Unit = "USD" }
        TimeUnit    = "MONTHLY"
        BudgetType  = "COST"
    }
    $notifications = @(
        @{
            Notification = @{
                NotificationType   = "ACTUAL"
                ComparisonOperator = "GREATER_THAN"
                Threshold          = 0.5
                ThresholdType      = "ABSOLUTE_VALUE"
            }
            Subscribers  = @(@{ SubscriptionType = "EMAIL"; Address = $Email })
        },
        @{
            Notification = @{
                NotificationType   = "FORECASTED"
                ComparisonOperator = "GREATER_THAN"
                Threshold          = 0.5
                ThresholdType      = "ABSOLUTE_VALUE"
            }
            Subscribers  = @(@{ SubscriptionType = "EMAIL"; Address = $Email })
        }
    )
    $budgetFile = Join-Path $env:TEMP "crime-board-budget.json"
    $notifFile = Join-Path $env:TEMP "crime-board-budget-notifications.json"

    $previous = $ErrorActionPreference
    $ErrorActionPreference = "SilentlyContinue"
    aws budgets describe-budget --account-id $AccountId --budget-name $budgetName --output json 2>$null | Out-Null
    $exists = ($LASTEXITCODE -eq 0)
    $ErrorActionPreference = $previous

    if (-not $exists) {
        if ([string]::IsNullOrWhiteSpace($Email)) {
            throw "No existe el budget '$budgetName'. Pasa -AlertEmail o define BUDGET_ALERT_EMAIL."
        }
        if ($DryRun) {
            Write-Host "[dry-run] crearia el budget 'crime-board-lab' con alertas > 0.5 USD"
            return
        }
        Write-JsonFile $budgetFile $budget
        Write-JsonFile $notifFile $notifications
        aws budgets create-budget --account-id $AccountId --budget "file://$budgetFile" --notifications-with-subscribers "file://$notifFile" | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "No se pudo crear el budget '$budgetName'." }
        Write-Host "Alerta creada: gasto real o previsto > 0.5 USD -> $Email" -ForegroundColor Yellow
        Remove-Item $budgetFile, $notifFile -Force -ErrorAction SilentlyContinue
        return
    }

    if ([string]::IsNullOrWhiteSpace($Email)) {
        Write-Host "El budget '$budgetName' ya existe; se mantiene su alerta actual." -ForegroundColor Yellow
        return
    }

    # Reemplaza solo las notificaciones de 0.5 USD para que el email quede actualizado.
    $existing = aws budgets describe-notifications-for-budget --account-id $AccountId --budget-name $budgetName --output json | ConvertFrom-Json
    foreach ($n in @($existing.Notifications)) {
        if ($null -eq $n) { continue }
        if ([double]$n.Threshold -eq 0.5 -and $n.ThresholdType -eq "ABSOLUTE_VALUE") {
            $clean = @{
                NotificationType   = $n.NotificationType
                ComparisonOperator = $n.ComparisonOperator
                Threshold          = $n.Threshold
                ThresholdType      = $n.ThresholdType
            }
            $old = Join-Path $env:TEMP "crime-board-old-notification.json"
            Write-JsonFile $old $clean
            if (-not $DryRun) {
                aws budgets delete-notification --account-id $AccountId --budget-name $budgetName --notification "file://$old" | Out-Null
            }
            Remove-Item $old -Force -ErrorAction SilentlyContinue
        }
    }

    foreach ($item in $notifications) {
        $nf = Join-Path $env:TEMP "crime-board-notification.json"
        $sf = Join-Path $env:TEMP "crime-board-subscribers.json"
        Write-JsonFile $nf $item.Notification
        Write-JsonFile $sf $item.Subscribers
        if (-not $DryRun) {
            aws budgets create-notification --account-id $AccountId --budget-name $budgetName --notification "file://$nf" --subscribers "file://$sf" | Out-Null
            if ($LASTEXITCODE -ne 0) { throw "No se pudo configurar la notificacion de 0.5 USD." }
        }
    }
    Write-Host "Alerta actualizada: gasto real o previsto > 0.5 USD -> $Email" -ForegroundColor Yellow
    Remove-Item $budgetFile, $notifFile -Force -ErrorAction SilentlyContinue
}

# -----------------------------------------------------------------------------
# 1. Comprobaciones previas
# -----------------------------------------------------------------------------
Require-Tool terraform
Require-Tool aws
if (-not (Test-Path $BootstrapDir)) { throw "No existe $BootstrapDir" }
if (-not (Test-Path $LabDir)) { throw "No existe $LabDir" }

Write-Host "==> Comprobando credenciales AWS" -ForegroundColor Cyan
aws sts get-caller-identity --output json | Out-Null
if ($LASTEXITCODE -ne 0) { throw "AWS CLI no tiene credenciales validas." }
$AccountId = (@(aws sts get-caller-identity --query Account --output text) -join "").Trim()

Write-Host "==> Detectando IP publica del operador" -ForegroundColor Cyan
$PublicIp = (Invoke-RestMethod -Uri "https://checkip.amazonaws.com" -TimeoutSec 15).Trim()
if ($PublicIp -notmatch '^\d{1,3}(\.\d{1,3}){3}$') {
    throw "No se pudo detectar una IPv4 publica valida: $PublicIp"
}
Write-Host "Cuenta: $AccountId | Region: $Region | IP: $PublicIp/32"

$existing = (@(aws ec2 describe-instances --filters "Name=tag:Project,Values=crime-board" "Name=instance-state-name,Values=pending,running,stopping,stopped" --query "Reservations[].Instances[].InstanceId" --output text) -join "").Trim()
if ($existing -and $existing -ne "None") {
    throw "Ya hay instancias del proyecto activas ($existing). Ejecuta lab-down.ps1 antes de volver a encender."
}

# -----------------------------------------------------------------------------
# 2. Alerta de gasto (antes de crear recursos)
# -----------------------------------------------------------------------------
if (-not $NoBudget) {
    Write-Host "==> Configurando alerta de gasto > 0.5 USD" -ForegroundColor Cyan
    Ensure-Budget -AccountId $AccountId -Email $AlertEmail
} else {
    Write-Host "==> Alerta de gasto omitida (-NoBudget)" -ForegroundColor Yellow
}

if ($BudgetOnly) {
    Write-Host "Budget configurado. No se crean recursos AWS." -ForegroundColor Green
    return
}

# -----------------------------------------------------------------------------
# 3. Backend remoto (S3) y laboratorio
# -----------------------------------------------------------------------------
Write-Host "==> Inicializando y aplicando backend remoto" -ForegroundColor Cyan
Invoke-Terraform $BootstrapDir @("init", "-input=false")
Invoke-Terraform $BootstrapDir @("apply", "-auto-approve", "-input=false")

$StateBucket = $null
if (-not $DryRun) {
    $backendConfig = (& terraform "-chdir=$BootstrapDir" output -raw backend_config)
    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($backendConfig)) {
        throw "No se pudo obtener backend_config del bootstrap."
    }
    Set-Content -Path $BackendFile -Value $backendConfig -Encoding ascii
    $m = [regex]::Match($backendConfig, 'bucket\s*=\s*"([^"]+)"')
    if ($m.Success) { $StateBucket = $m.Groups[1].Value }
}

Write-Host "==> Aplicando laboratorio (VPC, EC2, EBS, Secrets Manager, OIDC)" -ForegroundColor Cyan
Invoke-Terraform $LabDir @("init", "-reconfigure", "-backend-config=$BackendFile")
$applyArgs = @(
    "apply", "-auto-approve", "-input=false",
    "-var=aws_region=$Region",
    "-var=allowed_ingress_cidr=$PublicIp/32",
    "-var=instance_type=$InstanceType",
    "-var=ghcr_image_tag=$ImageTag"
)
if ($StateBucket) { $applyArgs += "-var=terraform_state_bucket=$StateBucket" }
Invoke-Terraform $LabDir $applyArgs

if (-not $DryRun) {
    $instanceId = (& terraform "-chdir=$LabDir" output -raw instance_id)
    $instanceIp = (& terraform "-chdir=$LabDir" output -raw instance_public_ip)
    $auditRole = (& terraform "-chdir=$LabDir" output -raw github_audit_role_arn)
    $deployRole = (& terraform "-chdir=$LabDir" output -raw github_deploy_role_arn)
    Write-Host ""
    Write-Host "Sistema encendido." -ForegroundColor Green
    Write-Host "  Instancia : $instanceId"
    Write-Host "  IP publica: $instanceIp"
    Write-Host "  SSM       : aws ssm start-session --target $instanceId --region $Region"
    Write-Host "  Audit ARN : $auditRole"
    Write-Host "  Deploy ARN: $deployRole"
    Write-Host "  Apagar    : .\infra\scripts\lab-down.ps1 -KeepBackend"
    Write-Host ""
    Write-Host "AVISO: EC2, EBS, IPv4 y Secrets Manager son facturables mientras existan." -ForegroundColor Yellow
    Write-Host "Ejecuta lab-down.ps1 -KeepBackend al terminar la demo." -ForegroundColor Yellow
}
