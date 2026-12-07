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

variable "project_id" { type = string }
variable "region" { type = string }
variable "zone" { type = string }
provider "google" {
  project = var.project_id
  region  = var.region
  zone    = var.zone
}
resource "google_project_service" "api" {
  for_each           = toset(["compute.googleapis.com", "container.googleapis.com", "iam.googleapis.com"])
  project            = var.project_id
  service            = each.key
  disable_on_destroy = false
}
resource "google_compute_network" "lab" {
  name                    = var.name
  auto_create_subnetworks = false
  depends_on              = [google_project_service.api]
}
resource "google_compute_subnetwork" "lab" {
  name          = var.name
  region        = var.region
  ip_cidr_range = "10.94.0.0/20"
  network       = google_compute_network.lab.id
  secondary_ip_range {
    range_name    = "pods"
    ip_cidr_range = "10.95.0.0/16"
  }
  secondary_ip_range {
    range_name    = "services"
    ip_cidr_range = "10.96.0.0/20"
  }
}
resource "google_service_account" "nodes" {
  account_id   = "${var.name}-nodes"
  display_name = "Hafta 9 GKE nodes"
  depends_on   = [google_project_service.api]
}
resource "google_project_iam_member" "nodes" {
  project = var.project_id
  role    = "roles/container.defaultNodeServiceAccount"
  member  = "serviceAccount:${google_service_account.nodes.email}"
}
resource "google_container_cluster" "lab" {
  name                     = var.name
  location                 = var.zone
  network                  = google_compute_network.lab.id
  subnetwork               = google_compute_subnetwork.lab.id
  deletion_protection      = false
  remove_default_node_pool = true
  initial_node_count       = 1
  min_master_version       = var.kubernetes_version
  release_channel { channel = "REGULAR" }
  ip_allocation_policy {
    cluster_secondary_range_name  = "pods"
    services_secondary_range_name = "services"
  }
  master_authorized_networks_config {
    cidr_blocks {
      cidr_block   = var.operator_cidr
      display_name = "student"
    }
    gcp_public_cidrs_access_enabled = false
  }
  workload_identity_config { workload_pool = "${var.project_id}.svc.id.goog" }
  node_config {
    machine_type    = "e2-standard-2"
    disk_size_gb    = 30
    service_account = google_service_account.nodes.email
    oauth_scopes    = ["https://www.googleapis.com/auth/cloud-platform"]
    metadata        = { disable-legacy-endpoints = "true" }
    shielded_instance_config {
      enable_secure_boot          = true
      enable_integrity_monitoring = true
    }
  }
  depends_on = [google_project_iam_member.nodes]
}
resource "google_container_node_pool" "lab" {
  name       = "lab"
  location   = var.zone
  cluster    = google_container_cluster.lab.name
  node_count = 1
  node_config {
    machine_type    = "e2-standard-2"
    disk_size_gb    = 30
    image_type      = "COS_CONTAINERD"
    service_account = google_service_account.nodes.email
    oauth_scopes    = ["https://www.googleapis.com/auth/cloud-platform"]
    metadata        = { disable-legacy-endpoints = "true" }
    workload_metadata_config { mode = "GKE_METADATA" }
    shielded_instance_config {
      enable_secure_boot          = true
      enable_integrity_monitoring = true
    }
  }
  management {
    auto_repair  = true
    auto_upgrade = true
  }
}
output "cluster" {
  value = { provider = "gcp", name = google_container_cluster.lab.name, region = var.region, zone = var.zone, account = var.project_id, endpoint = "https://${google_container_cluster.lab.endpoint}" }
}
