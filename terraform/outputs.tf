output "resource_group_name" {
  value       = azurerm_resource_group.main.name
  description = "Name of the main resource group"
}

# ── VNet ──────────────────────────────────────────────────────────────────────
output "vnet_id" {
  value       = module.chatbot.vnet_id
  description = "VNet resource ID"
}

output "vnet_name" {
  value       = module.chatbot.vnet_name
  description = "VNet name"
}

# ── Log Analytics ─────────────────────────────────────────────────────────────
output "log_analytics_workspace_id" {
  value       = module.chatbot.log_analytics_workspace_id
  description = "Log Analytics Workspace resource ID"
}

output "app_insights_connection_string" {
  value       = module.chatbot.app_insights_connection_string
  description = "Application Insights connection string"
  sensitive   = true
}

# ── ACR ───────────────────────────────────────────────────────────────────────
output "acr_login_server" {
  value       = module.chatbot.acr_login_server
  description = "ACR login server FQDN"
}

output "acr_name" {
  value       = module.chatbot.acr_name
  description = "ACR name"
}

output "acr_id" {
  value       = module.chatbot.acr_id
  description = "ACR resource ID"
}

output "acr_system_assigned_identity_principal_id" {
  value       = module.chatbot.acr_system_assigned_identity_principal_id
  description = "Object ID of the ACR system-assigned managed identity"
}

# ── AKS ───────────────────────────────────────────────────────────────────────
output "aks_name" {
  value       = module.chatbot.aks_name
  description = "AKS cluster name"
}

output "aks_id" {
  value       = module.chatbot.aks_id
  description = "AKS cluster resource ID"
}

output "aks_fqdn" {
  value       = module.chatbot.aks_fqdn
  description = "AKS cluster private FQDN"
}

output "aks_node_resource_group_name" {
  value       = module.chatbot.aks_node_resource_group_name
  description = "Name of the AKS node resource group"
}

# ── Key Vault ─────────────────────────────────────────────────────────────────
output "keyvault_name" {
  value       = module.chatbot.keyvault_name
  description = "Key Vault name"
}

output "keyvault_uri" {
  value       = module.chatbot.keyvault_uri
  description = "Key Vault URI"
}

# ── Jumpbox ───────────────────────────────────────────────────────────────────
output "jumpbox_name" {
  value       = module.chatbot.jumpbox_name
  description = "Jumpbox VM name"
}

output "jumpbox_private_ip" {
  value       = module.chatbot.jumpbox_private_ip
  description = "Jumpbox private IP (reachable via Bastion)"
}

# ── Bastion ──────────────────────────────────────────────────────────────────
output "bastion_name" {
  value       = module.chatbot.bastion_name
  description = "Azure Bastion host name"
}

# ── Storage Account ───────────────────────────────────────────────────────────
output "storage_account_name" {
  value       = module.chatbot.storage_account_name
  description = "Storage account name (cxdrops)"
}

# ── PostgreSQL ────────────────────────────────────────────────────────────────
output "postgres_fqdn" {
  value       = module.chatbot.postgres_fqdn
  description = "PostgreSQL server FQDN"
}

# ── Azure OpenAI / Foundry ────────────────────────────────────────────────────
output "openai_endpoint" {
  value       = module.chatbot.openai_endpoint
  description = "Azure OpenAI endpoint"
}

output "content_safety_endpoint" {
  value       = module.chatbot.content_safety_endpoint
  description = "Content Safety endpoint"
}

# ── Application Gateway ───────────────────────────────────────────────────────
output "appgw_name" {
  value       = module.chatbot.appgw_name
  description = "Application Gateway name"
}

output "appgw_public_ip" {
  value       = module.chatbot.appgw_public_ip
  description = "Application Gateway public IP (ingress endpoint)"
}
