# Azure AI Services (Foundry) — OpenAI + Content Safety
# GPT model, embedding model, and Content Safety for the RAG chatbot.

# ── OpenAI Cognitive Account ─────────────────────────────────────────────────
resource "azurerm_cognitive_account" "openai" {
  name                          = "${var.app_prefix}-openai"
  resource_group_name           = var.resource_group_name
  location                      = var.location
  kind                          = var.openai_kind
  sku_name                      = var.openai_sku_name
  public_network_access_enabled = true
  custom_subdomain_name         = "${var.app_prefix}-openai"

  identity {
    type = "SystemAssigned"
  }

  tags = var.tags
}

# GPT model deployment
resource "azurerm_cognitive_deployment" "gpt" {
  name                 = var.llm_model.name
  cognitive_account_id = azurerm_cognitive_account.openai.id

  model {
    format  = var.llm_model.format
    name    = var.llm_model.name
    version = var.llm_model.version
  }

  sku {
    name     = var.llm_sku.name
    capacity = var.llm_sku.capacity
  }
}

# Embedding model deployment
resource "azurerm_cognitive_deployment" "embedding" {
  name                 = var.embedding_model.name
  cognitive_account_id = azurerm_cognitive_account.openai.id

  model {
    format  = var.embedding_model.format
    name    = var.embedding_model.name
    version = var.embedding_model.version
  }

  sku {
    name     = var.embedding_sku.name
    capacity = var.embedding_sku.capacity
  }
}

# Private endpoint for OpenAI
resource "azurerm_private_endpoint" "openai" {
  name                = "${var.app_prefix}-openai-pe"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = module.vnet.subnets["private_endpoints"].resource_id

  private_service_connection {
    name                           = "${var.app_prefix}-openai-psc"
    private_connection_resource_id = azurerm_cognitive_account.openai.id
    is_manual_connection           = false
    subresource_names              = ["account"]
  }

  private_dns_zone_group {
    name                 = "openai-dns"
    private_dns_zone_ids = [module.dns_openai.resource_id]
  }

  tags = var.tags
}

# ── Content Safety ───────────────────────────────────────────────────────────
resource "azurerm_cognitive_account" "content_safety" {
  name                          = "${var.app_prefix}-csafety"
  resource_group_name           = var.resource_group_name
  location                      = var.location
  kind                          = "ContentSafety"
  sku_name                      = var.content_safety_sku_name
  public_network_access_enabled = true
  custom_subdomain_name         = "${var.app_prefix}-csafety"

  identity {
    type = "SystemAssigned"
  }

  tags = var.tags
}

# Private endpoint for Content Safety
resource "azurerm_private_endpoint" "content_safety" {
  name                = "${var.app_prefix}-csafety-pe"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = module.vnet.subnets["private_endpoints"].resource_id

  private_service_connection {
    name                           = "${var.app_prefix}-csafety-psc"
    private_connection_resource_id = azurerm_cognitive_account.content_safety.id
    is_manual_connection           = false
    subresource_names              = ["account"]
  }

  private_dns_zone_group {
    name                 = "csafety-dns"
    private_dns_zone_ids = [module.dns_cognitive.resource_id]
  }

  tags = var.tags
}

# ── RBAC — AKS kubelet identity gets Cognitive Services OpenAI User on both ──
resource "azurerm_role_assignment" "aks_openai_user" {
  principal_id                     = module.aks.kubelet_identity.objectId
  role_definition_name             = "Cognitive Services OpenAI User"
  scope                            = azurerm_cognitive_account.openai.id
  skip_service_principal_aad_check = true
}

resource "azurerm_role_assignment" "aks_content_safety_user" {
  principal_id                     = module.aks.kubelet_identity.objectId
  role_definition_name             = "Cognitive Services User"
  scope                            = azurerm_cognitive_account.content_safety.id
  skip_service_principal_aad_check = true
}

# ── Store Foundry API key in Key Vault ────────────────────────────────────────
resource "azurerm_key_vault_secret" "openai_key" {
  name         = "openai-api-key"
  value        = azurerm_cognitive_account.openai.primary_access_key
  key_vault_id = module.keyvault.resource_id

  depends_on = [module.keyvault]
}

resource "azurerm_key_vault_secret" "content_safety_key" {
  name         = "content-safety-api-key"
  value        = azurerm_cognitive_account.content_safety.primary_access_key
  key_vault_id = module.keyvault.resource_id

  depends_on = [module.keyvault]
}

# ── Diagnostics ───────────────────────────────────────────────────────────────
resource "azurerm_monitor_diagnostic_setting" "openai" {
  name                       = "openai-to-law"
  target_resource_id         = azurerm_cognitive_account.openai.id
  log_analytics_workspace_id = module.log_analytics.resource_id

  enabled_log {
    category = "Audit"
  }

  enabled_log {
    category = "RequestResponse"
  }

  enabled_metric {
    category = "AllMetrics"
  }
}

resource "azurerm_monitor_diagnostic_setting" "content_safety" {
  name                       = "csafety-to-law"
  target_resource_id         = azurerm_cognitive_account.content_safety.id
  log_analytics_workspace_id = module.log_analytics.resource_id

  enabled_log {
    category = "Audit"
  }

  enabled_metric {
    category = "AllMetrics"
  }
}
