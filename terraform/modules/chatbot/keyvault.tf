# Key Vault using AVM module v0.10.0
# https://registry.terraform.io/modules/Azure/avm-res-keyvault-vault/azurerm/0.10.0
#
# Stores SSH private key for the jumpbox and other secrets.
# RBAC authorization is the default in this AVM module.

module "keyvault" {
  source  = "Azure/avm-res-keyvault-vault/azurerm"
  version = "0.10.0"

  name                          = "${var.app_prefix}-kv"
  location                      = var.location
  resource_group_name           = var.resource_group_name
  tenant_id                     = data.azurerm_client_config.current.tenant_id
  enable_telemetry              = false
  enabled_for_deployment        = false
  enabled_for_disk_encryption   = false
  enabled_for_template_deployment = false
  purge_protection_enabled      = false # PoC — set true for production
  sku_name                      = "standard"
  public_network_access_enabled = false

  private_endpoints = {
    primary = {
      subnet_resource_id            = module.vnet.subnets["private_endpoints"].resource_id
      private_dns_zone_resource_ids = [module.dns_keyvault.resource_id]
    }
  }

  # Grant the deploying user/SPN full secrets access
  role_assignments = {
    deployer_secrets = {
      role_definition_id_or_name = "Key Vault Secrets Officer"
      principal_id               = var.spn_object_id
    }
  }

  # SSH private key stored via the module's built-in secrets mechanism
  secrets = {
    jumpbox_ssh = {
      name = "jumpbox-ssh-private-key"
    }
  }

  secrets_value = {
    jumpbox_ssh = tls_private_key.jumpbox.private_key_openssh
  }

  diagnostic_settings = {
    to_law = {
      workspace_resource_id = module.log_analytics.resource_id
    }
  }

  tags = var.tags
}
