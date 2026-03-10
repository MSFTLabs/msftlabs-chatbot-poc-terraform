data "azurerm_client_config" "current" {}

resource "azurerm_resource_group" "main" {
  name     = "${var.app_prefix}-rg"
  location = var.location
  tags     = local.tags
}

module "chatbot" {
  source = "./modules/chatbot"

  app_prefix          = var.app_prefix
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  resource_group_id   = azurerm_resource_group.main.id
  tags                = local.tags
  spn_object_id       = data.azurerm_client_config.current.object_id

  # AKS
  aks_vm_size             = var.aks_vm_size
  aks_node_count          = var.aks_node_count
  aks_enable_auto_scaling = var.aks_enable_auto_scaling
  aks_min_count           = var.aks_min_count
  aks_max_count           = var.aks_max_count
  aks_sku                 = var.aks_sku

  # Jumpbox
  jumpbox_vm_size        = var.jumpbox_vm_size
  jumpbox_admin_username = var.jumpbox_admin_username
  jumpbox_source_image   = var.jumpbox_source_image

  # Network
  vnet_address_space = var.vnet_address_space
  subnets            = var.subnets

  # PostgreSQL
  postgres_version     = var.postgres_version
  postgres_admin_login = var.postgres_admin_login
  postgres_zone        = var.postgres_zone
  postgres_storage_mb  = var.postgres_storage_mb
  postgres_sku_name    = var.postgres_sku_name

  # Foundry
  openai_kind             = var.openai_kind
  openai_sku_name         = var.openai_sku_name
  llm_model               = var.llm_model
  llm_sku                 = var.llm_sku
  embedding_model         = var.embedding_model
  embedding_sku           = var.embedding_sku
  content_safety_sku_name = var.content_safety_sku_name
}
