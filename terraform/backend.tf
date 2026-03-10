# State is stored in Azure Blob Storage.
# All values are supplied at runtime via -backend-config flags in CI/CD.
# The state resource group (<APP_PREFIX>-tfstate), storage account, and
# container are created automatically by the deploy-infra workflow before
# terraform init runs.

terraform {
  backend "azurerm" {}
}
