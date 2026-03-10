app_prefix  = "chatbot"
location    = "eastus"
environment = "poc"

# ── AKS ───────────────────────────────────────────────────────────────────────
aks_vm_size             = "Standard_D2s_v3"
aks_node_count          = 1
aks_enable_auto_scaling = true
aks_min_count           = 1
aks_max_count           = 3
aks_sku = {
  name = "Base"
  tier = "Free"
}

# ── Jumpbox ───────────────────────────────────────────────────────────────────
jumpbox_vm_size        = "Standard_B2s"
jumpbox_admin_username = "azureuser"
jumpbox_source_image = {
  publisher = "Canonical"
  offer     = "0001-com-ubuntu-server-jammy"
  sku       = "22_04-lts-gen2"
  version   = "latest"
}

# ── Network ───────────────────────────────────────────────────────────────────
vnet_address_space = ["10.0.0.0/16"]
subnets = {
  private_endpoints = {
    name             = "snet-private-endpoints"
    address_prefixes = ["10.0.1.0/24"]
  }
  bastion = {
    name             = "AzureBastionSubnet"
    address_prefixes = ["10.0.2.0/26"]
  }
  jumpbox = {
    name             = "snet-jumpbox"
    address_prefixes = ["10.0.3.0/24"]
  }
  aks = {
    name             = "snet-aks"
    address_prefixes = ["10.0.4.0/22"]
  }
  postgres = {
    name             = "snet-postgres"
    address_prefixes = ["10.0.8.0/24"]
    delegations = [{
      name = "postgres-delegation"
      service_delegation = {
        name = "Microsoft.DBforPostgreSQL/flexibleServers"
      }
    }]
  }
  appgw = {
    name             = "snet-appgw"
    address_prefixes = ["10.0.9.0/24"]
  }
}

# ── PostgreSQL ────────────────────────────────────────────────────────────────
postgres_version     = "16"
postgres_admin_login = "pgadmin"
postgres_zone        = "1"
postgres_storage_mb  = 32768
postgres_sku_name    = "B_Standard_B1ms"

# ── Foundry (OpenAI + Content Safety) ─────────────────────────────────────────
openai_kind     = "OpenAI"
openai_sku_name = "S0"
llm_model = {
  format  = "OpenAI"
  name    = "gpt-4o"
  version = "2024-11-20"
}
llm_sku = {
  name     = "Standard"
  capacity = 10
}
embedding_model = {
  format  = "OpenAI"
  name    = "text-embedding-3-large"
  version = "1"
}
embedding_sku = {
  name     = "Standard"
  capacity = 10
}
content_safety_sku_name = "S0"
