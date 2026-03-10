# Log Analytics Workspace using AVM module v0.5.1
# https://registry.terraform.io/modules/Azure/avm-res-operationalinsights-workspace/azurerm/0.5.1

module "log_analytics" {
  source  = "Azure/avm-res-operationalinsights-workspace/azurerm"
  version = "0.5.1"

  name                = "${var.app_prefix}-law"
  resource_group_name = var.resource_group_name
  location            = var.location
  enable_telemetry    = false

  log_analytics_workspace_sku               = "PerGB2018"
  log_analytics_workspace_retention_in_days = 30

  tags = var.tags
}

# Application Insights using AVM module v0.3.0
# https://registry.terraform.io/modules/Azure/avm-res-insights-component/azurerm/0.3.0

module "app_insights" {
  source  = "Azure/avm-res-insights-component/azurerm"
  version = "0.3.0"

  name                = "${var.app_prefix}-ai"
  resource_group_name = var.resource_group_name
  location            = var.location
  workspace_id        = module.log_analytics.resource_id
  application_type    = "web"
  enable_telemetry    = false

  tags = var.tags
}
