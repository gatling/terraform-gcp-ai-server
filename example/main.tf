provider "google" {
  project = "<ProjectId>"
  region  = "europe-west1"
}

# Deploy a Gatling AI Server on Cloud Run
# Reference: https://docs.gatling.io/ai/server/
module "ai-server" {
  # From the Terraform Registry: source = "gatling/ai-server/gcp"
  source     = "../"
  project-id = "<ProjectId>"
  region     = "europe-west1"
  # name     = "gatling-ai-server"

  # Reference: https://docs.gatling.io/ai/server/configuration/
  server = {
    model = {
      base-url       = "https://<ModelEndpointHost>/v1"
      name           = "<ModelName>"
      api-key-secret = "gatling-ai-model-api-key"
    }
    # request-state-key-secret = "gatling-ai-request-state-key"
  }

  # container = {
  #   image  = "docker.io/gatlingcorp/gatling-ai-server:<Version>"
  #   cpu    = "1"
  #   memory = "2Gi"
  #   environment = {
  #     GATLING_UPLOAD_MAX_BYTES = "10485760"
  #   }
  # }
  # deletion-protection = false
  # labels              = {}
}

output "url" {
  value = module.ai-server.url
}
