variable "name" {
  type    = string
  default = "hafta9-lab"
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{3,19}$", var.name))
    error_message = "4 ile 20 karakterli küçük harfli laboratuvar adı kullanın."
  }
}
variable "operator_cidr" {
  type = string
  validation {
    condition     = can(cidrhost(var.operator_cidr, 0)) && can(regex("^[0-9.]+/32$", var.operator_cidr)) && !startswith(var.operator_cidr, "0.")
    error_message = "Kendi gerçek genel IPv4 adresinizi /32 ile belirtin. 0.0.0.0/0 kullanmayın."
  }
}
variable "kubernetes_version" { type = string }

variable "location" { type = string }
variable "subscription_id" { type = string }
provider "azurerm" {
  features {}
  subscription_id = var.subscription_id
}
data "azurerm_client_config" "current" {}
resource "azurerm_resource_group" "lab" {
  name     = "${var.name}-rg"
  location = var.location
  tags     = { Course = "Hafta9" }
}
resource "azurerm_kubernetes_cluster" "lab" {
  name                              = var.name
  location                          = azurerm_resource_group.lab.location
  resource_group_name               = azurerm_resource_group.lab.name
  dns_prefix                        = var.name
  kubernetes_version                = var.kubernetes_version
  sku_tier                          = "Free"
  local_account_disabled            = true
  role_based_access_control_enabled = true
  azure_active_directory_role_based_access_control {
    tenant_id          = data.azurerm_client_config.current.tenant_id
    azure_rbac_enabled = true
  }
  api_server_access_profile { authorized_ip_ranges = [var.operator_cidr] }
  identity { type = "SystemAssigned" }
  node_provisioning_profile { mode = "Manual" }
  default_node_pool {
    name            = "system"
    node_count      = 1
    vm_size         = "Standard_D2s_v5"
    os_disk_size_gb = 30
    vnet_subnet_id  = null
  }
  network_profile {
    network_plugin      = "azure"
    network_plugin_mode = "overlay"
    pod_cidr            = "10.92.0.0/16"
    service_cidr        = "10.93.0.0/16"
    dns_service_ip      = "10.93.0.10"
    load_balancer_sku   = "standard"
    outbound_type       = "loadBalancer"
  }
  tags = { Course = "Hafta9" }
}
resource "azurerm_role_assignment" "operator" {
  scope                = azurerm_kubernetes_cluster.lab.id
  role_definition_name = "Azure Kubernetes Service RBAC Cluster Admin"
  principal_id         = data.azurerm_client_config.current.object_id
}
output "cluster" {
  value = { provider = "azure", name = azurerm_kubernetes_cluster.lab.name, resource_group = azurerm_resource_group.lab.name, account = var.subscription_id, endpoint = "https://${azurerm_kubernetes_cluster.lab.fqdn}" }
}
