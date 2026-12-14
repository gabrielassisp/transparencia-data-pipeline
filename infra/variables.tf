variable "project_id" { type = string }
variable "region" {
  type    = string
  default = "us-central1"
}
variable "bq_location" {
  type    = string
  default = "US"
}

variable "bucket_location" {
  type    = string
  default = "US-CENTRAL1" # o bucket do lake foi criado nessa região em 30/11/2026
}
