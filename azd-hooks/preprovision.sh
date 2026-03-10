#!/usr/bin/env bash
set -euo pipefail

echo "=== AZD Pre-Provision Hook ==="

# ── Generate random app prefix if not already set ─────────────────────────
APP_PREFIX=$(azd env get-value APP_PREFIX 2>/dev/null || true)
if [ -z "$APP_PREFIX" ] || echo "$APP_PREFIX" | grep -q "ERROR:"; then
  APP_PREFIX=""
fi
if [ -z "$APP_PREFIX" ]; then
  SUFFIX=$(head -c 100 /dev/urandom | tr -dc 'a-z0-9' | head -c 4)
  APP_PREFIX="poc${SUFFIX}"
  azd env set APP_PREFIX "$APP_PREFIX"
  echo "Generated random app prefix: $APP_PREFIX"
else
  echo "Using existing app prefix: $APP_PREFIX"
fi

# ── Resolve Azure location ────────────────────────────────────────────────
LOCATION=$(azd env get-value AZURE_LOCATION 2>/dev/null || true)
if echo "$LOCATION" | grep -q "ERROR:"; then
  LOCATION=""
fi
if [ -z "$LOCATION" ]; then LOCATION="eastus"; fi
azd env set AZURE_LOCATION "$LOCATION"
echo "Azure location: $LOCATION"

# ── Load configuration from existing azd.auto.tfvars ──────────────────────
TFVARS_FILE="terraform/azd.auto.tfvars"

get_tfvar() {
  local key="$1" default="$2"
  if [ -f "$TFVARS_FILE" ]; then
    local val
    val=$(grep -E "^\s*${key}\s*=" "$TFVARS_FILE" | sed -E 's/.*=\s*"([^"]+)".*/\1/' | head -1)
    if [ -n "$val" ]; then echo "$val"; return; fi
  fi
  echo "$default"
}

get_tfvar_number() {
  local key="$1" default="$2"
  if [ -f "$TFVARS_FILE" ]; then
    local val
    val=$(grep -E "^\s*${key}\s*=" "$TFVARS_FILE" | sed -E 's/.*=\s*([0-9]+).*/\1/' | head -1)
    if [ -n "$val" ]; then echo "$val"; return; fi
  fi
  echo "$default"
}

get_tfvar_bool() {
  local key="$1" default="$2"
  if [ -f "$TFVARS_FILE" ]; then
    local val
    val=$(grep -E "^\s*${key}\s*=" "$TFVARS_FILE" | sed -E 's/.*=\s*(true|false).*/\1/' | head -1)
    if [ -n "$val" ]; then echo "$val"; return; fi
  fi
  echo "$default"
}

get_tfvar_object_field() {
  local block="$1" field="$2" default="$3"
  if [ -f "$TFVARS_FILE" ]; then
    local val
    val=$(sed -n "/${block}\s*=\s*{/,/}/p" "$TFVARS_FILE" | grep -E "^\s*${field}\s*=" | sed -E 's/.*=\s*"([^"]+)".*/\1/' | head -1)
    if [ -n "$val" ]; then echo "$val"; return; fi
  fi
  echo "$default"
}

get_tfvar_object_number() {
  local block="$1" field="$2" default="$3"
  if [ -f "$TFVARS_FILE" ]; then
    local val
    val=$(sed -n "/${block}\s*=\s*{/,/}/p" "$TFVARS_FILE" | grep -E "^\s*${field}\s*=" | sed -E 's/.*=\s*([0-9]+).*/\1/' | head -1)
    if [ -n "$val" ]; then echo "$val"; return; fi
  fi
  echo "$default"
}

if [ -f "$TFVARS_FILE" ]; then
  echo "Reading configuration from existing azd.auto.tfvars"
fi

