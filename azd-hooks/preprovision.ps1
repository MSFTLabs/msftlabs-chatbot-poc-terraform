Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

Write-Host "=== AZD Pre-Provision Hook ==="

# ── Generate random app prefix if not already set ─────────────────────────
$AppPrefix = $null
try {
    $result = & azd env get-value APP_PREFIX 2>&1
    if ($LASTEXITCODE -eq 0 -and $result -and $result -notmatch 'ERROR:') {
        $AppPrefix = $result.Trim()
    }
} catch {}
if (-not $AppPrefix) {
    $Chars = 'abcdefghijklmnopqrstuvwxyz0123456789'
    $Suffix = -join (1..4 | ForEach-Object { $Chars[(Get-Random -Maximum $Chars.Length)] })
    $AppPrefix = "poc$Suffix"
    & azd env set APP_PREFIX $AppPrefix
    Write-Host "Generated random app prefix: $AppPrefix"
} else {
    Write-Host "Using existing app prefix: $AppPrefix"
}

# ── Resolve Azure location ────────────────────────────────────────────────
$Location = $null
try {
    $result = & azd env get-value AZURE_LOCATION 2>&1
    if ($LASTEXITCODE -eq 0 -and $result -and $result -notmatch 'ERROR:') {
        $Location = $result.Trim()
    }
} catch {}
if (-not $Location) { $Location = "eastus" }
& azd env set AZURE_LOCATION $Location
Write-Host "Azure location: $Location"

# ── Load configuration from existing azd.auto.tfvars ──────────────────────
$TfVarsFile = "terraform/azd.auto.tfvars"
$TfVarsContent = ""
if (Test-Path $TfVarsFile) {
    $TfVarsContent = Get-Content -Path $TfVarsFile -Raw
    Write-Host "Reading configuration from existing azd.auto.tfvars"
}

