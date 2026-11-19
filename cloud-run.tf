resource "google_cloud_run_v2_service" "server" {
  project             = var.project-id
  name                = var.name
  location            = var.region
  ingress             = "INGRESS_TRAFFIC_ALL"
  deletion_protection = var.deletion-protection
  labels              = var.labels

  # Public without an allUsers binding, which the domain restricted sharing policy refuses: the server itself requires
  # a Gatling token on /mcp.
  invoker_iam_disabled = true

  # The server keeps its state in memory: exactly one instance. It is set on the service, since "revision-level scaling
  # is only available for services that previously had the feature configured"
  # (https://docs.cloud.google.com/run/docs/configuring/max-instances).
  scaling {
    min_instance_count = 1
    max_instance_count = 1
  }

  template {
    service_account       = google_service_account.service_account.email
    execution_environment = "EXECUTION_ENVIRONMENT_GEN2"
    # One tool call waits up to 9 min 30 s (GATLING_SERVER_SYNC_TIMEOUT): the request timeout is 60 s above it.
    timeout = "630s"

    containers {
      image = var.container.image

      ports {
        container_port = 8080
      }

      resources {
        limits = {
          cpu    = var.container.cpu
          memory = var.container.memory
        }
        # CPU always allocated, so a conversion keeps running between requests.
        cpu_idle          = false
        startup_cpu_boost = true
      }

      dynamic "env" {
        for_each = local.environment
        content {
          name  = env.key
          value = env.value
        }
      }

      dynamic "env" {
        for_each = local.secrets
        content {
          name = env.key
          value_source {
            secret_key_ref {
              secret  = env.value
              version = "latest"
            }
          }
        }
      }

      startup_probe {
        http_get {
          path = "/q/health/ready"
          port = 8080
        }
        period_seconds    = 10
        timeout_seconds   = 5
        failure_threshold = 30
      }
    }
  }

  # Cloud Run refuses a revision whose service account cannot read its secrets.
  depends_on = [google_secret_manager_secret_iam_member.secret_accessor]
}
