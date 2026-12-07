variable "kubeconfig_path" { type = string }
variable "context" {
  type = string
  validation {
    condition     = var.context != "docker-desktop" && length(var.context) > 0
    error_message = "Bulut işlemi docker-desktop bağlamını kullanamaz."
  }
}
provider "kubernetes" {
  config_path    = var.kubeconfig_path
  config_context = var.context
}
