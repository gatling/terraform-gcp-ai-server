output "url" {
  description = "The server's run.app URL, which it is given as GATLING_SERVER_PUBLIC_BASE_URL. MCP clients connect to <url>/mcp."
  value       = local.public_base_url
  depends_on  = [google_cloud_run_v2_service.server]
}

output "service-account-email" {
  description = "Email of the service account the server runs as."
  value       = google_service_account.service_account.email
}
