# Working in this repository

A Terraform module that deploys gatling-ai-server, the MCP server customers self-host to convert JMeter test plans
into Gatling simulations, on Google Cloud Run. It is published on the Terraform Registry as `gatling/ai-server/gcp`
from its first release.

## Where the settings are

- The server's settings: the [configuration reference](https://docs.gatling.io/ai/server/configuration/). Check a setting's name there before using it.
- The public documentation: https://docs.gatling.io/ai/server/.

## Layout

| Path | What it is |
|---|---|
| `versions.tf` | Terraform and google provider versions |
| `variables.tf`, `outputs.tf` | Inputs and outputs, in snake_case |
| `main.tf` | The run.app URL and the container's environment and secrets |
| `iam.tf` | The service account and its access to the secrets |
| `cloud-run.tf` | The Cloud Run service |
| `registry.tf` | The Artifact Registry remote repository of Docker Hub that an image on Docker Hub is pulled through |
| `example/` | Every input, with the module from `../` |
| `samples/EcommApp.zip` | A JMeter plan for a first conversion |

## Checks

```bash
terraform fmt -check -recursive
terraform init -backend=false && terraform validate
cd example && terraform init -backend=false && terraform validate
```

The `build` workflow runs them on every pull request to `main`; an organization ruleset requires its `build` check.
Delete `.terraform/` and `.terraform.lock.hcl` afterwards: they are ignored, never committed.

## Conventions

- Every name is snake_case: inputs, the attributes of object inputs, outputs, locals and resources. Terraform's
  [style guide](https://developer.hashicorp.com/terraform/language/style) separates words with underscores in the
  names of resources, variables, outputs and locals. Inputs are objects with `optional()` defaults and one `validation`
  per rule, as in `terraform-gcp-control-plane`, whose kebab-case names this module drops.
- A comment that relies on a Cloud Run behaviour quotes the Google Cloud page that states it.
- Commit subjects are conventional, `type: summary` (`feat`, `fix`, `chore`, `docs`), with no scope.
- A user-visible change adds one bullet to `CHANGELOG.md` in the same pull request. `CHANGELOG.md` is the next
  release's notes, and holds `No changes` when there are none.
- Pull request bodies hold the sections Merge Danger, TL;DR, Why, Sketch and Evidence, in that order.
- Dependabot's pull requests are squashed and merged by the `Auto Merge` workflow once their `Build` passes.
- `main` requires signed commits: the `Release` workflow makes its commits through GitHub's API, which signs them
  (`.github/scripts/commit-via-api.sh`), never with `git push`.

## Releasing

Versions follow semver; the first release is `0.1.0`. Run the `Release` workflow by hand on `main` (Actions, Release,
Run workflow) with the bump type, `minor` for `0.1.0`. It tags `v<version>`, creates the GitHub release with
`CHANGELOG.md` as its notes, then resets `CHANGELOG.md` to `No changes`. A `*-milestone` bump only tags. The first
time, once `v0.1.0` exists, a person publishes the module on the Terraform Registry by hand, as its
[publishing page](https://developer.hashicorp.com/terraform/registry/modules/publish) says (Upload, sign in with
GitHub, select this repository, Publish Module). The same page says that the first publish registers a webhook on
the repository, which publishes each later `v<version>` tag on the Registry, usually in less than a minute; the
repository can lack that webhook, so check, after each release, that the Registry lists the new version:

```bash
curl -fsS https://registry.terraform.io/v1/modules/gatling/ai-server/gcp/versions
```

When it does not, a few minutes after the tag, a Registry owner signs in to the Registry with GitHub, opens the
module's page and clicks Resync Module under Manage Module. HashiCorp's publishing page asks for a resync only then,
since a resync syncs every version of the module again.

## Invariants a change must keep

- Exactly one instance: `scaling` on the service with `min_instance_count = max_instance_count = 1`. The server
  keeps its state in memory, and a second instance shares none of it.
- CPU always allocated (`cpu_idle = false`), so a conversion keeps running between requests.
- A request timeout of `630s`, 60 s above the longest tool call (`GATLING_SERVER_SYNC_TIMEOUT`, `PT9M30S`).
- `GATLING_SERVER_PUBLIC_BASE_URL` equals the service's run.app URL,
  `https://<name>-<project number>.<region>.run.app`, which `container.environment` cannot override.
- An image on Docker Hub, by Docker's reading of its name, is pulled through the module's Artifact Registry remote
  repository of Docker Hub, never named to Cloud Run as is: Cloud Run would fetch it through mirror.gcr.io, which keeps
  frequently requested images only, with no guarantee.
- Secrets come only from Secret Manager (`value_source.secret_key_ref`), never as plain values or inputs.
- The data is ephemeral: the filesystem is in memory and the module mounts no volume. The README says it resets at
  each restart.
