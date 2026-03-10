locals {
  tags = {
    project    = var.app_prefix
    managed_by = "terraform"
    environment = var.environment
  }
}
