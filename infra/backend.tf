# Estado remoto num bucket próprio (criado pelo workflow infra.yml antes do init).
terraform {
  backend "gcs" {
    prefix = "terraform/state"
  }
}
