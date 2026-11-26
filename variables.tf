variable "project_id" {
  description = "ID of the Google Cloud project to deploy the server in."
  type        = string

  validation {
    condition     = length(var.project_id) > 0
    error_message = "The project ID must not be empty."
  }
}

variable "region" {
  description = "Cloud Run region to deploy the server in, such as europe-west1."
  type        = string

  validation {
    condition     = can(regex("^[a-z]+-[a-z]+[0-9]+$", var.region))
    error_message = "The region must be a Google Cloud region name, such as europe-west1."
  }
}

variable "name" {
  description = "Name of the Cloud Run service and of its service account."
  type        = string
  default     = "gatling-ai-server"

  # A valid Cloud Run service name (49 characters at most) and service account ID (6 to 30 characters), short enough
  # for the service's deterministic URL, whose first DNS segment, the name and the project number, must be 63
  # characters or less.
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.name))
    error_message = "The name must be 6-30 characters, start with a lowercase letter, end with a lowercase letter or a digit, and contain only lowercase letters, digits, and hyphens."
  }
}

variable "container" {
  description = "Container configuration for the server."
  type = object({
    image       = optional(string, "docker.io/gatlingcorp/gatling-ai-server:latest")
    cpu         = optional(string, "1")
    memory      = optional(string, "2Gi")
    environment = optional(map(string), {})
  })
  default = {}

  validation {
    condition     = length(var.container.image) > 0
    error_message = "The image must not be empty."
  }

  # CPU always allocated and the second generation execution environment both need at least 1 CPU.
  validation {
    condition     = contains(["1", "2", "4", "6", "8"], var.container.cpu)
    error_message = "The CPU must be one of 1, 2, 4, 6 or 8."
  }

  validation {
    condition     = can(regex("^[0-9]+(Mi|Gi)$", var.container.memory))
    error_message = "The memory must be a quantity in Mi or Gi, such as 2Gi."
  }

  # Cloud Run's memory range for each CPU count, at least 512 MiB in the second generation execution environment
  # (https://docs.cloud.google.com/run/docs/configuring/services/memory-limits). A malformed CPU or memory passes here
  # and fails the validations above.
  validation {
    condition = try(alltrue([
      for size in [regex("^([0-9]+)(Mi|Gi)$", var.container.memory)] :
      tonumber(size[0]) * (size[1] == "Gi" ? 1024 : 1) >= { "1" = 512, "2" = 512, "4" = 2048, "6" = 4096, "8" = 4096 }[var.container.cpu] &&
      tonumber(size[0]) * (size[1] == "Gi" ? 1024 : 1) <= { "1" = 4096, "2" = 8192, "4" = 16384, "6" = 24576, "8" = 32768 }[var.container.cpu]
    ]), true)
    error_message = "The memory must be in Cloud Run's range for the CPU: 512Mi to 4Gi for 1 CPU, 512Mi to 8Gi for 2, 2Gi to 16Gi for 4, 4Gi to 24Gi for 6, 4Gi to 32Gi for 8."
  }

  validation {
    condition = length(setintersection(keys(var.container.environment), [
      "GATLING_SERVER_PUBLIC_BASE_URL",
      "GATLING_MODEL_ENDPOINT_BASE_URL",
      "GATLING_MODEL_ENDPOINT_MODEL",
      "GATLING_MODEL_ENDPOINT_API_KEY",
      "GATLING_MCP_REQUEST_STATE_KEY",
    ])) == 0
    error_message = "The environment must not set GATLING_SERVER_PUBLIC_BASE_URL, GATLING_MODEL_ENDPOINT_BASE_URL, GATLING_MODEL_ENDPOINT_MODEL, GATLING_MODEL_ENDPOINT_API_KEY or GATLING_MCP_REQUEST_STATE_KEY: the module sets them."
  }
}

variable "server" {
  description = "Server configuration: the model endpoint, and the Secret Manager secrets the server reads."
  type = object({
    model = object({
      base_url       = string
      name           = string
      api_key_secret = string
    })
    request_state_key_secret = optional(string)
  })

  validation {
    condition     = can(regex("^https?://", var.server.model.base_url))
    error_message = "The model base URL must start with https:// (or http:// with GATLING_MODEL_ENDPOINT_ALLOW_PLAIN_HTTP set to true)."
  }

  validation {
    condition     = length(var.server.model.name) > 0
    error_message = "The model name must not be empty."
  }

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]{1,255}$", var.server.model.api_key_secret))
    error_message = "The model API key secret must be the name of a Secret Manager secret in the project: 1-255 letters, digits, hyphens, and underscores."
  }

  validation {
    condition     = var.server.request_state_key_secret == null || can(regex("^[A-Za-z0-9_-]{1,255}$", var.server.request_state_key_secret))
    error_message = "The request state key secret must be the name of a Secret Manager secret in the project: 1-255 letters, digits, hyphens, and underscores."
  }
}

variable "deletion_protection" {
  description = "Whether Terraform refuses to delete the Cloud Run service."
  type        = bool
  default     = false
}

variable "labels" {
  description = "Labels to put on the Cloud Run service and the Artifact Registry repository."
  type        = map(string)
  default     = {}
}