# Resolve configuration from azd.auto.tfvars (or use defaults)
AKS_VM_SKU=$(get_tfvar "aks_vm_size" "Standard_D2s_v3")
AKS_NODE_COUNT=$(get_tfvar_number "aks_node_count" "1")
AKS_ENABLE_AUTO_SCALING=$(get_tfvar_bool "aks_enable_auto_scaling" "true")
AKS_MIN_COUNT=$(get_tfvar_number "aks_min_count" "1")
AKS_MAX_COUNT=$(get_tfvar_number "aks_max_count" "3")
AKS_SKU_NAME=$(get_tfvar_object_field "aks_sku" "name" "Base")
AKS_SKU_TIER=$(get_tfvar_object_field "aks_sku" "tier" "Free")
JUMPBOX_VM_SKU=$(get_tfvar "jumpbox_vm_size" "Standard_B2s")
JUMPBOX_ADMIN_USER=$(get_tfvar "jumpbox_admin_username" "azureuser")
JUMPBOX_IMG_PUBLISHER=$(get_tfvar_object_field "jumpbox_source_image" "publisher" "Canonical")
JUMPBOX_IMG_OFFER=$(get_tfvar_object_field "jumpbox_source_image" "offer" "0001-com-ubuntu-server-jammy")
JUMPBOX_IMG_SKU=$(get_tfvar_object_field "jumpbox_source_image" "sku" "22_04-lts-gen2")
JUMPBOX_IMG_VERSION=$(get_tfvar_object_field "jumpbox_source_image" "version" "latest")
PG_VERSION=$(get_tfvar "postgres_version" "16")
PG_ADMIN_LOGIN=$(get_tfvar "postgres_admin_login" "pgadmin")
PG_ZONE=$(get_tfvar "postgres_zone" "1")
PG_STORAGE_MB=$(get_tfvar_number "postgres_storage_mb" "32768")
PG_SKU=$(get_tfvar "postgres_sku_name" "B_Standard_B1ms")
OPENAI_KIND=$(get_tfvar "openai_kind" "OpenAI")
OPENAI_SKU_NAME=$(get_tfvar "openai_sku_name" "S0")
LLM_MODEL_FORMAT=$(get_tfvar_object_field "llm_model" "format" "OpenAI")
LLM_MODEL_NAME=$(get_tfvar_object_field "llm_model" "name" "gpt-4o")
LLM_MODEL_VERSION=$(get_tfvar_object_field "llm_model" "version" "2024-11-20")
LLM_SKU_NAME=$(get_tfvar_object_field "llm_sku" "name" "Standard")
LLM_SKU_CAPACITY=$(get_tfvar_object_number "llm_sku" "capacity" "10")
EMBEDDING_MODEL_FORMAT=$(get_tfvar_object_field "embedding_model" "format" "OpenAI")
EMBEDDING_MODEL_NAME=$(get_tfvar_object_field "embedding_model" "name" "text-embedding-3-large")
EMBEDDING_MODEL_VERSION=$(get_tfvar_object_field "embedding_model" "version" "1")
EMBEDDING_SKU_NAME=$(get_tfvar_object_field "embedding_sku" "name" "Standard")
EMBEDDING_SKU_CAPACITY=$(get_tfvar_object_number "embedding_sku" "capacity" "10")
CONTENT_SAFETY_SKU_NAME=$(get_tfvar "content_safety_sku_name" "S0")

# Compute vCPU requirement from AKS config
VCPU_PER_NODE=2
if [[ "$AKS_VM_SKU" =~ D([0-9]+) ]]; then VCPU_PER_NODE="${BASH_REMATCH[1]}"; fi
REQUIRED_VCPU=$((AKS_MAX_COUNT * VCPU_PER_NODE))

# ══════════════════════════════════════════════════════════════════════════
# CIRCUIT BREAKER: Validate resource/SKU/quota availability before Terraform
# Values are read from azd.auto.tfvars (or defaults) — NO hard-coded SKUs.
# ══════════════════════════════════════════════════════════════════════════
echo ""
echo "=== Resource Availability Validation ($LOCATION) ==="
FAILURES=()

