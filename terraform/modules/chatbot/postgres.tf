# PostgreSQL Flexible Server with pgvector, JSONB, and standard indexing
# VNet-integrated via the delegated snet-postgres subnet.
# Burstable B1ms — cheapest viable SKU for PoC.

resource "random_password" "postgres" {
  length  = 24
  special = true
}

resource "azurerm_postgresql_flexible_server" "main" {
  name                          = "${var.app_prefix}-pg"
  resource_group_name           = var.resource_group_name
  location                      = var.location
  version                       = var.postgres_version
  delegated_subnet_id           = module.vnet.subnets["postgres"].resource_id
  private_dns_zone_id           = module.dns_postgres.resource_id
  administrator_login           = var.postgres_admin_login
  administrator_password        = random_password.postgres.result
  zone                          = var.postgres_zone
  storage_mb                    = var.postgres_storage_mb
  sku_name                      = var.postgres_sku_name
  public_network_access_enabled = false

  identity {
    type = "SystemAssigned"
  }

  tags = var.tags

  depends_on = [module.dns_postgres]
}

# Enable pgvector extension
resource "azurerm_postgresql_flexible_server_configuration" "extensions" {
  server_id = azurerm_postgresql_flexible_server.main.id
  name      = "azure.extensions"
  value     = "vector,pg_trgm"
}

# Create the chatbot database
resource "azurerm_postgresql_flexible_server_database" "chatbot" {
  name      = "chatbot"
  server_id = azurerm_postgresql_flexible_server.main.id
  charset   = "UTF8"
  collation = "en_US.utf8"
}

# Store Postgres password in Key Vault
resource "azurerm_key_vault_secret" "postgres_password" {
  name         = "postgres-admin-password"
  value        = random_password.postgres.result
  key_vault_id = module.keyvault.resource_id

  depends_on = [module.keyvault]
}

# Diagnostics
resource "azurerm_monitor_diagnostic_setting" "postgres" {
  name                       = "pg-to-law"
  target_resource_id         = azurerm_postgresql_flexible_server.main.id
  log_analytics_workspace_id = module.log_analytics.resource_id

  enabled_log {
    category = "PostgreSQLLogs"
  }

  enabled_metric {
    category = "AllMetrics"
  }
}
