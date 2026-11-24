resource "google_service_account" "service_account" {
  project      = var.project_id
  account_id   = var.name
  display_name = "Gatling AI Server"
}

resource "google_secret_manager_secret_iam_member" "secret_accessor" {
  for_each = toset(values(local.secrets))

  project   = var.project_id
  secret_id = each.value
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.service_account.email}"
}
