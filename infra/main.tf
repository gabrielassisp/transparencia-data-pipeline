terraform {
  required_providers {
    google = { source = "hashicorp/google", version = "~> 5.0" }
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
}

resource "google_storage_bucket" "lake" {
  name                        = "${var.project_id}-transparencia-lake"
  location                    = var.bucket_location
  uniform_bucket_level_access = true
  force_destroy               = false
  lifecycle { prevent_destroy = true }
}

resource "google_bigquery_dataset" "camadas" {
  # bronze: tabelas externas; transparencia_*: criados pelo dbt (schema silver/gold); audit: cargas
  for_each   = toset(["bronze", "transparencia", "transparencia_silver", "transparencia_gold", "audit"])
  dataset_id = each.key
  location   = var.bq_location
  lifecycle { prevent_destroy = true }
}

# Tabelas externas da bronze: lêem o Parquet direto do GCS, com partições hive.
# O schema é explícito para a tabela poder ser criada antes da primeira carga.
locals {
  bronze = {
    bolsa_familia_municipio = ["ano", "mes"]
    despesas_por_orgao      = ["ano"]
  }
}

resource "google_bigquery_table" "bronze" {
  for_each            = local.bronze
  dataset_id          = google_bigquery_dataset.camadas["bronze"].dataset_id
  table_id            = each.key
  deletion_protection = false

  external_data_configuration {
    source_format = "PARQUET"
    autodetect    = false
    source_uris   = ["gs://${google_storage_bucket.lake.name}/bronze/${each.key}/*"]
    schema = jsonencode(concat(
      [for c in ["payload", "_carregado_em", "_dominio"] : { name = c, type = "STRING" }],
      [for k in each.value : { name = "_${k}", type = "STRING" }]
    ))
    hive_partitioning_options {
      mode              = "AUTO"
      source_uri_prefix = "gs://${google_storage_bucket.lake.name}/bronze/${each.key}/"
    }
  }
}

# A conta de serviço que roda o pipeline é criada manualmente (ver README):
# o Terraform roda com ela, então não pode criá-la.
output "bucket" { value = google_storage_bucket.lake.name }
