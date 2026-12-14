# Recursos criados antes do estado remoto existir (30/11/2026).
# Os blocos import trazem esses recursos para o estado sem recriá-los.
import {
  to = google_storage_bucket.lake
  id = "${var.project_id}-transparencia-lake"
}

import {
  for_each = toset(["bronze", "transparencia_silver", "transparencia_gold", "audit"])
  to       = google_bigquery_dataset.camadas[each.key]
  id       = "projects/${var.project_id}/datasets/${each.key}"
}

import {
  for_each = toset(["bolsa_familia_municipio", "despesas_por_orgao"])
  to       = google_bigquery_table.bronze[each.key]
  id       = "projects/${var.project_id}/datasets/bronze/tables/${each.key}"
}
