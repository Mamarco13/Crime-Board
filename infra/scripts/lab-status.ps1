# =============================================================================
# OpenCrime - Hito 3
# Muestra el estado actual del laboratorio y del presupuesto.
# =============================================================================

[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

if (-not (Get-Command aws -ErrorAction SilentlyContinue)) {
    throw "No se encuentra 'aws' en PATH."
}

Write-Host "==> Consultando AWS" -ForegroundColor Cyan
aws sts get-caller-identity --output json | Out-Null
if ($LASTEXITCODE -ne 0) { throw "AWS CLI no tiene credenciales validas." }
$accountId = (@(aws sts get-caller-identity --query Account --output text) -join "").Trim()

$instances = (aws ec2 describe-instances --filters "Name=tag:Project,Values=crime-board" "Name=instance-state-name,Values=pending,running,stopping,stopped" --query "Reservations[].Instances[].{Id:InstanceId,State:State.Name,Type:InstanceType,Ip:PublicIpAddress}" --output json | ConvertFrom-Json)
$volumes = (aws ec2 describe-volumes --filters "Name=tag:Project,Values=crime-board" --query "Volumes[].{Id:VolumeId,Size:Size,State:State,Encrypted:Encrypted}" --output json | ConvertFrom-Json)
$secrets = (aws secretsmanager list-secrets --query "SecretList[?starts_with(Name,'crime-board-hito3-lab')].{Name:Name,LastChanged:LastChangedDate}" --output json | ConvertFrom-Json)
$vpcs = (aws ec2 describe-vpcs --filters "Name=tag:Project,Values=crime-board" --query "Vpcs[].{Id:VpcId,Cidr:CidrBlock}" --output json | ConvertFrom-Json)
$eips = (aws ec2 describe-addresses --query "Addresses[].{Ip:PublicIp,Instance:InstanceId}" --output json | ConvertFrom-Json)

$instanceCount = @($instances).Count
$volumeCount = @($volumes).Count
$secretCount = @($secrets).Count
$vpcCount = @($vpcs).Count
$eipCount = @($eips).Count

Write-Host ""
Write-Host "Cuenta AWS: $accountId" -ForegroundColor White
if ($instanceCount -gt 0) {
    Write-Host "Estado: ENCENDIDO" -ForegroundColor Yellow
} else {
    Write-Host "Estado: APAGADO" -ForegroundColor Green
}
Write-Host "  EC2 activas : $instanceCount"
Write-Host "  EBS         : $volumeCount"
Write-Host "  Secretos    : $secretCount"
Write-Host "  VPC         : $vpcCount"
Write-Host "  IPs elasticas: $eipCount"

if ($instanceCount -gt 0) {
    Write-Host ""
    $instances | Format-Table -AutoSize | Out-String | Write-Host
}
if ($volumeCount -gt 0) {
    Write-Host ""
    $volumes | Format-Table -AutoSize | Out-String | Write-Host
}

Write-Host "==> Consultando budget 'crime-board-lab'" -ForegroundColor Cyan
$budget = $null
try {
    $budget = (aws budgets describe-budget --account-id $accountId --budget-name "crime-board-lab" --output json 2>$null) | ConvertFrom-Json
} catch {
    $budget = $null
}
if ($null -ne $budget -and $null -ne $budget.Budget) {
    Write-Host ("  Limite     : " + $budget.Budget.BudgetLimit.Amount + " " + $budget.Budget.BudgetLimit.Unit)
    Write-Host ("  Gasto real : " + $budget.Budget.CalculatedSpend.ActualSpend.Amount + " " + $budget.Budget.CalculatedSpend.ActualSpend.Unit)
    Write-Host ("  Prevision  : " + $budget.Budget.CalculatedSpend.ForecastedSpend.Amount + " " + $budget.Budget.CalculatedSpend.ForecastedSpend.Unit)
    Write-Host "  Alertas    : > 0.5 USD (real y previsto)"
} else {
    Write-Host "  No existe el budget 'crime-board-lab'." -ForegroundColor Yellow
}

Write-Host ""
if ($instanceCount -eq 0 -and $volumeCount -eq 0 -and $secretCount -eq 0 -and $vpcCount -eq 0) {
    Write-Host "No hay recursos del Hito 3 activos." -ForegroundColor Green
} else {
    Write-Host "Hay recursos activos. Recuerda ejecutar lab-down.ps1 al terminar." -ForegroundColor Yellow
}
