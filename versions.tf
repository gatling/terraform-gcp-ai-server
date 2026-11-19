terraform {
  required_version = ">= 1.5"

  required_providers {
    google = {
      source = "hashicorp/google"
      # 7.0.0 is the first release whose google_cloud_run_v2_service takes a service-level
      # scaling.max_instance_count.
      version = ">= 7.0"
    }
  }
}
