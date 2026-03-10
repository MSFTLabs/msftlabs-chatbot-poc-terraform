# Virtual Network using AVM module v0.17.1
# https://registry.terraform.io/modules/Azure/avm-res-network-virtualnetwork/azurerm/0.17.1

module "vnet" {
  source  = "Azure/avm-res-network-virtualnetwork/azurerm"
  version = "0.17.1"

  name             = "${var.app_prefix}-vnet"
  location         = var.location
  parent_id        = var.resource_group_id
  address_space    = var.vnet_address_space
  enable_telemetry = false

  subnets = var.subnets

  diagnostic_settings = {
    to_law = {
      workspace_resource_id = module.log_analytics.resource_id
    }
  }

  tags = var.tags
}
