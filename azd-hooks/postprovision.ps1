Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

Write-Host "=== AZD Post-Provision Hook ==="

# ── Read Terraform outputs ────────────────────────────────────────────────
Push-Location terraform
try {
    $AcrLoginServer = & terraform output -raw acr_login_server
    $AcrName        = & terraform output -raw acr_name
    $AksName        = & terraform output -raw aks_name
    $RgName         = & terraform output -raw resource_group_name
} catch {
    Write-Host "WARNING: Terraform outputs not available. Skipping image build and K8s deploy."
    Write-Host "Run 'azd up' again after terraform apply completes successfully."
    Pop-Location
    exit 0
}
Pop-Location

Write-Host "ACR:            $AcrLoginServer"
Write-Host "AKS Cluster:    $AksName"
Write-Host "Resource Group: $RgName"

# ── Store outputs in azd env ──────────────────────────────────────────────
& azd env set ACR_LOGIN_SERVER $AcrLoginServer
& azd env set ACR_NAME $AcrName
& azd env set AKS_NAME $AksName
& azd env set RESOURCE_GROUP_NAME $RgName

# ── Verify Docker is available ────────────────────────────────────────────
if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    Write-Host "WARNING: Docker not found. Skipping image build."
    Write-Host "Install Docker and re-run 'azd up'."
    exit 0
}

# ── Build and push Docker images ──────────────────────────────────────────
Write-Host ""
Write-Host "Logging in to ACR: $AcrName"
& az acr login --name $AcrName

Write-Host "Building app1-upload..."
& docker build -t "$AcrLoginServer/app1:latest" ./src/app1
Write-Host "Pushing app1-upload..."
& docker push "$AcrLoginServer/app1:latest"

Write-Host "Building app2-chat..."
& docker build -t "$AcrLoginServer/app2:latest" ./src/app2
Write-Host "Pushing app2-chat..."
& docker push "$AcrLoginServer/app2:latest"

# ── Get AKS credentials ──────────────────────────────────────────────────
Write-Host ""
Write-Host "Fetching AKS credentials..."
& az aks get-credentials `
    --resource-group $RgName `
    --name $AksName `
    --overwrite-existing

# ── Deploy K8s manifests ──────────────────────────────────────────────────
Write-Host "Applying Kubernetes manifests..."
& kubectl apply -f k8s/namespace.yaml

# Replace ACR token and apply app1
$App1Yaml = (Get-Content k8s/app1.yaml -Raw) -replace '__ACR_LOGIN_SERVER__', $AcrLoginServer
$App1Yaml | & kubectl apply -f -

# Replace ACR token and apply app2
$App2Yaml = (Get-Content k8s/app2.yaml -Raw) -replace '__ACR_LOGIN_SERVER__', $AcrLoginServer
$App2Yaml | & kubectl apply -f -

Write-Host ""
Write-Host "=== Post-Provision complete ==="
Write-Host "NOTE: __STORAGE_ACCOUNT_NAME__, __OPENAI_ENDPOINT__, and __POSTGRES_FQDN__"
Write-Host "tokens in K8s ConfigMaps will be populated once those Terraform resources are added."
Write-Host ""
Write-Host "Check pod status:  kubectl get pods -n poc"
Write-Host "Check services:    kubectl get svc -n poc"
