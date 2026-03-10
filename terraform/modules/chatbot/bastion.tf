# Azure Bastion for secure SSH access to the Jumpbox
# Uses Basic SKU — cheapest option for PoC.

resource "azurerm_public_ip" "bastion" {
  name                = "${var.app_prefix}-bastion-pip"
  location            = var.location
  resource_group_name = var.resource_group_name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

resource "azurerm_bastion_host" "main" {
  name                = "${var.app_prefix}-bastion"
  location            = var.location
  resource_group_name = var.resource_group_name
  sku                 = "Basic"

  ip_configuration {
    name                 = "bastion-ipconfig"
    subnet_id            = module.vnet.subnets["bastion"].resource_id
    public_ip_address_id = azurerm_public_ip.bastion.id
  }

  tags = var.tags
}

resource "azurerm_monitor_diagnostic_setting" "bastion" {
  name                       = "bastion-to-law"
  target_resource_id         = azurerm_bastion_host.main.id
  log_analytics_workspace_id = module.log_analytics.resource_id

  enabled_log {
    category = "BastionAuditLogs"
  }

  enabled_metric {
    category = "AllMetrics"
  }
}
