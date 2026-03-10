variable "app_prefix" {
  type        = string
  description = "Short prefix for resource names"
}

variable "location" {
  type        = string
  description = "Azure region"
}

variable "resource_group_name" {
  type        = string
  description = "Name of the resource group"
}

variable "resource_group_id" {
  type        = string
  description = "Resource ID of the resource group"
}

variable "tags" {
  type        = map(string)
  description = "Tags applied to all resources"
}

variable "spn_object_id" {
  type        = string
  description = "Object ID of the CI/CD service principal for RBAC assignments"
}

# ── AKS ───────────────────────────────────────────────────────────────────────
variable "aks_vm_size" {
  type        = string
  description = "VM size for AKS default node pool"
  default     = "Standard_D2s_v3"
}

variable "aks_node_count" {
  type        = number
  description = "Initial node count for AKS default node pool"
  default     = 1
}

variable "aks_enable_auto_scaling" {
  type        = bool
  description = "Enable auto-scaling on AKS default node pool"
  default     = true
}

variable "aks_min_count" {
  type        = number
  description = "Minimum node count when auto-scaling is enabled"
  default     = 1
}

variable "aks_max_count" {
  type        = number
  description = "Maximum node count when auto-scaling is enabled"
  default     = 3
}

variable "aks_sku" {
  type = object({
    name = string
    tier = string
  })
  description = "AKS SKU configuration"
  default = {
    name = "Base"
    tier = "Free"
  }
}

# ── Jumpbox ───────────────────────────────────────────────────────────────────
variable "jumpbox_vm_size" {
  type        = string
  description = "VM size for the jumpbox"
  default     = "Standard_B2s"
}

variable "jumpbox_admin_username" {
  type        = string
  description = "Admin username for the jumpbox VM"
  default     = "azureuser"
}

variable "jumpbox_source_image" {
  type = object({
    publisher = string
    offer     = string
    sku       = string
    version   = string
  })
  description = "Source image reference for the jumpbox VM"
  default = {
    publisher = "Canonical"
    offer     = "0001-com-ubuntu-server-jammy"
    sku       = "22_04-lts-gen2"
    version   = "latest"
  }
}

# ── Network ───────────────────────────────────────────────────────────────────
variable "vnet_address_space" {
  type        = list(string)
  description = "Address space for the virtual network"
  default     = ["10.0.0.0/16"]
}

variable "subnets" {
  type        = any
  description = "Subnet definitions map"
  default = {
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
}

# ── PostgreSQL ────────────────────────────────────────────────────────────────
variable "postgres_version" {
  type        = string
  description = "PostgreSQL major version"
  default     = "16"
}

variable "postgres_admin_login" {
  type        = string
  description = "PostgreSQL administrator login name"
  default     = "pgadmin"
}

variable "postgres_zone" {
  type        = string
  description = "Availability zone for PostgreSQL Flexible Server"
  default     = "1"
}

variable "postgres_storage_mb" {
  type        = number
  description = "Storage size in MB for PostgreSQL"
  default     = 32768
}

variable "postgres_sku_name" {
  type        = string
  description = "SKU name for PostgreSQL Flexible Server"
  default     = "B_Standard_B1ms"
}

# ── Foundry (OpenAI + Content Safety) ─────────────────────────────────────────
variable "openai_kind" {
  type        = string
  description = "Cognitive Services account kind for OpenAI"
  default     = "OpenAI"
}

variable "openai_sku_name" {
  type        = string
  description = "SKU name for Azure OpenAI Cognitive Account"
  default     = "S0"
}

variable "llm_model" {
  type = object({
    format  = string
    name    = string
    version = string
  })
  description = "LLM model configuration for Azure OpenAI"
  default = {
    format  = "OpenAI"
    name    = "gpt-4o"
    version = "2024-11-20"
  }
}

variable "llm_sku" {
  type = object({
    name     = string
    capacity = number
  })
  description = "LLM deployment SKU"
  default = {
    name     = "Standard"
    capacity = 10
  }
}

variable "embedding_model" {
  type = object({
    format  = string
    name    = string
    version = string
  })
  description = "Embedding model configuration for Azure OpenAI"
  default = {
    format  = "OpenAI"
    name    = "text-embedding-3-large"
    version = "1"
  }
}

variable "embedding_sku" {
  type = object({
    name     = string
    capacity = number
  })
  description = "Embedding deployment SKU"
  default = {
    name     = "Standard"
    capacity = 10
  }
}

variable "content_safety_sku_name" {
  type        = string
  description = "SKU name for Content Safety Cognitive Account"
  default     = "S0"
}
