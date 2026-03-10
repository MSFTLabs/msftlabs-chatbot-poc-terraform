# Private DNS zones using AVM module v0.5.0
# https://registry.terraform.io/modules/Azure/avm-res-network-privatednszone/azurerm/0.5.0
#
# Each zone is linked to the VNet so resources inside the network
# can resolve privatelink FQDNs.

module "dns_acr" {
  source  = "Azure/avm-res-network-privatednszone/azurerm"
  version = "0.5.0"

  domain_name      = "privatelink.azurecr.io"
  parent_id        = var.resource_group_id
  enable_telemetry = false

  virtual_network_links = {
    vnet_link = {
      name               = "${var.app_prefix}-acr-link"
      virtual_network_id = module.vnet.resource_id
    }
  }

  tags = var.tags
}

module "dns_blob" {
  source  = "Azure/avm-res-network-privatednszone/azurerm"
  version = "0.5.0"

  domain_name      = "privatelink.blob.core.windows.net"
  parent_id        = var.resource_group_id
  enable_telemetry = false

  virtual_network_links = {
    vnet_link = {
      name               = "${var.app_prefix}-blob-link"
      virtual_network_id = module.vnet.resource_id
    }
  }

  tags = var.tags
}

module "dns_keyvault" {
  source  = "Azure/avm-res-network-privatednszone/azurerm"
  version = "0.5.0"

  domain_name      = "privatelink.vaultcore.azure.net"
  parent_id        = var.resource_group_id
  enable_telemetry = false

  virtual_network_links = {
    vnet_link = {
      name               = "${var.app_prefix}-kv-link"
      virtual_network_id = module.vnet.resource_id
    }
  }

  tags = var.tags
}

module "dns_openai" {
  source  = "Azure/avm-res-network-privatednszone/azurerm"
  version = "0.5.0"

  domain_name      = "privatelink.openai.azure.com"
  parent_id        = var.resource_group_id
  enable_telemetry = false

  virtual_network_links = {
    vnet_link = {
      name               = "${var.app_prefix}-openai-link"
      virtual_network_id = module.vnet.resource_id
    }
  }

  tags = var.tags
}

module "dns_cognitive" {
  source  = "Azure/avm-res-network-privatednszone/azurerm"
  version = "0.5.0"

  domain_name      = "privatelink.cognitiveservices.azure.com"
  parent_id        = var.resource_group_id
  enable_telemetry = false

  virtual_network_links = {
    vnet_link = {
      name               = "${var.app_prefix}-cognitive-link"
      virtual_network_id = module.vnet.resource_id
    }
  }

  tags = var.tags
}

module "dns_postgres" {
  source  = "Azure/avm-res-network-privatednszone/azurerm"
  version = "0.5.0"

  domain_name      = "${var.app_prefix}.postgres.database.azure.com"
  parent_id        = var.resource_group_id
  enable_telemetry = false

  virtual_network_links = {
    vnet_link = {
      name               = "${var.app_prefix}-pg-link"
      virtual_network_id = module.vnet.resource_id
    }
  }

  tags = var.tags
}
