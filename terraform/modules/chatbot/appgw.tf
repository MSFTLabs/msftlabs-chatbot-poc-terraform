# Application Gateway v2 for AGIC (Application Gateway Ingress Controller)
# Public frontend receives traffic and routes to private AKS pods.
# AGIC addon dynamically manages backend pools, listeners, and routing rules
# based on Kubernetes Ingress resources.

resource "azurerm_public_ip" "appgw" {
  name                = "${var.app_prefix}-appgw-pip"
  location            = var.location
  resource_group_name = var.resource_group_name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

resource "azurerm_application_gateway" "appgw" {
  name                = "${var.app_prefix}-appgw"
  location            = var.location
  resource_group_name = var.resource_group_name

  sku {
    name = "Standard_v2"
    tier = "Standard_v2"
  }

  autoscale_configuration {
    min_capacity = 1
    max_capacity = 3
  }

  gateway_ip_configuration {
    name      = "appgw-ip-config"
    subnet_id = module.vnet.subnets["appgw"].resource_id
  }

  frontend_ip_configuration {
    name                 = "appgw-public-feip"
    public_ip_address_id = azurerm_public_ip.appgw.id
  }

  frontend_port {
    name = "http-port"
    port = 80
  }

  # Placeholder backend — AGIC will manage actual backends
  backend_address_pool {
    name = "placeholder-pool"
  }

  backend_http_settings {
    name                  = "placeholder-settings"
    cookie_based_affinity = "Disabled"
    port                  = 80
    protocol              = "Http"
    request_timeout       = 30
  }

  http_listener {
    name                           = "placeholder-listener"
    frontend_ip_configuration_name = "appgw-public-feip"
    frontend_port_name             = "http-port"
    protocol                       = "Http"
  }

  request_routing_rule {
    name                       = "placeholder-rule"
    priority                   = 100
    rule_type                  = "Basic"
    http_listener_name         = "placeholder-listener"
    backend_address_pool_name  = "placeholder-pool"
    backend_http_settings_name = "placeholder-settings"
  }

  tags = var.tags

  lifecycle {
    ignore_changes = [
      # AGIC manages these resources dynamically based on K8s Ingress objects
      backend_address_pool,
      backend_http_settings,
      http_listener,
      probe,
      request_routing_rule,
      redirect_configuration,
      url_path_map,
      frontend_port,
      tags["managed-by-k8s-ingress"],
    ]
  }
}

# Diagnostics
resource "azurerm_monitor_diagnostic_setting" "appgw" {
  name                       = "appgw-to-law"
  target_resource_id         = azurerm_application_gateway.appgw.id
  log_analytics_workspace_id = module.log_analytics.resource_id

  enabled_log {
    category = "ApplicationGatewayAccessLog"
  }

  enabled_log {
    category = "ApplicationGatewayPerformanceLog"
  }

  enabled_metric {
    category = "AllMetrics"
  }
}
