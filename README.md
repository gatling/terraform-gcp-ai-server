# terraform-gcp-ai-server

Terraform module to deploy a [Gatling AI Server](https://docs.gatling.io/ai/server/) on Google Cloud Run.

Gatling AI Server is the MCP server that converts JMeter test plans into Gatling simulations for Gatling Enterprise
users. Your team's AI assistants reach it over HTTPS and sign in with their Gatling Enterprise account.

![Your users' AI assistant reaches Gatling AI Server in your Google Cloud project through Cloud Run's HTTPS run.app URL, which ends a request after 630 s; Cloud Run runs the single server instance as a service account that can only read the secrets you created in Secret Manager; the server's data folder is on Cloud Run's in-memory filesystem; the server sends code snippets to your model endpoint and validates tokens against Gatling's sign-in service, where users sign in from their browser](https://github.com/gatling/terraform-gcp-ai-server/raw/main/docs/architecture.png)

## Features

- Deploys a Gatling AI Server as a Cloud Run service with exactly one instance, on its `run.app` URL
- Pulls the image from Docker Hub through an Artifact Registry remote repository in the service's region, which keeps
  the last 2 releases (see [Image from Docker Hub](#image-from-docker-hub))
- Keeps the CPU allocated between requests, so a conversion keeps running, and gives a request 630 s: 60 s more than
  the longest tool call
- Reads the model API key and the MCP request state key from Secret Manager
- Creates a service account that can read those secrets only
- Serves the server publicly with no `allUsers` IAM binding: the server itself requires a Gatling Enterprise sign-in

## Prerequisites

- Terraform `>= 1.5`
- Google provider `>= 7.0`
- An existing Google Cloud project with the Cloud Run Admin, Secret Manager, IAM (to create the service account),
  Cloud Resource Manager (to read the project number) and Artifact Registry (to create the repository of Docker Hub)
  APIs enabled
- A Google Cloud identity to run Terraform with, allowed to create, read, update and delete what the module manages:
  the Cloud Run service, with `run.services.setIamPolicy` to turn off its invoker IAM check; the service account, with
  `iam.serviceAccounts.actAs` on it; an IAM binding on each secret you name; and, for an image on Docker Hub, the
  Artifact Registry repository. It also reads the project (`resourcemanager.projects.get`). Owner allows all of it.
  Editor doesn't: only Owner and Cloud Run Admin can turn off the invoker IAM check
  ([Managing access](https://docs.cloud.google.com/run/docs/securing/managing-access))
- An OpenAI-compatible model endpoint, and its API key stored in Secret Manager

> [!IMPORTANT]
> This module does **not** create the project, enable its APIs or create the secrets. These must exist before you
> apply it.

## Install

1. Enable the APIs, then store the model endpoint's API key in Secret Manager, and a request state key, which lets the
   server ask stateless MCP clients questions:

   ```bash
   gcloud services enable run.googleapis.com secretmanager.googleapis.com iam.googleapis.com \
     cloudresourcemanager.googleapis.com artifactregistry.googleapis.com --project=<ProjectId>
   read -rs MODEL_API_KEY   # paste the model endpoint's API key
   printf '%s' "$MODEL_API_KEY" | gcloud secrets create gatling-ai-model-api-key --project=<ProjectId> --data-file=-
   openssl rand -base64 32 | gcloud secrets create gatling-ai-request-state-key --project=<ProjectId> --data-file=-
   ```

2. Call the module from your Terraform configuration, with a pinned server version:

   ```hcl
   module "ai_server" {
     source  = "gatling/ai-server/gcp"
     version = "~> 0.1"

     project_id = "<ProjectId>"
     region     = "europe-west1"

     server = {
       model = {
         base_url       = "https://<ModelEndpointHost>/v1"
         name           = "<ModelName>"
         api_key_secret = "gatling-ai-model-api-key"
       }
       request_state_key_secret = "gatling-ai-request-state-key"
     }

     container = {
       image = "docker.io/gatlingcorp/gatling-ai-server:<Version>"
     }
   }

   output "url" {
     value = module.ai_server.url
   }
   ```

   The image defaults to `latest`: pin a version in production. The [complete example](example/) shows every input.

3. Apply it, check that the server is ready, and add it to your AI assistant at `<url>/mcp`, here Claude Code:

   ```bash
   terraform init
   terraform apply
   curl -fsS "$(terraform output -raw url)/q/health/ready"
   claude mcp add --transport http --scope user gatling-ai "$(terraform output -raw url)/mcp"
   ```

   [Connect your AI assistant](https://docs.gatling.io/ai/server/connect/) covers the other assistants. For a first
   conversion, ask your assistant, from a clone of this repository: "Convert samples/EcommApp.zip to a Gatling
   simulation." [`samples/EcommApp.zip`](samples/EcommApp.zip) is a JMeter test plan with its CSV files.

## Inputs

| Name                              | Description                                                                                                                                                                                             | Type          | Default                                          | Required |
|-----------------------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|---------------|--------------------------------------------------|----------|
| `project_id`                      | ID of the Google Cloud project to deploy the server in                                                                                                                                                  | `string`      |                                                  | yes      |
| `region`                          | Cloud Run region, such as `europe-west1`                                                                                                                                                                | `string`      |                                                  | yes      |
| `name`                            | Name of the Cloud Run service and of its service account: 6 to 30 lowercase letters, digits and hyphens, starting with a letter                                                                        | `string`      | `"gatling-ai-server"`                            | no       |
| `server.model.base_url`           | Root of the OpenAI-compatible model endpoint, `GATLING_MODEL_ENDPOINT_BASE_URL`                                                                                                                         | `string`      |                                                  | yes      |
| `server.model.name`               | Model's name at the provider, `GATLING_MODEL_ENDPOINT_MODEL`                                                                                                                                            | `string`      |                                                  | yes      |
| `server.model.api_key_secret`     | Name of the Secret Manager secret that holds the model endpoint's API key, `GATLING_MODEL_ENDPOINT_API_KEY`                                                                                             | `string`      |                                                  | yes      |
| `server.request_state_key_secret` | Name of the Secret Manager secret that holds the request state key, `GATLING_MCP_REQUEST_STATE_KEY`: at least 32 random bytes in base64. Without it, stateless MCP clients are asked no questions        | `string`      | `null`                                           | no       |
| `container.image`                 | Server image. An image on Docker Hub is pulled through the module's repository of Docker Hub, any other one as given (see [Image from Docker Hub](#image-from-docker-hub)) | `string`      | `"docker.io/gatlingcorp/gatling-ai-server:latest"` | no       |
| `container.cpu`                   | CPU limit: `1`, `2`, `4`, `6` or `8`                                                                                                                                                                    | `string`      | `"1"`                                            | no       |
| `container.memory`                | Memory limit, shared with the in-memory filesystem (see [Data and restarts](#data-and-restarts)), in `Mi` or `Gi`, within Cloud Run's range for the CPU: `512Mi` to `4Gi` for 1 CPU, `512Mi` to `8Gi` for 2, `2Gi` to `16Gi` for 4, `4Gi` to `24Gi` for 6, `4Gi` to `32Gi` for 8 | `string`      | `"2Gi"`                                          | no       |
| `container.environment`           | Other [server settings](https://docs.gatling.io/ai/server/configuration/), as environment variables: the limits, the logs                                                                               | `map(string)` | `{}`                                             | no       |
| `deletion_protection`             | Whether Terraform refuses to delete the Cloud Run service                                                                                                                                               | `bool`        | `false`                                          | no       |
| `labels`                          | Labels to put on the Cloud Run service and the Artifact Registry repository                                                                                                                             | `map(string)` | `{}`                                             | no       |

The secrets are in the `project_id` project. The server reads their `latest` version when it starts, so a new version
takes effect at the next restart.

`container.environment` is stored in plain text in the Terraform state and in the service's configuration: put no
secret there. It cannot set the variables the module sets.

## Outputs

| Name                    | Description                                                                                                                                                        |
|-------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `url`                   | The server's `run.app` URL, `https://<name>-<project number>.<region>.run.app`, which the module gives the server as `GATLING_SERVER_PUBLIC_BASE_URL`. MCP clients connect to `<url>/mcp` |
| `service_account_email` | Email of the service account the server runs as                                                                                                                    |

## Image from Docker Hub

Cloud Run fetches a Docker Hub image through Google's cache of Docker Hub, which keeps frequently requested images and
makes "no guarantee that a particular image will remain cached"
([Pull cached Docker Hub images](https://docs.cloud.google.com/artifact-registry/docs/pull-cached-dockerhub-images)).
The server's first release failed to deploy that way, with `Image 'mirror.gcr.io/gatlingcorp/gatling-ai-server:latest' not
found`. Google says to consider Docker Hub only for "popular container images such as Docker Official Images", and
recommends an Artifact Registry remote repository for higher availability
([Deploying container images](https://docs.cloud.google.com/run/docs/deploying)).

So for an image on Docker Hub, the module creates an Artifact Registry remote repository of Docker Hub,
`<name>-docker-hub`, in the service's region, and Cloud Run pulls the image through it. An image is on Docker Hub when
its name starts with `docker.io/`, or names no registry, as `gatlingcorp/gatling-ai-server:<Version>` does.

The repository fetches each release from Docker Hub the first time Cloud Run pulls it, and keeps it. Its cleanup
policies delete all but the last 2 releases once they are a week old, and a deleted release is fetched again at its next
pull. The last 2 releases take about 370 MiB: Artifact Registry stores 0.5 GiB per billing account for free, then about
$0.10 per GiB a month ([pricing](https://cloud.google.com/artifact-registry/pricing)). Cloud Run pulls the image from
the same region at no cost.

An image from any other registry, such as one you copy the image to, is pulled as given, and the module creates no
repository.

## Data and restarts

The server keeps nothing across a restart: this module keeps no persistent storage. A restart loses the conversions in
progress, the uploads and the download links, which the server keeps in memory. It also resets the day's model token
count, so the model token quota starts over.

- [Cloud Run's filesystem](https://docs.cloud.google.com/run/docs/container-contract) is in memory. What the server
  writes to it counts against the memory limit and is lost when the instance stops.
- The JVM's heap can grow to 75 % of the memory limit, and the filesystem shares the rest with the JVM's other memory.
- The instance restarts at every change that makes a new revision, such as a new image or setting, and whenever
  Cloud Run restarts it: ["Minimum instances can be restarted at any time."](https://docs.cloud.google.com/run/docs/configuring/min-instances)
- The service has one instance, but Cloud Run's maximum
  ["can be exceeded for a brief period due to circumstances such as traffic spikes"](https://docs.cloud.google.com/run/docs/configuring/max-instances),
  and while a new revision takes over, a request may reach either revision. A request that reaches an instance
  without the conversion, upload or download it names fails: retry it.

## Limits

- **Request timeout**: Cloud Run ends a request after 630 s. Keep `GATLING_SERVER_SYNC_TIMEOUT` at or under its
  default, `PT9M30S`.
- **Upload size**: Cloud Run caps an HTTP/1 request at [32 MiB](https://docs.cloud.google.com/run/quotas). Keep
  `GATLING_UPLOAD_MAX_BYTES`, 10 MiB by default, under it.
- **Image**: Cloud Run resolves the image tag to a digest when it creates a revision, so `latest` doesn't follow new
  releases. Pin a version, and change it to upgrade.
- **Custom domain**: the module serves the `run.app` URL only. A custom domain needs a load balancer in front of the
  service, which this module doesn't create: Cloud Run's
  [domain mapping](https://docs.cloud.google.com/run/docs/mapping-custom-domains) is in Preview.
- **Public access**: the module disables Cloud Run's
  [invoker IAM check](https://docs.cloud.google.com/run/docs/securing/managing-access), which works under the domain
  restricted sharing policy that refuses an `allUsers` binding. An organization policy that enforces
  `constraints/run.managed.requireInvokerIam`, which is not enforced by default, refuses it.

## Uninstall

```bash
terraform destroy
```

It also deletes the repository of Docker Hub and the images it keeps. With `deletion_protection = true`, set it to
`false` and apply first. The secrets stay: delete them with `gcloud secrets delete`.

## Requirements

| Name                                                                | Version |
|---------------------------------------------------------------------|---------|
| [terraform](https://www.terraform.io/)                              | >= 1.5  |
| [google](https://registry.terraform.io/providers/hashicorp/google/) | >= 7.0  |

## Providers

| Name                                                                |
|---------------------------------------------------------------------|
| [google](https://registry.terraform.io/providers/hashicorp/google/) |

## Resources

| Name                                      | Type        |
|-------------------------------------------|-------------|
| `google_cloud_run_v2_service`             | resource    |
| `google_artifact_registry_repository`     | resource    |
| `google_service_account`                  | resource    |
| `google_secret_manager_secret_iam_member` | resource    |
| `google_project`                          | data source |

## Documentation

- [Gatling AI Server](https://docs.gatling.io/ai/server/)
- [Configuration](https://docs.gatling.io/ai/server/configuration/)
- [Connect your AI assistant](https://docs.gatling.io/ai/server/connect/)

## License

Apache 2.0 — see [LICENSE](LICENSE) for details.