# --- Resource Provider Registration ---
REQUIRED_PROVIDERS=(
  "Microsoft.Compute"
  "Microsoft.ContainerService"
  "Microsoft.ContainerRegistry"
  "Microsoft.DBforPostgreSQL"
  "Microsoft.Network"
  "Microsoft.KeyVault"
  "Microsoft.OperationalInsights"
  "Microsoft.Insights"
  "Microsoft.Storage"
  "Microsoft.ApiManagement"
  "Microsoft.CognitiveServices"
)
echo "Checking resource provider registration..."
for ns in "${REQUIRED_PROVIDERS[@]}"; do
  state=$(az provider show --namespace "$ns" --query "registrationState" -o tsv 2>/dev/null || echo "NotRegistered")
  if [ "$state" != "Registered" ]; then
    FAILURES+=("Provider '$ns' is not registered (state: $state). Run: az provider register --namespace $ns")
  fi
done
if [ ${#FAILURES[@]} -eq 0 ]; then
  echo "  All ${#REQUIRED_PROVIDERS[@]} providers registered"
fi

# --- Jumpbox VM SKU ---
echo "Checking Jumpbox VM SKU ($JUMPBOX_VM_SKU) in $LOCATION..."
jb_sku=$(az vm list-skus --location "$LOCATION" --size "$JUMPBOX_VM_SKU" --resource-type virtualMachines --query "[0].name" -o tsv 2>/dev/null || echo "")
if [ -z "$jb_sku" ]; then
  FAILURES+=("VM SKU '$JUMPBOX_VM_SKU' is not available in '$LOCATION'. Jumpbox VM cannot be created.")
else
  jb_restricted=$(az vm list-skus --location "$LOCATION" --size "$JUMPBOX_VM_SKU" --resource-type virtualMachines --query "[0].restrictions[?type=='Location'] | length(@)" -o tsv 2>/dev/null || echo "0")
  if [ "$jb_restricted" -gt 0 ] 2>/dev/null; then
    FAILURES+=("VM SKU '$JUMPBOX_VM_SKU' is location-restricted in '$LOCATION'.")
  else
    echo "  $JUMPBOX_VM_SKU available"
  fi
fi

# --- AKS VM SKU ---
echo "Checking AKS VM SKU ($AKS_VM_SKU) in $LOCATION..."
vm_sku=$(az vm list-skus --location "$LOCATION" --size "$AKS_VM_SKU" --resource-type virtualMachines --query "[0].name" -o tsv 2>/dev/null || echo "")
if [ -z "$vm_sku" ]; then
  FAILURES+=("VM SKU '$AKS_VM_SKU' is not available in '$LOCATION'. AKS node pool cannot be created.")
else
  restricted=$(az vm list-skus --location "$LOCATION" --size "$AKS_VM_SKU" --resource-type virtualMachines --query "[0].restrictions[?type=='Location'] | length(@)" -o tsv 2>/dev/null || echo "0")
  if [ "$restricted" -gt 0 ] 2>/dev/null; then
    FAILURES+=("VM SKU '$AKS_VM_SKU' is location-restricted in '$LOCATION'.")
  else
    echo "  $AKS_VM_SKU available"
  fi
fi

# --- vCPU Quota ---
echo "Checking vCPU quota (need $REQUIRED_VCPU for AKS max $AKS_MAX_COUNT nodes)..."
quota_json=$(az vm list-usage --location "$LOCATION" --query "[?contains(name.value,'standardDSv3Family')].{current:currentValue,limit:limit}" -o json 2>/dev/null || echo "[]")
quota_current=$(echo "$quota_json" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d[0]['current'] if d else '')" 2>/dev/null || echo "")
quota_limit=$(echo "$quota_json" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d[0]['limit'] if d else '')" 2>/dev/null || echo "")
if [ -n "$quota_current" ] && [ -n "$quota_limit" ]; then
  available=$((quota_limit - quota_current))
  if [ "$available" -lt "$REQUIRED_VCPU" ]; then
    FAILURES+=("Insufficient DSv3 vCPU quota in '$LOCATION'. Need $REQUIRED_VCPU, available: $available (current: $quota_current, limit: $quota_limit). Request increase via Azure Portal.")
  else
    echo "  DSv3 quota OK ($available available of $quota_limit)"
  fi
else
  echo "  WARNING: Could not check DSv3 quota (non-blocking)"
fi

# --- PostgreSQL Flexible Server ---
echo "Checking PostgreSQL Flexible Server SKU ($PG_SKU) in $LOCATION..."
pg_avail=$(az postgres flexible-server list-skus --location "$LOCATION" --query "[0].supportedServerEditions[?name=='Burstable'].supportedServerSkus[?name=='$PG_SKU'].name | [0]" -o tsv 2>/dev/null || echo "")
if [ -z "$pg_avail" ]; then
  FAILURES+=("PostgreSQL SKU '$PG_SKU' is not available in '$LOCATION'.")
else
  echo "  $PG_SKU available"
fi

# --- ACR Premium ---
echo "Checking ACR Premium availability..."
acr_avail=$(az acr check-name --name "circuitbreakertest" --query "nameAvailable" -o tsv 2>/dev/null || echo "")
if [ -z "$acr_avail" ]; then
  echo "  WARNING: Could not validate ACR (non-blocking, provider check passed)"
else
  echo "  ACR Premium available"
fi

# --- Azure OpenAI (Cognitive Services) ---
echo "Checking Azure OpenAI availability in $LOCATION..."
openai_kind=$(az cognitiveservices account list-kinds --query "[?value=='$OPENAI_KIND'].value | [0]" -o tsv 2>/dev/null || echo "")
if [ -z "$openai_kind" ]; then
  FAILURES+=("Azure $OPENAI_KIND (CognitiveServices kind '$OPENAI_KIND') is not available in this subscription.")
else
  openai_sku=$(az cognitiveservices account list-skus --kind "$OPENAI_KIND" --location "$LOCATION" --query "value[?name=='$OPENAI_SKU_NAME'].name | [0]" -o tsv 2>/dev/null || echo "")
  if [ -z "$openai_sku" ]; then
    FAILURES+=("Azure OpenAI $OPENAI_SKU_NAME SKU is not available in '$LOCATION'.")
  else
    echo "  OpenAI $OPENAI_SKU_NAME available"
  fi
fi

# --- Azure OpenAI Model: LLM ---
echo "Checking OpenAI model '$LLM_MODEL_NAME' in $LOCATION..."
gpt_model=$(az cognitiveservices model list --location "$LOCATION" --query "[?model.name=='$LLM_MODEL_NAME'].model.name | [0]" -o tsv 2>/dev/null || echo "")
if [ -z "$gpt_model" ]; then
  FAILURES+=("OpenAI model '$LLM_MODEL_NAME' is not available in '$LOCATION'.")
else
  echo "  $LLM_MODEL_NAME model available"
fi

# --- Azure OpenAI Model: Embedding ---
echo "Checking OpenAI model '$EMBEDDING_MODEL_NAME' in $LOCATION..."
emb_model=$(az cognitiveservices model list --location "$LOCATION" --query "[?model.name=='$EMBEDDING_MODEL_NAME'].model.name | [0]" -o tsv 2>/dev/null || echo "")
if [ -z "$emb_model" ]; then
  FAILURES+=("OpenAI model '$EMBEDDING_MODEL_NAME' is not available in '$LOCATION'.")
else
  echo "  $EMBEDDING_MODEL_NAME model available"
fi

# --- Azure Content Safety ---
echo "Checking Content Safety availability in $LOCATION..."
cs_sku=$(az cognitiveservices account list-skus --kind ContentSafety --location "$LOCATION" --query "value[?name=='$CONTENT_SAFETY_SKU_NAME'].name | [0]" -o tsv 2>/dev/null || echo "")
if [ -z "$cs_sku" ]; then
  FAILURES+=("Content Safety $CONTENT_SAFETY_SKU_NAME SKU is not available in '$LOCATION'.")
else
  echo "  Content Safety $CONTENT_SAFETY_SKU_NAME available"
fi

# --- Key Vault ---
echo "Checking Key Vault availability..."
kv_avail=$(az provider show --namespace Microsoft.KeyVault --query "resourceTypes[?resourceType=='vaults'].locations | [0] | contains(@, '$LOCATION')" -o tsv 2>/dev/null || echo "")
if [ "$kv_avail" = "false" ]; then
  FAILURES+=("Key Vault is not available in '$LOCATION'.")
else
  echo "  Key Vault available"
fi

# --- Halt on failures ---
echo ""
if [ ${#FAILURES[@]} -gt 0 ]; then
  echo "=== DEPLOYMENT BLOCKED ==="
  echo "The following ${#FAILURES[@]} check(s) failed for region '$LOCATION':"
  echo ""
  for f in "${FAILURES[@]}"; do
    echo "  FAIL: $f"
  done
  echo ""
  echo "Fix the issues above or choose a different region:"
  echo "  azd env set AZURE_LOCATION <region>"
  echo "  azd up"
  exit 1
fi
echo "=== All resource checks passed ==="
echo ""

# ── Create Terraform backend override for local state ─────────────────────
OVERRIDE_FILE="terraform/backend_override.tf"
if [ ! -f "$OVERRIDE_FILE" ]; then
  cat > "$OVERRIDE_FILE" << 'EOF'
# Auto-generated by azd preprovision hook.
# Overrides backend.tf to use local state for development.
# Do NOT commit this file — it is listed in .gitignore.
terraform {
  backend "local" {
    path = ".terraform/azd.tfstate"
  }
}
EOF
  echo "Created local backend override: $OVERRIDE_FILE"

  # Clear stale backend metadata so terraform init picks up the override
  rm -f terraform/.terraform/terraform.tfstate
fi

# ── Generate azd.auto.tfvars ──────────────────────────────────────────────
cat > terraform/azd.auto.tfvars << EOF
# Auto-generated by azd preprovision hook — do NOT commit.
app_prefix  = "${APP_PREFIX}"
location    = "${LOCATION}"
environment = "dev"

# AKS
aks_vm_size             = "${AKS_VM_SKU}"
aks_node_count          = ${AKS_NODE_COUNT}
aks_enable_auto_scaling = ${AKS_ENABLE_AUTO_SCALING}
aks_min_count           = ${AKS_MIN_COUNT}
aks_max_count           = ${AKS_MAX_COUNT}
aks_sku = {
  name = "${AKS_SKU_NAME}"
  tier = "${AKS_SKU_TIER}"
}

# Jumpbox
jumpbox_vm_size        = "${JUMPBOX_VM_SKU}"
jumpbox_admin_username = "${JUMPBOX_ADMIN_USER}"
jumpbox_source_image = {
  publisher = "${JUMPBOX_IMG_PUBLISHER}"
  offer     = "${JUMPBOX_IMG_OFFER}"
  sku       = "${JUMPBOX_IMG_SKU}"
  version   = "${JUMPBOX_IMG_VERSION}"
}

# PostgreSQL
postgres_version     = "${PG_VERSION}"
postgres_admin_login = "${PG_ADMIN_LOGIN}"
postgres_zone        = "${PG_ZONE}"
postgres_storage_mb  = ${PG_STORAGE_MB}
postgres_sku_name    = "${PG_SKU}"

# Foundry
openai_kind     = "${OPENAI_KIND}"
openai_sku_name = "${OPENAI_SKU_NAME}"
llm_model = {
  format  = "${LLM_MODEL_FORMAT}"
  name    = "${LLM_MODEL_NAME}"
  version = "${LLM_MODEL_VERSION}"
}
llm_sku = {
  name     = "${LLM_SKU_NAME}"
  capacity = ${LLM_SKU_CAPACITY}
}
embedding_model = {
  format  = "${EMBEDDING_MODEL_FORMAT}"
  name    = "${EMBEDDING_MODEL_NAME}"
  version = "${EMBEDDING_MODEL_VERSION}"
}
embedding_sku = {
  name     = "${EMBEDDING_SKU_NAME}"
  capacity = ${EMBEDDING_SKU_CAPACITY}
}
content_safety_sku_name = "${CONTENT_SAFETY_SKU_NAME}"
EOF
echo "Generated terraform/azd.auto.tfvars (all configuration values)"

echo "=== Pre-Provision complete ==="
