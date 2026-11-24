provider "google" {
  project = "<ProjectId>"
  region  = "europe-west1"
}

# Deploy a Gatling AI Server on Cloud Run
# Reference: https://docs.gatling.io/ai/server/
module "ai_server" {
  # From the Terraform Registry: source = "gatling/ai-server/gcp"
  source     = "../"
  project_id = "<ProjectId>"
  region     = "europe-west1"
  # name     = "gatling-ai-server"

  # Reference: https://docs.gatling.io/ai/server/configuration/
  server = {
    model = {
      base_url       = "https://<ModelEndpointHost>/v1"
      name           = "<ModelName>"
      api_key_secret = "gatling-ai-model-api-key"
    }
    # request_state_key_secret = "gatling-ai-request-state-key"
  }

  # container = {
  #   image  = "docker.io/gatlingcorp/gatling-ai-server:<Version>"
  #   cpu    = "1"
  #   memory = "2Gi"
  #   environment = {
  #     GATLING_UPLOAD_MAX_BYTES = "10485760"
  #   }
  # }
  # deletion_protection = false
  # labels              = {}
}

output "url" {
  value = module.ai_server.url
}
