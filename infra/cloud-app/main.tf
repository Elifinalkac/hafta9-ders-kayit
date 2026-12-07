variable "image_ref" { type = string }
variable "banner" {
  type    = string
  default = "Bulutta Ders Kayıt Hizmeti"
}
module "course_service" {
  source    = "../modules/course_service"
  namespace = "hafta9"
  image_ref = var.image_ref
  replicas  = 1
  banner    = var.banner
}
