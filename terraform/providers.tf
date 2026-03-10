# Authentication is handled via ARM_CLIENT_ID, ARM_CLIENT_SECRET,
# ARM_TENANT_ID, and ARM_SUBSCRIPTION_ID environment variables
# set in the GitHub Actions workflow.

provider "azurerm" {
  features {}
}

provider "azapi" {}