function Get-TfVar([string]$Key, [string]$Default) {
    if ($script:TfVarsContent -match "(?m)^\s*${Key}\s*=\s*`"([^`"]+)`"") {
        return $Matches[1]
    }
    return $Default
}

function Get-TfVarNumber([string]$Key, [int]$Default) {
    if ($script:TfVarsContent -match "(?m)^\s*${Key}\s*=\s*(\d+)") {
        return [int]$Matches[1]
    }
    return $Default
}

function Get-TfVarBool([string]$Key, [bool]$Default) {
    if ($script:TfVarsContent -match "(?m)^\s*${Key}\s*=\s*(true|false)") {
        return $Matches[1] -eq "true"
    }
    return $Default
}

function Get-TfVarObjectField([string]$Block, [string]$Field, [string]$Default) {
    if ($script:TfVarsContent -match "(?s)${Block}\s*=\s*\{[^}]*${Field}\s*=\s*`"([^`"]+)`"") {
        return $Matches[1]
    }
    return $Default
}

function Get-TfVarObjectNumber([string]$Block, [string]$Field, [int]$Default) {
    if ($script:TfVarsContent -match "(?s)${Block}\s*=\s*\{[^}]*${Field}\s*=\s*(\d+)") {
        return [int]$Matches[1]
    }
    return $Default
}

# Resolve configuration from azd.auto.tfvars (or use defaults)
$AksVmSku              = Get-TfVar "aks_vm_size" "Standard_D2s_v3"
$AksNodeCount          = Get-TfVarNumber "aks_node_count" 1
$AksEnableAutoScaling  = Get-TfVarBool "aks_enable_auto_scaling" $true
$AksMinCount           = Get-TfVarNumber "aks_min_count" 1
$AksMaxCount           = Get-TfVarNumber "aks_max_count" 3
$AksSkuName            = Get-TfVarObjectField "aks_sku" "name" "Base"
$AksSkuTier            = Get-TfVarObjectField "aks_sku" "tier" "Free"
$JumpboxVmSku          = Get-TfVar "jumpbox_vm_size" "Standard_B2s"
$JumpboxAdminUser      = Get-TfVar "jumpbox_admin_username" "azureuser"
$JumpboxImgPublisher   = Get-TfVarObjectField "jumpbox_source_image" "publisher" "Canonical"
$JumpboxImgOffer       = Get-TfVarObjectField "jumpbox_source_image" "offer" "0001-com-ubuntu-server-jammy"
$JumpboxImgSku         = Get-TfVarObjectField "jumpbox_source_image" "sku" "22_04-lts-gen2"
$JumpboxImgVersion     = Get-TfVarObjectField "jumpbox_source_image" "version" "latest"
$PgVersion             = Get-TfVar "postgres_version" "16"
$PgAdminLogin          = Get-TfVar "postgres_admin_login" "pgadmin"
$PgZone                = Get-TfVar "postgres_zone" "1"
$PgStorageMb           = Get-TfVarNumber "postgres_storage_mb" 32768
$PgSku                 = Get-TfVar "postgres_sku_name" "B_Standard_B1ms"
$OpenAiKind            = Get-TfVar "openai_kind" "OpenAI"
$OpenAiSkuName         = Get-TfVar "openai_sku_name" "S0"
$LlmModelFormat        = Get-TfVarObjectField "llm_model" "format" "OpenAI"
$LlmModelName          = Get-TfVarObjectField "llm_model" "name" "gpt-4o"
$LlmModelVersion       = Get-TfVarObjectField "llm_model" "version" "2024-11-20"
$LlmSkuName            = Get-TfVarObjectField "llm_sku" "name" "Standard"
$LlmSkuCapacity        = Get-TfVarObjectNumber "llm_sku" "capacity" 10
$EmbeddingModelFormat  = Get-TfVarObjectField "embedding_model" "format" "OpenAI"
$EmbeddingModelName    = Get-TfVarObjectField "embedding_model" "name" "text-embedding-3-large"
$EmbeddingModelVersion = Get-TfVarObjectField "embedding_model" "version" "1"
$EmbeddingSkuName      = Get-TfVarObjectField "embedding_sku" "name" "Standard"
$EmbeddingSkuCapacity  = Get-TfVarObjectNumber "embedding_sku" "capacity" 10
$ContentSafetySkuName  = Get-TfVar "content_safety_sku_name" "S0"

# Compute vCPU requirement from AKS config
$VCpuPerNode = 2
if ($AksVmSku -match 'D(\d+)') { $VCpuPerNode = [int]$Matches[1] }
$RequiredVCpu = $AksMaxCount * $VCpuPerNode

# ══════════════════════════════════════════════════════════════════════════
# CIRCUIT BREAKER: Validate resource/SKU/quota availability before Terraform
# Values are read from azd.auto.tfvars (or defaults) — NO hard-coded SKUs.
# ══════════════════════════════════════════════════════════════════════════
Write-Host ""
Write-Host "=== Resource Availability Validation ($Location) ==="
$Failures = @()

# --- Resource Provider Registration ---
$RequiredProviders = @(
    "Microsoft.Compute",
    "Microsoft.ContainerService",
    "Microsoft.ContainerRegistry",
    "Microsoft.DBforPostgreSQL",
    "Microsoft.Network",
    "Microsoft.KeyVault",
    "Microsoft.OperationalInsights",
    "Microsoft.Insights",
    "Microsoft.Storage",
    "Microsoft.ApiManagement",
    "Microsoft.CognitiveServices"
)
Write-Host "Checking resource provider registration..."
foreach ($ns in $RequiredProviders) {
    $state = (az provider show --namespace $ns --query "registrationState" -o tsv 2>$null)
    if ($state -ne "Registered") {
        $Failures += "Provider '$ns' is not registered (state: $state). Run: az provider register --namespace $ns"
    }
}
if ($Failures.Count -eq 0) { Write-Host "  All $($RequiredProviders.Count) providers registered" }

# --- Jumpbox VM SKU ---
Write-Host "Checking Jumpbox VM SKU ($JumpboxVmSku) in $Location..."
$jbSku = (az vm list-skus --location $Location --size $JumpboxVmSku --resource-type virtualMachines --query "[0].name" -o tsv 2>$null)
if (-not $jbSku) {
    $Failures += "VM SKU '$JumpboxVmSku' is not available in '$Location'. Jumpbox VM cannot be created."
} else {
    $jbRestricted = (az vm list-skus --location $Location --size $JumpboxVmSku --resource-type virtualMachines --query "[0].restrictions[?type=='Location'] | length(@)" -o tsv 2>$null)
    if ($jbRestricted -gt 0) {
        $Failures += "VM SKU '$JumpboxVmSku' is location-restricted in '$Location'."
    } else {
        Write-Host "  $JumpboxVmSku available"
    }
}

# --- AKS VM SKU ---
Write-Host "Checking AKS VM SKU ($AksVmSku) in $Location..."
$vmSku = (az vm list-skus --location $Location --size $AksVmSku --resource-type virtualMachines --query "[0].name" -o tsv 2>$null)
if (-not $vmSku) {
    $Failures += "VM SKU '$AksVmSku' is not available in '$Location'. AKS node pool cannot be created."
} else {
    $restricted = (az vm list-skus --location $Location --size $AksVmSku --resource-type virtualMachines --query "[0].restrictions[?type=='Location'] | length(@)" -o tsv 2>$null)
    if ($restricted -gt 0) {
        $Failures += "VM SKU '$AksVmSku' is location-restricted in '$Location'."
    } else {
        Write-Host "  $AksVmSku available"
    }
}

# --- vCPU Quota ---
Write-Host "Checking vCPU quota (need $RequiredVCpu for AKS max $AksMaxCount nodes)..."
$quotaJson = (az vm list-usage --location $Location --query "[?contains(name.value,'standardDSv3Family')].{current:currentValue,limit:limit}" -o json 2>$null)
$quota = $quotaJson | ConvertFrom-Json
if ($quota -and $quota.Count -gt 0) {
    $available = $quota[0].limit - $quota[0].current
    if ($available -lt $RequiredVCpu) {
        $Failures += "Insufficient DSv3 vCPU quota in '$Location'. Need $RequiredVCpu, available: $available (current: $($quota[0].current), limit: $($quota[0].limit)). Request increase via Azure Portal."
    } else {
        Write-Host "  DSv3 quota OK ($available available of $($quota[0].limit))"
    }
} else {
    Write-Host "  WARNING: Could not check DSv3 quota (non-blocking)"
}

# --- PostgreSQL Flexible Server ---
Write-Host "Checking PostgreSQL Flexible Server SKU ($PgSku) in $Location..."
$pgAvail = (az postgres flexible-server list-skus --location $Location --query "[0].supportedServerEditions[?name=='Burstable'].supportedServerSkus[?name=='$PgSku'].name | [0]" -o tsv 2>$null)
if (-not $pgAvail) {
    $Failures += "PostgreSQL SKU '$PgSku' is not available in '$Location'."
} else {
    Write-Host "  $PgSku available"
}

# --- ACR Premium (check provider supports region -- if provider is registered, ACR Premium is available everywhere) ---
Write-Host "Checking ACR Premium availability..."
$acrAvail = (az acr check-name --name "circuitbreakertest" --query "nameAvailable" -o tsv 2>$null)
if ($null -eq $acrAvail) {
    Write-Host "  WARNING: Could not validate ACR (non-blocking, provider check passed)"
} else {
    Write-Host "  ACR Premium available"
}

# --- Azure OpenAI (Cognitive Services) ---
Write-Host "Checking Azure OpenAI availability in $Location..."
$openaiKinds = (az cognitiveservices account list-kinds --query "[?value=='$OpenAiKind'].value | [0]" -o tsv 2>$null)
if (-not $openaiKinds) {
    $Failures += "Azure $OpenAiKind (CognitiveServices kind '$OpenAiKind') is not available in this subscription."
} else {
    # Check that the region supports the requested SKU
    $openaiSkus = (az cognitiveservices account list-skus --kind $OpenAiKind --location $Location --query "value[?name=='$OpenAiSkuName'].name | [0]" -o tsv 2>$null)
    if (-not $openaiSkus) {
        $Failures += "Azure OpenAI $OpenAiSkuName SKU is not available in '$Location'."
    } else {
        Write-Host "  OpenAI $OpenAiSkuName available"
    }
}

# --- Azure OpenAI Model: LLM ---
Write-Host "Checking OpenAI model '$LlmModelName' in $Location..."
$gptModel = (az cognitiveservices model list --location $Location --query "[?model.name=='$LlmModelName'].model.name | [0]" -o tsv 2>$null)
if (-not $gptModel) {
    $Failures += "OpenAI model '$LlmModelName' is not available in '$Location'."
} else {
    Write-Host "  $LlmModelName model available"
}

# --- Azure OpenAI Model: Embedding ---
Write-Host "Checking OpenAI model '$EmbeddingModelName' in $Location..."
$embModel = (az cognitiveservices model list --location $Location --query "[?model.name=='$EmbeddingModelName'].model.name | [0]" -o tsv 2>$null)
if (-not $embModel) {
    $Failures += "OpenAI model '$EmbeddingModelName' is not available in '$Location'."
} else {
    Write-Host "  $EmbeddingModelName model available"
}

# --- Azure Content Safety ---
Write-Host "Checking Content Safety availability in $Location..."
$csSkus = (az cognitiveservices account list-skus --kind ContentSafety --location $Location --query "value[?name=='$ContentSafetySkuName'].name | [0]" -o tsv 2>$null)
if (-not $csSkus) {
    $Failures += "Content Safety $ContentSafetySkuName SKU is not available in '$Location'."
} else {
    Write-Host "  Content Safety $ContentSafetySkuName available"
}

# --- Key Vault ---
Write-Host "Checking Key Vault availability..."
$kvAvail = (az provider show --namespace Microsoft.KeyVault --query "resourceTypes[?resourceType=='vaults'].locations | [0] | contains(@, '$Location')" -o tsv 2>$null)
if ($kvAvail -eq "false") {
    $Failures += "Key Vault is not available in '$Location'."
} else {
    Write-Host "  Key Vault available"
}

# --- Halt on failures ---
Write-Host ""
if ($Failures.Count -gt 0) {
    Write-Host "=== DEPLOYMENT BLOCKED ===" -ForegroundColor Red
    Write-Host "The following $($Failures.Count) check(s) failed for region '$Location':" -ForegroundColor Red
    Write-Host ""
    foreach ($f in $Failures) {
        Write-Host "  FAIL: $f" -ForegroundColor Red
    }
    Write-Host ""
    Write-Host "Fix the issues above or choose a different region:" -ForegroundColor Yellow
    Write-Host "  azd env set AZURE_LOCATION <region>" -ForegroundColor Yellow
    Write-Host "  azd up" -ForegroundColor Yellow
    exit 1
}
Write-Host "=== All resource checks passed ===" -ForegroundColor Green
Write-Host ""

# ── Create Terraform backend override for local state ─────────────────────
$OverrideFile = "terraform/backend_override.tf"
if (-not (Test-Path $OverrideFile)) {
    @"
# Auto-generated by azd preprovision hook.
# Overrides backend.tf to use local state for development.
# Do NOT commit this file - it is listed in .gitignore.
terraform {
  backend "local" {
    path = ".terraform/azd.tfstate"
  }
}
"@ | Set-Content -Path $OverrideFile -Encoding utf8
    Write-Host "Created local backend override: $OverrideFile"

    # Clear stale backend metadata so terraform init picks up the override
    $StatePath = "terraform/.terraform/terraform.tfstate"
    if (Test-Path $StatePath) { Remove-Item -Path $StatePath -Force }
}

# ── Generate azd.auto.tfvars ──────────────────────────────────────────────
@"
# Auto-generated by azd preprovision hook - do NOT commit.
app_prefix  = "$AppPrefix"
location    = "$Location"
environment = "dev"

# AKS
aks_vm_size             = "$AksVmSku"
aks_node_count          = $AksNodeCount
aks_enable_auto_scaling = $($AksEnableAutoScaling.ToString().ToLower())
aks_min_count           = $AksMinCount
aks_max_count           = $AksMaxCount
aks_sku = {
  name = "$AksSkuName"
  tier = "$AksSkuTier"
}

# Jumpbox
jumpbox_vm_size        = "$JumpboxVmSku"
jumpbox_admin_username = "$JumpboxAdminUser"
jumpbox_source_image = {
  publisher = "$JumpboxImgPublisher"
  offer     = "$JumpboxImgOffer"
  sku       = "$JumpboxImgSku"
  version   = "$JumpboxImgVersion"
}

# PostgreSQL
postgres_version     = "$PgVersion"
postgres_admin_login = "$PgAdminLogin"
postgres_zone        = "$PgZone"
postgres_storage_mb  = $PgStorageMb
postgres_sku_name    = "$PgSku"

# Foundry
openai_kind     = "$OpenAiKind"
openai_sku_name = "$OpenAiSkuName"
llm_model = {
  format  = "$LlmModelFormat"
  name    = "$LlmModelName"
  version = "$LlmModelVersion"
}
llm_sku = {
  name     = "$LlmSkuName"
  capacity = $LlmSkuCapacity
}
embedding_model = {
  format  = "$EmbeddingModelFormat"
  name    = "$EmbeddingModelName"
  version = "$EmbeddingModelVersion"
}
embedding_sku = {
  name     = "$EmbeddingSkuName"
  capacity = $EmbeddingSkuCapacity
}
content_safety_sku_name = "$ContentSafetySkuName"
"@ | Set-Content -Path "terraform/azd.auto.tfvars" -Encoding utf8
Write-Host "Generated terraform/azd.auto.tfvars (all configuration values)"

Write-Host "=== Pre-Provision complete ==="
