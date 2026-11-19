data "google_project" "project" {
  project_id = var.project-id
}

locals {
  # Cloud Run gives a service a deterministic URL, "https://[TAG---]SERVICE_NAME-PROJECT_NUMBER.REGION.run.app", which
  # "lets you predict the service URL before the service is created" and "is only available for DNS segments of 63
  # characters or less" (https://docs.cloud.google.com/run/docs/triggering/https-request). Computing it, instead of
  # reading the service's URL, tells the server its own URL without a dependency cycle.
  public_base_url = "https://${var.name}-${data.google_project.project.number}.${var.region}.run.app"

  environment = merge(var.container.environment, {
    GATLING_SERVER_PUBLIC_BASE_URL  = local.public_base_url
    GATLING_MODEL_ENDPOINT_BASE_URL = var.server.model.base-url
    GATLING_MODEL_ENDPOINT_MODEL    = var.server.model.name
  })

  secrets = {
    for name, secret in {
      GATLING_MODEL_ENDPOINT_API_KEY = var.server.model.api-key-secret
      GATLING_MCP_REQUEST_STATE_KEY  = var.server.request-state-key-secret
    } : name => secret if secret != null
  }
}
