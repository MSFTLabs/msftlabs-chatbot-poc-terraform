# Ubuntu 22.04 Jumpbox VM
# Sits in snet-jumpbox, reachable via Azure Bastion.
# Bootstrapped with cloud-init to install AKS management tools.

data "azurerm_client_config" "current" {}

# ── SSH Key Pair ──────────────────────────────────────────────────────────────
resource "tls_private_key" "jumpbox" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

# ── NIC ───────────────────────────────────────────────────────────────────────
resource "azurerm_network_interface" "jumpbox" {
  name                = "${var.app_prefix}-jumpbox-nic"
  location            = var.location
  resource_group_name = var.resource_group_name

  ip_configuration {
    name                          = "internal"
    subnet_id                     = module.vnet.subnets["jumpbox"].resource_id
    private_ip_address_allocation = "Dynamic"
  }

  tags = var.tags
}

# ── Cloud-Init ────────────────────────────────────────────────────────────────
locals {
  cloud_init = <<-CLOUD_INIT
    #cloud-config
    package_update: true
    package_upgrade: true
    packages:
      - apt-transport-https
      - ca-certificates
      - curl
      - gnupg
      - lsb-release
      - jq
      - unzip
    runcmd:
      # Azure CLI
      - curl -sL https://aka.ms/InstallAzureCLIDeb | bash
      # kubectl
      - az aks install-cli
      # Helm
      - curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
  CLOUD_INIT
}

# ── VM ────────────────────────────────────────────────────────────────────────
resource "azurerm_linux_virtual_machine" "jumpbox" {
  name                            = "${var.app_prefix}-jumpbox"
  location                        = var.location
  resource_group_name             = var.resource_group_name
  size                            = var.jumpbox_vm_size
  admin_username                  = var.jumpbox_admin_username
  disable_password_authentication = true
  network_interface_ids           = [azurerm_network_interface.jumpbox.id]
  custom_data                     = base64encode(local.cloud_init)

  admin_ssh_key {
    username   = var.jumpbox_admin_username
    public_key = tls_private_key.jumpbox.public_key_openssh
  }

  os_disk {
    name                 = "${var.app_prefix}-jumpbox-osdisk"
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  source_image_reference {
    publisher = var.jumpbox_source_image.publisher
    offer     = var.jumpbox_source_image.offer
    sku       = var.jumpbox_source_image.sku
    version   = var.jumpbox_source_image.version
  }

  identity {
    type = "SystemAssigned"
  }

  boot_diagnostics {}

  tags = var.tags
}

# ── Diagnostics ───────────────────────────────────────────────────────────────
resource "azurerm_monitor_diagnostic_setting" "jumpbox_nic" {
  name                       = "nic-to-law"
  target_resource_id         = azurerm_network_interface.jumpbox.id
  log_analytics_workspace_id = module.log_analytics.resource_id

  enabled_metric {
    category = "AllMetrics"
  }
}
