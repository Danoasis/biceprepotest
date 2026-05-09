<#
.SYNOPSIS
    Deploy the Azure Enterprise Platform Bicep library.

.DESCRIPTION
    Wrapper around `az deployment group create` that handles resource group
    creation, what-if previews, and environment-specific parameter files.
    Mirrors how enterprise teams wrap IaC tooling for consistent deployments.

.PARAMETER Environment
    Target environment: dev | staging | prod

.PARAMETER Location
    Azure region. Defaults to eastus.

.PARAMETER Preview
    Run az deployment what-if instead of a real deployment.
    Always run this first to review changes before applying.

.PARAMETER SubscriptionId
    Azure subscription ID. Defaults to the current az CLI subscription.

.EXAMPLE
    # Preview changes without deploying
    .\Deploy-Infrastructure.ps1 -Environment dev -Preview

    # Deploy to dev
    .\Deploy-Infrastructure.ps1 -Environment dev

    # Deploy to prod (requires confirmation)
    .\Deploy-Infrastructure.ps1 -Environment prod
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateSet('dev', 'staging', 'prod')]
    [string]$Environment,

    [string]$Location = 'eastus',

    [switch]$Preview,

    [string]$SubscriptionId = ''
)

# ─── Strict mode — fail on any unhandled error ────────────────────────────────
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ─── Colour helpers ───────────────────────────────────────────────────────────
function Write-Step  { param($msg) Write-Host "→ $msg"     -ForegroundColor Cyan }
function Write-Ok    { param($msg) Write-Host "✓ $msg"     -ForegroundColor Green }
function Write-Warn  { param($msg) Write-Host "⚠ $msg"     -ForegroundColor Yellow }
function Write-Fail  { param($msg) Write-Host "✗ $msg"     -ForegroundColor Red; exit 1 }

# ─── Derived variables ────────────────────────────────────────────────────────
$ResourceGroupName  = "rg-platform-$Environment"
$ParametersFile     = "$PSScriptRoot/$Environment.parameters.json"
$TemplateFile       = "$PSScriptRoot/main.bicep"
$DeploymentName     = "platform-$Environment-$(Get-Date -Format 'yyyyMMdd-HHmmss')"

Write-Host ""
Write-Host "  Azure Enterprise Platform — Bicep Deployment" -ForegroundColor White
Write-Host "  Environment : $Environment"                   -ForegroundColor Gray
Write-Host "  Resource Grp: $ResourceGroupName"             -ForegroundColor Gray
Write-Host "  Mode        : $(if ($Preview) { 'WHAT-IF (no changes)' } else { 'DEPLOY' })" -ForegroundColor $(if ($Preview) { 'Yellow' } else { 'Green' })
Write-Host ""

# ─── Prereq checks ────────────────────────────────────────────────────────────
Write-Step "Checking prerequisites..."

if (-not (Get-Command az -ErrorAction SilentlyContinue)) {
    Write-Fail "Azure CLI not found. Install from https://aka.ms/installazurecliwindows"
}

# Verify az login
$account = az account show 2>$null | ConvertFrom-Json
if (-not $account) { Write-Fail "Not logged in. Run: az login" }
Write-Ok "Logged in as: $($account.user.name) | Subscription: $($account.name)"

# Switch subscription if requested
if ($SubscriptionId) {
    Write-Step "Setting subscription to $SubscriptionId..."
    az account set --subscription $SubscriptionId
}

# Verify parameters file exists
if (-not (Test-Path $ParametersFile)) {
    Write-Fail "Parameters file not found: $ParametersFile"
}

# ─── Prod safety gate ─────────────────────────────────────────────────────────
if ($Environment -eq 'prod' -and -not $Preview) {
    Write-Warn "You are about to deploy to PRODUCTION."
    $confirm = Read-Host "Type 'yes' to continue"
    if ($confirm -ne 'yes') { Write-Warn "Deployment cancelled."; exit 0 }
}

# ─── Ensure resource group exists ─────────────────────────────────────────────
Write-Step "Ensuring resource group '$ResourceGroupName' exists in '$Location'..."

$rgExists = az group show --name $ResourceGroupName 2>$null
if (-not $rgExists) {
    Write-Step "Creating resource group..."
    az group create --name $ResourceGroupName --location $Location --tags environment=$Environment managedBy=bicep | Out-Null
    Write-Ok "Resource group created."
} else {
    Write-Ok "Resource group already exists."
}

# ─── Lint the Bicep template ──────────────────────────────────────────────────
Write-Step "Linting Bicep template..."
$lintResult = az bicep build --file $TemplateFile 2>&1
if ($LASTEXITCODE -ne 0) {
    Write-Fail "Bicep lint failed:`n$lintResult"
}
Write-Ok "Bicep lint passed."

# ─── What-if or Deploy ────────────────────────────────────────────────────────
if ($Preview) {
    Write-Step "Running what-if analysis (no resources will be created or modified)..."
    az deployment group what-if `
        --resource-group $ResourceGroupName `
        --template-file  $TemplateFile `
        --parameters     @$ParametersFile `
        --name           $DeploymentName

    if ($LASTEXITCODE -ne 0) { Write-Fail "What-if analysis failed." }
    Write-Ok "What-if complete. Review changes above before deploying."

} else {
    Write-Step "Deploying '$DeploymentName'..."
    $output = az deployment group create `
        --resource-group $ResourceGroupName `
        --template-file  $TemplateFile `
        --parameters     @$ParametersFile `
        --name           $DeploymentName `
        --output         json | ConvertFrom-Json

    if ($LASTEXITCODE -ne 0) { Write-Fail "Deployment failed. Check the Azure portal for details." }

    Write-Ok "Deployment succeeded!"
    Write-Host ""
    Write-Host "  Outputs:" -ForegroundColor White

    # Print key outputs in a readable format
    $outputs = $output.properties.outputs
    foreach ($key in $outputs.PSObject.Properties.Name) {
        Write-Host "    $key : $($outputs.$key.value)" -ForegroundColor Gray
    }
    Write-Host ""
}
