# Storage Account for customer file drops (cxdrops)
# Used by APP1 (file upload) via managed identity.
# Private endpoint for VNet access; public access left on for PoC convenience.

resource "azurerm_storage_account" "cxdrops" {
  name                            = "${replace(var.app_prefix, "-", "")}cxdrops"
  resource_group_name             = var.resource_group_name
  location                        = var.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  account_kind                    = "StorageV2"
  min_tls_version                 = "TLS1_2"
  public_network_access_enabled   = true
  allow_nested_items_to_be_public = false

  identity {
    type = "SystemAssigned"
  }

  tags = var.tags
}

resource "azurerm_storage_container" "uploads" {
  name                  = "uploads"
  storage_account_id    = azurerm_storage_account.cxdrops.id
  container_access_type = "private"
}

# Private endpoint for blob access from within the VNet
resource "azurerm_private_endpoint" "storage_blob" {
  name                = "${var.app_prefix}-sa-pe"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = module.vnet.subnets["private_endpoints"].resource_id

  private_service_connection {
    name                           = "${var.app_prefix}-sa-psc"
    private_connection_resource_id = azurerm_storage_account.cxdrops.id
    is_manual_connection           = false
    subresource_names              = ["blob"]
  }

  private_dns_zone_group {
    name                 = "blob-dns"
    private_dns_zone_ids = [module.dns_blob.resource_id]
  }

  tags = var.tags
}

# RBAC: AKS workload (kubelet) gets Storage Blob Data Contributor for app access
resource "azurerm_role_assignment" "aks_storage_contributor" {
  principal_id                     = module.aks.kubelet_identity.objectId
  role_definition_name             = "Storage Blob Data Contributor"
  scope                            = azurerm_storage_account.cxdrops.id
  skip_service_principal_aad_check = true
}

# Deployer gets data-plane access
resource "azurerm_role_assignment" "deployer_storage_contributor" {
  principal_id         = var.spn_object_id
  role_definition_name = "Storage Blob Data Contributor"
  scope                = azurerm_storage_account.cxdrops.id
}

resource "azurerm_monitor_diagnostic_setting" "storage" {
  name                       = "sa-to-law"
  target_resource_id         = azurerm_storage_account.cxdrops.id
  log_analytics_workspace_id = module.log_analytics.resource_id

  enabled_metric {
    category = "Transaction"
  }
}
