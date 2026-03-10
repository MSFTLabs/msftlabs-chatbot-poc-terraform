# msftlabs-chatbot-poc-terraform

Proof-of-concept deployment of a document-upload application and a Retrieval-Augmented Generation (RAG) chatbot on Azure Kubernetes Service (AKS). All Azure infrastructure is provisioned with Terraform using Azure Verified Modules (AVM). CI/CD is handled by GitHub Actions.

---

## Table of Contents

1. [Repository Layout](#repository-layout)
2. [Architecture](#architecture)
3. [Azure Resources](#azure-resources)
4. [Terraform Modules](#terraform-modules)
5. [Applications](#applications)
6. [Kubernetes Manifests](#kubernetes-manifests)
7. [GitHub Actions Workflows](#github-actions-workflows)
8. [Prerequisites](#prerequisites)
9. [Getting Started](#getting-started)
10. [AZD Quick Start (Local Dev)](#azd-quick-start-local-dev)
11. [Environment Variables](#environment-variables)
12. [References](#references)

---

## Repository Layout

```text
.
├── .devcontainer/
│   └── devcontainer.json             # Dev container config (azd, terraform, kubectl, docker)
├── .github/
│   └── workflows/
│       ├── deploy-infra.yml          # Terraform plan + apply
│       └── deploy-app.yml            # Docker build, ACR push, AKS deploy
├── azd-hooks/
│   ├── preprovision.sh               # AZD hook: generate prefix, local backend, auto.tfvars
│   ├── preprovision.ps1              # AZD hook: Windows equivalent
│   ├── postprovision.sh              # AZD hook: build images, push ACR, deploy K8s
│   └── postprovision.ps1             # AZD hook: Windows equivalent
├── azure.yaml                        # AZD project definition (Terraform provider)
├── docs/
│   └── architecture.mmd             # Mermaid architecture diagram
├── k8s/
│   ├── namespace.yaml               # Kubernetes namespace (poc)
│   ├── app1.yaml                    # Deployment + Service + ConfigMap for app1
│   └── app2.yaml                    # Deployment + Service + ConfigMap/Secret for app2
├── src/
│   ├── app1/                        # File upload application
│   │   ├── Dockerfile
│   │   ├── .dockerignore
│   │   ├── server/                  # Express API (Node 20 + TypeScript)
│   │   │   ├── package.json
│   │   │   ├── tsconfig.json
│   │   │   └── src/index.ts
│   │   └── web/                     # Angular 18 frontend
│   │       ├── package.json
│   │       ├── angular.json
│   │       ├── tsconfig.json
│   │       ├── tsconfig.app.json
│   │       └── src/
│   └── app2/                        # RAG chat application
│       ├── Dockerfile
│       ├── .dockerignore
│       ├── server/                  # Express API (Node 20 + TypeScript)
│       │   ├── package.json
│       │   ├── tsconfig.json
│       │   └── src/index.ts
│       └── web/                     # Angular 18 frontend
│           ├── package.json
│           ├── angular.json
│           ├── tsconfig.json
│           ├── tsconfig.app.json
│           └── src/
├── terraform/
│   ├── backend.tf                   # Remote state config (azurerm backend)
│   ├── versions.tf                  # Provider version constraints
│   ├── providers.tf                 # Provider blocks (azurerm, azapi)
│   ├── variables.tf                 # Root input variables
│   ├── locals.tf                    # Tags and shared locals
│   ├── main.tf                      # Resource group + module call
│   ├── outputs.tf                   # Root proxy outputs
│   ├── envs/
│   │   └── poc.tfvars               # PoC environment variable values
│   └── modules/
│       └── chatbot/
│           ├── variables.tf
│           ├── network.tf           # VNet + 5 subnets (AVM)
│           ├── dns.tf               # Private DNS zone for ACR (AVM)
│           ├── log-analytics.tf     # Log Analytics + App Insights (AVM)
│           ├── acr.tf               # Container Registry (AVM)
│           ├── aks.tf               # AKS cluster + RBAC (AVM)
│           └── outputs.tf
└── README.md
```

---

## Architecture

The Mermaid source is at `docs/architecture.mmd`. A summary of the data flow:

1. Users access the applications over HTTPS through the AKS Standard Load Balancer (public IP).
2. **app1** (file upload) receives file uploads via its Express API, validates file type and size on both the Angular client and the server, then writes the blob to an Azure Storage Account container (`cxdrops`) using `DefaultAzureCredential` (Managed Identity).
3. **app2** (RAG chat) receives a user question, generates an embedding via Azure OpenAI (`text-embedding-ada-002`), performs a cosine-similarity search against the `documents` table in PostgreSQL Flexible Server (via the `pgvector` extension), injects the top-K results into a system prompt, and calls Azure OpenAI (`gpt-4o`) to produce an answer strictly grounded in the retrieved context.
4. AKS pulls container images from ACR through a Private Endpoint on the `snet-private-endpoints` subnet. The kubelet managed identity has the `AcrPull` role on ACR.
5. All diagnostic logs (AKS, VNet, ACR) stream to a central Log Analytics Workspace. Application-level telemetry goes through Application Insights.

---

## Azure Resources

| Resource | SKU / Tier | Terraform Module (AVM) | Purpose |
| --- | --- | --- | --- |
| Resource Group | — | `azurerm_resource_group` | Logical container for all resources |
| Virtual Network | — | `avm-res-network-virtualnetwork` v0.17.1 | Network isolation; 5 subnets |
| Private DNS Zone | — | `avm-res-network-privatednszone` v0.5.0 | `privatelink.azurecr.io` resolution |
| Log Analytics Workspace | PerGB2018, 30-day retention | `avm-res-operationalinsights-workspace` v0.5.1 | Central log sink |
| Application Insights | Web | `avm-res-insights-component` v0.3.0 | Application telemetry |
| Azure Container Registry | Premium | `avm-res-containerregistry-registry` v0.5.1 | Container image storage; PE + public access for CI |
| AKS Managed Cluster | Base / Free | `avm-res-containerservice-managedcluster` v0.5.2 | Container orchestration |

### Subnet Layout

| Subnet Name | CIDR | Purpose |
| --- | --- | --- |
| `snet-private-endpoints` | 10.0.1.0/24 | Private Endpoints (ACR, Storage, KV, etc.) |
| `AzureBastionSubnet` | 10.0.2.0/26 | Azure Bastion (future) |
| `snet-jumpbox` | 10.0.3.0/24 | Jumpbox VM (future) |
| `snet-aks` | 10.0.4.0/22 | AKS node pool (Azure CNI) |
| `snet-postgres` | 10.0.8.0/24 | PostgreSQL Flexible Server (delegated) |

### AKS Cluster Configuration

- **Networking**: Azure CNI, Azure network policy, service CIDR `10.1.0.0/16`, DNS service IP `10.1.0.10`, Standard Load Balancer.
- **Node pool**: `system` pool, `Standard_D2s_v5`, AzureLinux OS, autoscale 1–3 nodes, max surge 33%.
- **Identity**: System-assigned managed identity. OIDC issuer enabled. Workload Identity enabled.
- **Add-ons**: OMS Agent (sends container logs to LAW with AAD auth), Azure Policy (FedRAMP/CJIS compliance checking).
- **RBAC**: Network Contributor on AKS subnet for the cluster identity. AcrPull on ACR for the kubelet identity.

---

## Terraform Modules

All infrastructure is encapsulated in `terraform/modules/chatbot/`. The root module at `terraform/` declares:

- `data.azurerm_client_config.current` — retrieves the current SPN object ID for RBAC assignments.
- `azurerm_resource_group.main` — the single resource group.
- `module.chatbot` — the child module that deploys VNet, DNS, LAW, App Insights, ACR, and AKS.

### Provider Constraints

```hcl
terraform >= 1.11.0
azurerm  >= 4.46.0, < 5.0
azapi    ~> 2.4
random   >= 3.5.0, < 4.0
```

### Variables

| Variable | Type | Default | Description |
| --- | --- | --- | --- |
| `app_prefix` | string | (required) | 3–12 lowercase alphanumeric characters used as a naming prefix |
| `environment` | string | `poc` | Target deployment environment |
| `location` | string | `eastus` | Azure region |

### State Management

Remote state is stored in an Azure Storage Account (`<app_prefix>tfstate` in the `<app_prefix>-tfstate` resource group). The `deploy-infra.yml` workflow bootstraps this storage account automatically if it does not exist. State files are keyed by environment name (e.g., `poc.tfstate`).

---

## Applications

### app1 — Document Upload

| Layer | Technology | Path |
| --- | --- | --- |
| Backend | Express 4, TypeScript, Node 20 | `src/app1/server/` |
| Frontend | Angular 18 (standalone components) | `src/app1/web/` |
| Container | Multi-stage Dockerfile (node:20-alpine) | `src/app1/Dockerfile` |

**Functionality**: Users select or drag-and-drop files (PDF, DOC, DOCX, TXT, CSV, JSON; max 50 MB each). The Express API validates file type and size, then uploads each file to the `cxdrops` container in Azure Blob Storage using `@azure/storage-blob` with `DefaultAzureCredential`. No user authentication is required for this PoC.

**API Endpoints**:

- `GET /api/health` — health check (returns `{ status: "healthy" }`).
- `POST /api/upload` — multipart/form-data; field name `files`; returns `{ uploaded: [{ name, url }] }`.

**Environment Variables (server)**:

- `PORT` — listen port (default `3000`).
- `AZURE_STORAGE_ACCOUNT_NAME` — target Storage Account name.
- `AZURE_STORAGE_CONTAINER` — target container (default `cxdrops`).

### app2 — RAG Chat

| Layer | Technology | Path |
| --- | --- | --- |
| Backend | Express 4, TypeScript, Node 20 | `src/app2/server/` |
| Frontend | Angular 18 (standalone components) | `src/app2/web/` |
| Container | Multi-stage Dockerfile (node:20-alpine) | `src/app2/Dockerfile` |

**Functionality**: Users type a question in a chat interface. The Express API generates an embedding for the query using Azure OpenAI (`text-embedding-ada-002`), performs a pgVector cosine-similarity search against the `documents` table in PostgreSQL, constructs a system prompt containing the top-K retrieved passages, and calls Azure OpenAI (`gpt-4o`) to produce a grounded answer. The system prompt instructs the model to respond only with information from the retrieved context.

**API Endpoints**:

- `GET /api/health` — health check.
- `POST /api/chat` — JSON body `{ "message": "..." }`; returns `{ "reply": "..." }`.

**Environment Variables (server)**:

- `PORT` — listen port (default `3000`).
- `AZURE_OPENAI_ENDPOINT` — Azure OpenAI resource endpoint URL.
- `AZURE_OPENAI_DEPLOYMENT` — chat model deployment name (default `gpt-4o`).
- `AZURE_OPENAI_EMBEDDING_DEPLOYMENT` — embedding model deployment name (default `text-embedding-ada-002`).
- `AZURE_OPENAI_API_VERSION` — API version (default `2024-10-21`).
- `PGHOST` — PostgreSQL server FQDN.
- `PGPORT` — PostgreSQL port (default `5432`).
- `PGDATABASE` — database name (default `chatbot`).
- `PGUSER` — database user.
- `PGPASSWORD` — database password.
- `PGSSL` — set to `false` to disable TLS (enabled by default).

### PostgreSQL Schema (app2)

The `documents` table must exist before app2 can serve chat requests:

```sql
CREATE EXTENSION IF NOT EXISTS vector;

CREATE TABLE documents (
    id      SERIAL PRIMARY KEY,
    content TEXT NOT NULL,
    embedding vector(1536)
);

CREATE INDEX ON documents USING ivfflat (embedding vector_cosine_ops) WITH (lists = 100);
```

---

## Kubernetes Manifests

Located in `k8s/`. These are applied after infrastructure is provisioned and container images are pushed.

| File | Contents |
| --- | --- |
| `namespace.yaml` | Creates the `poc` namespace |
| `app1.yaml` | Deployment (1 replica), LoadBalancer Service (port 80 → 3000), ConfigMap |
| `app2.yaml` | Deployment (1 replica), LoadBalancer Service (port 80 → 3000), ConfigMap + Secret reference |

**Placeholder tokens** in the manifests (replace after `terraform apply`):

- `__ACR_LOGIN_SERVER__` — value from `terraform output acr_login_server`.
- `__STORAGE_ACCOUNT_NAME__` — the Storage Account name.
- `__OPENAI_ENDPOINT__` — the Azure OpenAI endpoint URL.
- `__POSTGRES_FQDN__` — the PostgreSQL server FQDN.

Both deployments include `azure.workload.identity/use: "true"` labels to enable AKS Workload Identity for Managed Identity-based access to Azure services.

---

## GitHub Actions Workflows

### deploy-infra.yml

Triggers on pushes or PRs that modify `terraform/**`, or on `workflow_dispatch`.

1. **bootstrap-state** — creates the tfstate Storage Account and container, assigns `Storage Blob Data Contributor` to the SPN.
2. **plan** — runs `terraform init`, `terraform validate`, `terraform plan` with the environment-specific `.tfvars` file. Uploads the plan artifact.
3. **apply** — downloads the plan artifact and runs `terraform apply` (main branch only, push/dispatch only).

### deploy-app.yml

Triggers on pushes or PRs that modify `src/**`, or on `workflow_dispatch`.

1. **resolve-acr** — reads `acr_login_server` and `acr_name` from Terraform state.
2. **detect-changes** — determines which apps to build based on the `app` input.
3. **build-app1 / build-app2** — `npm ci` + Angular production build, then `docker build` + `docker push` to ACR (tagged with git SHA and `latest`).
4. **deploy** — acquires AKS credentials via `az aks get-credentials`, runs `kubectl set image` to update each deployment, waits for rollout.

### Required GitHub Secrets

| Secret | Description |
| --- | --- |
| `AZURE_CLIENT_ID` | SPN application (client) ID |
| `AZURE_CLIENT_SECRET` | SPN client secret |
| `AZURE_SUBSCRIPTION_ID` | Target Azure subscription ID |
| `AZURE_TENANT_ID` | Azure AD tenant ID |
| `REPO_DEPLOY_KEY` | SSH deploy key for repository access |

### Required GitHub Variables

| Variable | Value | Description |
| --- | --- | --- |
| `APP_PREFIX` | `chatbot` | Resource naming prefix |
| `LOCATION` | `eastus` | Azure region |
| `ENVIRONMENT` | `poc` | Target environment name |

---

## Prerequisites

- [Terraform >= 1.11.0](https://developer.hashicorp.com/terraform/install)
- [Azure CLI >= 2.67](https://learn.microsoft.com/en-us/cli/azure/install-azure-cli)
- [Azure Developer CLI (azd)](https://learn.microsoft.com/en-us/azure/developer/azure-developer-cli/install-azd) — required for AZD workflow
- [Node.js 20 LTS](https://nodejs.org/)
- [Docker](https://docs.docker.com/get-docker/)
- [kubectl](https://kubernetes.io/docs/tasks/tools/)
- An Azure subscription with Contributor access (or a pre-configured SPN).
- A GitHub repository with the secrets and variables listed above (CI/CD workflow only).

---

## Getting Started

### 1. Clone the repository

```bash
git clone git@github.com:MSFTLabs/msftlabs-chatbot-poc-terraform.git
cd msftlabs-chatbot-poc-terraform
```

### 2. Deploy infrastructure

Push to `main` or trigger the `Deploy Infrastructure` workflow manually with environment `poc`. The workflow will:

- Create the tfstate storage account.
- Run `terraform plan` with `envs/poc.tfvars`.
- Run `terraform apply` on the main branch.

Alternatively, run locally:

```bash
cd terraform
terraform init \
  -backend-config="resource_group_name=chatbot-tfstate" \
  -backend-config="storage_account_name=chatbottfstate" \
  -backend-config="container_name=tfstate" \
  -backend-config="key=poc.tfstate" \
  -backend-config="use_azuread_auth=true"

terraform plan -var-file="envs/poc.tfvars"
terraform apply -var-file="envs/poc.tfvars"
```

### 3. Apply Kubernetes manifests

After infrastructure is provisioned, replace the placeholder tokens in `k8s/*.yaml` with actual values from Terraform outputs, then apply:

```bash
az aks get-credentials --resource-group chatbot-rg --name chatbot-aks
kubectl apply -f k8s/namespace.yaml
kubectl apply -f k8s/app1.yaml
kubectl apply -f k8s/app2.yaml
```

### 4. Build and deploy applications

Push changes under `src/` to `main`, or trigger the `Deploy Application` workflow manually.

To build locally:

```bash
cd src/app1/web && npm ci && npm run build -- --configuration production && cd ..
docker build -t app1:local .

cd ../app2/web && npm ci && npm run build -- --configuration production && cd ..
docker build -t app2:local .
```

---

## AZD Quick Start (Local Dev)

The project includes [Azure Developer CLI (azd)](https://learn.microsoft.com/en-us/azure/developer/azure-developer-cli/) integration for one-command provisioning and deployment. This is the recommended path for PoC and lab environments. The DevContainer already has azd pre-installed.

### How it works

| Phase | What happens |
| --- | --- |
| `preprovision` hook | Generates a random `app_prefix` (e.g. `pocab3f`), creates `terraform/backend_override.tf` to use **local** Terraform state, writes `terraform/azd.auto.tfvars` with the generated values. |
| `azd provision` | Runs `terraform init`, `plan`, `apply` in `./terraform`. State is stored locally at `terraform/.terraform/azd.tfstate`. |
| `postprovision` hook | Reads Terraform outputs, logs into ACR, builds and pushes Docker images for app1 and app2, fetches AKS credentials, applies K8s manifests with ACR token replacement. |

### Steps

1. **Open the DevContainer** (or install azd, Terraform, Azure CLI, Docker, and kubectl locally).

2. **Log in to Azure**:

    ```bash
    az login
    azd auth login
    ```

3. **Initialize a new azd environment** (one-time per environment):

    ```bash
    azd init
    ```

    When prompted, accept the detected `azure.yaml` configuration. Choose any environment name (e.g. `dev`).

4. **Set the Azure location** (optional, defaults to `eastus`):

    ```bash
    azd env set AZURE_LOCATION eastus
    ```

5. **Provision and deploy everything**:

    ```bash
    azd up
    ```

    This single command will:
    - Generate a random resource prefix (`pocXXXX`) and store it in the azd environment.
    - Override the Terraform backend to local state (no remote storage account needed).
    - Run `terraform apply` to create all Azure resources.
    - Build both Docker images, push them to ACR, and deploy K8s manifests to AKS.

6. **Check deployment status**:

    ```bash
    kubectl get pods -n poc
    kubectl get svc -n poc
    ```

### Tear down

Remove all Azure resources created by this environment:

```bash
azd down --purge
```

### Notes

- Each azd environment gets a unique random prefix so multiple PoC environments can coexist in the same subscription.
- Terraform state is local (`terraform/.terraform/azd.tfstate`), not remote. This is intentional for development workflows. The CI/CD workflows (GitHub Actions) continue to use the remote azurerm backend.
- The generated files `terraform/backend_override.tf` and `terraform/azd.auto.tfvars` are listed in `.gitignore` and will not be committed.
- To override the generated prefix, set it before running `azd up`:

    ```bash
    azd env set APP_PREFIX mycustomprefix
    azd up
    ```

---

## Environment Variables

All application environment variables are injected via Kubernetes ConfigMaps and Secrets. See the [Applications](#applications) section for the full list per app.

No secrets are stored in source code. Azure service authentication uses `DefaultAzureCredential` which resolves to AKS Workload Identity in the cluster and to Azure CLI credentials during local development.

---

## References

- [Azure Developer CLI (azd)](https://learn.microsoft.com/en-us/azure/developer/azure-developer-cli/)
- [Azure Verified Modules Registry](https://registry.terraform.io/namespaces/Azure)
- [AVM VNet Module](https://registry.terraform.io/modules/Azure/avm-res-network-virtualnetwork/azurerm/0.17.1)
- [AVM AKS Module](https://registry.terraform.io/modules/Azure/avm-res-containerservice-managedcluster/azurerm/0.5.2)
- [AVM ACR Module](https://registry.terraform.io/modules/Azure/avm-res-containerregistry-registry/azurerm/0.5.1)
- [AVM Log Analytics Module](https://registry.terraform.io/modules/Azure/avm-res-operationalinsights-workspace/azurerm/0.5.1)
- [Azure OpenAI Service Documentation](https://learn.microsoft.com/en-us/azure/ai-services/openai/)
- [pgvector Extension](https://github.com/pgvector/pgvector)
- [Azure Blob Storage Node.js SDK](https://learn.microsoft.com/en-us/javascript/api/@azure/storage-blob/)
- [AKS Workload Identity](https://learn.microsoft.com/en-us/azure/aks/workload-identity-overview)
- [DefaultAzureCredential](https://learn.microsoft.com/en-us/javascript/api/@azure/identity/defaultazurecredential)
- [FedRAMP on Azure](https://learn.microsoft.com/en-us/azure/compliance/offerings/offering-fedramp)
- [CJIS on Azure](https://learn.microsoft.com/en-us/azure/compliance/offerings/offering-cjis)
