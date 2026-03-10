#!/usr/bin/env bash
set -euo pipefail

echo "=== AZD Post-Provision Hook ==="

# ── Read Terraform outputs ────────────────────────────────────────────────
cd terraform
ACR_LOGIN_SERVER=$(terraform output -raw acr_login_server 2>/dev/null || echo "")
ACR_NAME=$(terraform output -raw acr_name 2>/dev/null || echo "")
AKS_NAME=$(terraform output -raw aks_name 2>/dev/null || echo "")
RG_NAME=$(terraform output -raw resource_group_name 2>/dev/null || echo "")
cd ..

if [ -z "$ACR_LOGIN_SERVER" ] || [ -z "$AKS_NAME" ] || [ -z "$RG_NAME" ]; then
  echo "WARNING: Terraform outputs not available. Skipping image build and K8s deploy."
  echo "Run 'azd up' again after terraform apply completes successfully."
  exit 0
fi

echo "ACR:            $ACR_LOGIN_SERVER"
echo "AKS Cluster:    $AKS_NAME"
echo "Resource Group: $RG_NAME"

# ── Store outputs in azd env ──────────────────────────────────────────────
azd env set ACR_LOGIN_SERVER "$ACR_LOGIN_SERVER"
azd env set ACR_NAME "$ACR_NAME"
azd env set AKS_NAME "$AKS_NAME"
azd env set RESOURCE_GROUP_NAME "$RG_NAME"

# ── Verify Docker is available ────────────────────────────────────────────
if ! command -v docker &>/dev/null; then
  echo "WARNING: Docker not found. Skipping image build."
  echo "Install Docker and re-run 'azd up'."
  exit 0
fi

# ── Build and push Docker images ──────────────────────────────────────────
echo ""
echo "Logging in to ACR: $ACR_NAME"
az acr login --name "$ACR_NAME"

echo "Building app1-upload..."
docker build -t "$ACR_LOGIN_SERVER/app1:latest" ./src/app1
echo "Pushing app1-upload..."
docker push "$ACR_LOGIN_SERVER/app1:latest"

echo "Building app2-chat..."
docker build -t "$ACR_LOGIN_SERVER/app2:latest" ./src/app2
echo "Pushing app2-chat..."
docker push "$ACR_LOGIN_SERVER/app2:latest"

# ── Get AKS credentials ──────────────────────────────────────────────────
echo ""
echo "Fetching AKS credentials..."
az aks get-credentials \
  --resource-group "$RG_NAME" \
  --name "$AKS_NAME" \
  --overwrite-existing

# ── Deploy K8s manifests ──────────────────────────────────────────────────
echo "Applying Kubernetes manifests..."
kubectl apply -f k8s/namespace.yaml

# Replace ACR token and apply app1
sed "s|__ACR_LOGIN_SERVER__|${ACR_LOGIN_SERVER}|g" k8s/app1.yaml \
  | kubectl apply -f -

# Replace ACR token and apply app2
sed "s|__ACR_LOGIN_SERVER__|${ACR_LOGIN_SERVER}|g" k8s/app2.yaml \
  | kubectl apply -f -

echo ""
echo "=== Post-Provision complete ==="
echo "NOTE: __STORAGE_ACCOUNT_NAME__, __OPENAI_ENDPOINT__, and __POSTGRES_FQDN__"
echo "tokens in K8s ConfigMaps will be populated once those Terraform resources are added."
echo ""
echo "Check pod status:  kubectl get pods -n poc"
echo "Check services:    kubectl get svc -n poc"
