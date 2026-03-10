# ── VNet ──────────────────────────────────────────────────────────────────────
output "vnet_id" {
  value       = module.vnet.resource_id
  description = "VNet resource ID"
}

output "vnet_name" {
  value       = module.vnet.name
  description = "VNet name"
}

# ── Log Analytics ─────────────────────────────────────────────────────────────
output "log_analytics_workspace_id" {
  value       = module.log_analytics.resource_id
  description = "Log Analytics Workspace resource ID"
}

output "app_insights_connection_string" {
  value       = module.app_insights.connection_string
  description = "Application Insights connection string"
  sensitive   = true
}

# ── ACR ───────────────────────────────────────────────────────────────────────
output "acr_login_server" {
  value       = module.acr.resource.login_server
  description = "ACR login server FQDN"
}

output "acr_name" {
  value       = module.acr.name
  description = "ACR name"
}

output "acr_id" {
  value       = module.acr.resource_id
  description = "ACR resource ID"
}

output "acr_system_assigned_identity_principal_id" {
  value       = module.acr.system_assigned_mi_principal_id
  description = "Object ID of the ACR system-assigned managed identity"
}

# ── AKS ───────────────────────────────────────────────────────────────────────
output "aks_name" {
  value       = module.aks.name
  description = "AKS cluster name"
}

output "aks_id" {
  value       = module.aks.resource_id
  description = "AKS cluster resource ID"
}

output "aks_fqdn" {
  value       = module.aks.private_fqdn
  description = "AKS cluster private FQDN"
}

output "aks_identity_principal_id" {
  value       = module.aks.identity_principal_id
  description = "Principal ID of the AKS system-assigned managed identity"
}

output "aks_kubelet_identity" {
  value       = module.aks.kubelet_identity
  description = "Kubelet identity (clientId, objectId, resourceId)"
}

output "aks_node_resource_group_name" {
  value       = module.aks.node_resource_group_name
  description = "Name of the AKS node resource group"
}

output "aks_kube_config" {
  value       = module.aks.kube_config
  description = "AKS kubeconfig (sensitive)"
  sensitive   = true
}

# ── Key Vault ─────────────────────────────────────────────────────────────────
output "keyvault_id" {
  value       = module.keyvault.resource_id
  description = "Key Vault resource ID"
}

output "keyvault_name" {
  value       = module.keyvault.name
  description = "Key Vault name"
}

output "keyvault_uri" {
  value       = module.keyvault.uri
  description = "Key Vault URI"
}

# ── Jumpbox ───────────────────────────────────────────────────────────────────
output "jumpbox_private_ip" {
  value       = azurerm_linux_virtual_machine.jumpbox.private_ip_address
  description = "Jumpbox private IP address"
}

output "jumpbox_name" {
  value       = azurerm_linux_virtual_machine.jumpbox.name
  description = "Jumpbox VM name"
}

output "jumpbox_identity_principal_id" {
  value       = azurerm_linux_virtual_machine.jumpbox.identity[0].principal_id
  description = "Jumpbox system-assigned managed identity principal ID"
}

# ── Bastion ──────────────────────────────────────────────────────────────────
output "bastion_name" {
  value       = azurerm_bastion_host.main.name
  description = "Azure Bastion host name"
}

output "bastion_dns_name" {
  value       = azurerm_bastion_host.main.dns_name
  description = "Azure Bastion DNS name"
}

# ── Storage Account ───────────────────────────────────────────────────────────
output "storage_account_name" {
  value       = azurerm_storage_account.cxdrops.name
  description = "Storage account name (cxdrops)"
}

output "storage_account_id" {
  value       = azurerm_storage_account.cxdrops.id
  description = "Storage account resource ID"
}

output "storage_primary_blob_endpoint" {
  value       = azurerm_storage_account.cxdrops.primary_blob_endpoint
  description = "Storage account primary blob endpoint"
}

# ── PostgreSQL ────────────────────────────────────────────────────────────────
output "postgres_fqdn" {
  value       = azurerm_postgresql_flexible_server.main.fqdn
  description = "PostgreSQL Flexible Server FQDN"
}

output "postgres_name" {
  value       = azurerm_postgresql_flexible_server.main.name
  description = "PostgreSQL server name"
}

output "postgres_id" {
  value       = azurerm_postgresql_flexible_server.main.id
  description = "PostgreSQL server resource ID"
}

# ── Azure OpenAI / Foundry ────────────────────────────────────────────────────
output "openai_endpoint" {
  value       = azurerm_cognitive_account.openai.endpoint
  description = "Azure OpenAI endpoint"
}

output "openai_name" {
  value       = azurerm_cognitive_account.openai.name
  description = "Azure OpenAI account name"
}

output "openai_id" {
  value       = azurerm_cognitive_account.openai.id
  description = "Azure OpenAI resource ID"
}

output "content_safety_endpoint" {
  value       = azurerm_cognitive_account.content_safety.endpoint
  description = "Content Safety endpoint"
}

# ── Application Gateway ───────────────────────────────────────────────────────
output "appgw_name" {
  value       = azurerm_application_gateway.appgw.name
  description = "Application Gateway name"
}

output "appgw_id" {
  value       = azurerm_application_gateway.appgw.id
  description = "Application Gateway resource ID"
}

output "appgw_public_ip" {
  value       = azurerm_public_ip.appgw.ip_address
  description = "Application Gateway public IP address"
}
