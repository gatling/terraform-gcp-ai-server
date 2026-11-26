locals {
  # Cloud Run fetches a Docker Hub image through mirror.gcr.io, Google's cache of Docker Hub: "Artifact Registry adds
  # frequently requested images to the cache so they are available for future requests. However, there is no guarantee
  # that a particular image will remain cached for an extended period of time"
  # (https://docs.cloud.google.com/artifact-registry/docs/pull-cached-dockerhub-images). The server's first release
  # failed there with "Image 'mirror.gcr.io/gatlingcorp/gatling-ai-server:latest' not found". Google says "You should
  # only consider Docker Hub for deploying popular container images such as Docker Official Images or Docker Sponsored
  # OSS images", and "For higher availability, Google recommends deploying these Docker Hub or GitHub Container
  # Registry images using an Artifact Registry remote repository" (https://docs.cloud.google.com/run/docs/deploying).
  #
  # Docker reads the first part of an image name as a registry host only when it is "localhost", or holds a ".", a ":"
  # or a capital letter: any other name, such as gatlingcorp/gatling-ai-server:<version>, is on Docker Hub
  # (splitDockerDomain in https://github.com/distribution/reference/blob/main/normalize.go).
  image_parts = split("/", var.container.image)
  image_host = (
    length(local.image_parts) > 1 && (local.image_parts[0] == "localhost" || can(regex("[.:A-Z]", local.image_parts[0])))
    ? local.image_parts[0]
    : ""
  )
  docker_hub = contains(["", "docker.io", "index.docker.io", "registry-1.docker.io"], local.image_host)
  docker_hub_path = (
    local.image_host == ""
    ? var.container.image
    : join("/", slice(local.image_parts, 1, length(local.image_parts)))
  )

  # The repository's address, LOCATION-docker.pkg.dev/PROJECT/REPOSITORY, built from its arguments: its registry_uri
  # attribute is newer than the google provider 7.0 this module supports. The address of a domain-scoped project,
  # example.com:my-project, is LOCATION-docker.pkg.dev/example.com/my-project/REPOSITORY
  # (https://docs.cloud.google.com/artifact-registry/docs/docker/names).
  image = (
    local.docker_hub
    ? join("/", [
      "${google_artifact_registry_repository.docker_hub[0].location}-docker.pkg.dev",
      replace(google_artifact_registry_repository.docker_hub[0].project, ":", "/"),
      google_artifact_registry_repository.docker_hub[0].repository_id,
      local.docker_hub_path,
    ])
    : var.container.image
  )
}

resource "google_artifact_registry_repository" "docker_hub" {
  count = local.docker_hub ? 1 : 0

  project       = var.project_id
  location      = var.region
  repository_id = "${var.name}-docker-hub"
  description   = "Docker Hub, for the Gatling AI Server's image"
  format        = "DOCKER"
  mode          = "REMOTE_REPOSITORY"
  labels        = var.labels

  remote_repository_config {
    description = "Docker Hub"
    docker_repository {
      public_repository = "DOCKER_HUB"
    }
  }

  # The repository keeps each version it fetches. The cleanup policies delete all but the last 2 releases once they are
  # a week old: "A keep policy only exempts matching artifacts from deletion; it doesn't delete artifacts", and "If an
  # artifact version matches criteria in both a delete policy and a keep policy, Artifact Registry applies the keep
  # policy" (https://docs.cloud.google.com/artifact-registry/docs/repositories/cleanup-policy-overview). A deleted
  # version is only a cached copy, fetched again from Docker Hub at its next pull. The provider sets no default for the
  # dry run.
  cleanup_policy_dry_run = false

  # A release Cloud Run pulls is two versions: the image index and its linux/amd64 image, the only one Cloud Run runs
  # ("Cloud Run specifically supports the Linux x86_64 ABI format", https://docs.cloud.google.com/run/docs/container-contract),
  # which cleanup keeps while the index is kept ("Cleanup policies for Docker images don't delete images referenced by
  # a parent manifest", https://docs.cloud.google.com/artifact-registry/docs/repositories/cleanup-policy).
  cleanup_policies {
    id     = "keep-last-2-releases"
    action = "KEEP"
    most_recent_versions {
      keep_count = 4
    }
  }

  cleanup_policies {
    id     = "delete-older-versions"
    action = "DELETE"
    condition {
      tag_state  = "ANY"
      older_than = "7d"
    }
  }
}
