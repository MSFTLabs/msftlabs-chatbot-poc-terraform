# AKS Managed Cluster using AVM module v0.5.2
# https://registry.terraform.io/modules/Azure/avm-res-containerservice-managedcluster/azurerm/0.5.2
#
# Free tier -- cheapest SKU for PoC.
# Private cluster — API server only reachable from the VNet.
# Application Gateway Ingress Controller (AGIC) provides a public frontend
# that routes traffic to private AKS pods.
# Azure CNI for subnet-level pod networking on the aks subnet.
# Azure Policy addon enabled for FedRAMP/CJIS compliance checking.

module "aks" {
  source  = "Azure/avm-res-containerservice-managedcluster/azurerm"
  version = "0.5.2"

  name             = "${var.app_prefix}-aks"
  location         = var.location
  parent_id        = var.resource_group_id
  dns_prefix       = "${var.app_prefix}-aks"
  enable_telemetry = false

  api_server_access_profile = {
    enable_private_cluster             = true
    enable_private_cluster_public_fqdn = false
    private_dns_zone                   = "System"
  }

  sku = var.aks_sku

  managed_identities = {
    system_assigned = true
  }

  enable_rbac = true

  default_agent_pool = {
    name                = "system"
    vm_size             = var.aks_vm_size
    count_of            = var.aks_node_count
    enable_auto_scaling = var.aks_enable_auto_scaling
    min_count           = var.aks_min_count
    max_count           = var.aks_max_count
    os_sku              = "AzureLinux"
    vnet_subnet_id      = module.vnet.subnets["aks"].resource_id
    upgrade_settings = {
      max_surge = "33%"
    }
  }

  network_profile = {
    network_plugin    = "azure"
    network_policy    = "azure"
    service_cidr      = "10.1.0.0/16"
    dns_service_ip    = "10.1.0.10"
    load_balancer_sku = "standard"
  }

  oidc_issuer_profile = {
    enabled = true
  }

  security_profile = {
    workload_identity = {
      enabled = true
    }
  }

  addon_profile_oms_agent = {
    enabled = true
    config = {
      log_analytics_workspace_resource_id = module.log_analytics.resource_id
      use_aad_auth                        = true
    }
  }

  addon_profile_azure_policy = {
    enabled = true
  }

  addon_profile_ingress_application_gateway = {
    enabled = true
    config = {
      application_gateway_id = azurerm_application_gateway.appgw.id
    }
  }

  diagnostic_settings = {
    to_law = {
      workspace_resource_id = module.log_analytics.resource_id
    }
  }

  tags = var.tags
}

# AKS cluster identity needs Network Contributor on the AKS subnet for Azure CNI
resource "azurerm_role_assignment" "aks_network_contributor" {
  principal_id                     = module.aks.identity_principal_id
  role_definition_name             = "Network Contributor"
  scope                            = module.vnet.subnets["aks"].resource_id
  skip_service_principal_aad_check = true
}

# AKS kubelet identity needs AcrPull on ACR to pull container images
resource "azurerm_role_assignment" "aks_acr_pull" {
  principal_id                     = module.aks.kubelet_identity.objectId
  role_definition_name             = "AcrPull"
  scope                            = module.acr.resource_id
  skip_service_principal_aad_check = true
}

# AKS identity needs Contributor on App Gateway so AGIC can configure routing
resource "azurerm_role_assignment" "aks_appgw_contributor" {
  principal_id                     = module.aks.identity_principal_id
  role_definition_name             = "Contributor"
  scope                            = azurerm_application_gateway.appgw.id
  skip_service_principal_aad_check = true
}

# AKS identity needs Network Contributor on the AppGW subnet
resource "azurerm_role_assignment" "aks_appgw_subnet" {
  principal_id                     = module.aks.identity_principal_id
  role_definition_name             = "Network Contributor"
  scope                            = module.vnet.subnets["appgw"].resource_id
  skip_service_principal_aad_check = true
}
