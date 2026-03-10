# Azure Container Registry using AVM module v0.5.1
# https://registry.terraform.io/modules/Azure/avm-res-containerregistry-registry/azurerm/0.5.1
#
# Premium SKU is required for private endpoint support.
# Public network access is enabled so GitHub Actions runners can push images.
# Private endpoint provides a fast internal route for AKS image pulls.

module "acr" {
  source  = "Azure/avm-res-containerregistry-registry/azurerm"
  version = "0.5.1"

  name                          = "${var.app_prefix}acr"
  resource_group_name           = var.resource_group_name
  location                      = var.location
  sku                           = "Premium"
  public_network_access_enabled = true
  zone_redundancy_enabled       = false
  admin_enabled                 = false
  network_rule_bypass_option    = "AzureServices"

  managed_identities = {
    system_assigned = true
  }

  private_endpoints = {
    primary = {
      subnet_resource_id            = module.vnet.subnets["private_endpoints"].resource_id
      private_dns_zone_resource_ids = [module.dns_acr.resource_id]
    }
  }

  # CI/CD identity -- AcrPush includes pull
  # principal_type is omitted so Azure auto-detects User vs ServicePrincipal
  role_assignments = {
    cicd_push = {
      role_definition_id_or_name = "AcrPush"
      principal_id               = var.spn_object_id
    }
  }

  diagnostic_settings = {
    to_law = {
      workspace_resource_id = module.log_analytics.resource_id
    }
  }

  tags = var.tags
}
