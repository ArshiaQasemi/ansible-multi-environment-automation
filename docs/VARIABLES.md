# Variables and secrets

## Variables provided by the application pipeline

These values are ordinary, non-secret downstream pipeline variables:

| Variable | Example | Meaning |
|---|---|---|
| `APP_NAME` | `nextjs-frontend` | Stable lowercase application/Compose project name |
| `TARGET_HOST` | `dev-docker-01` | Host alias in the selected inventory |
| `SOURCE_PROJECT_ID` | `1234` | Numeric GitLab project ID containing the Compose file |
| `SOURCE_COMMIT` | 40-character SHA | Exact commit from which to download the Compose file |
| `COMPOSE_PATH` | `deploy/compose.yaml` | Compose file path in the application repository |
| `APP_IMAGE` | `nexus.internal:8086/frontend/app:abc123` | Image already pushed to Nexus |
| `APP_HTTP_PORT` | `8080` | Host port published by the Compose file |
| `COMPOSE_ENV_OVERRIDES` | `API_IMAGE=...` | Optional additional non-secret Compose interpolation values |

`SOURCE_COMMIT` should be the full `$CI_COMMIT_SHA`, not a short SHA or branch name. This ensures the Compose file comes from the same commit that produced the image.

`TARGET_HOST` must be an inventory alias. The central job checks that the alias exists in the inventory selected by the pipeline input.

## Compose interpolation variables

The central pipeline always creates a Compose `.env` file containing:

```dotenv
APP_IMAGE=<image passed by the application pipeline>
APP_HTTP_PORT=<host port passed by the application pipeline>
```

A single-image application can use these variables directly:

```yaml
services:
  web:
    image: ${APP_IMAGE:?APP_IMAGE must be set}
    ports:
      - "${APP_HTTP_PORT:-8080}:3000"
```

A multi-service application can additionally pass `COMPOSE_ENV_OVERRIDES` with one `KEY=value` entry per line:

```yaml
COMPOSE_ENV_OVERRIDES: |
  API_IMAGE=nexus.internal:8086/my-api:abc123
  WORKER_IMAGE=nexus.internal:8086/my-worker:abc123
```

The corresponding Compose file can use `${API_IMAGE}` and `${WORKER_IMAGE}`. Names ending in `_IMAGE` are checked against the selected environment's configured Nexus image prefix. The `APP_IMAGE` and `APP_HTTP_PORT` keys are reserved and cannot be overridden.

Do not put passwords, API keys or other secrets in `COMPOSE_ENV_OVERRIDES`. Use `APP_RUNTIME_ENV_FILE` for application runtime secrets.

## Secrets stored in the central GitLab project

Create these in **Settings → CI/CD → Variables**:

| Name | Type | Example scope | Description |
|---|---|---|---|
| `ANSIBLE_SSH_PRIVATE_KEY` | File | `*/development` | Development SSH private key |
| `ANSIBLE_SSH_PRIVATE_KEY` | File | `*/staging` | Staging SSH private key |
| `ANSIBLE_SSH_PRIVATE_KEY` | File | `*/production` | Production SSH private key |
| `SSH_KNOWN_HOSTS` | File | `*/development` | Verified development SSH host keys |
| `SSH_KNOWN_HOSTS` | File | `*/staging` | Verified staging SSH host keys |
| `SSH_KNOWN_HOSTS` | File | `*/production` | Verified production SSH host keys |
| `REGISTRY_USERNAME` | Variable | each environment | Nexus pull-only account |
| `REGISTRY_PASSWORD` | Variable | each environment | Nexus pull password/token |
| `APP_RUNTIME_ENV_FILE` | File | `app-name/environment` | Optional runtime environment file |

Use a different SSH private key per environment. One key per environment can be installed on all approved servers in that environment; a unique key per server is not normally necessary.

Environment-scoped variables are made available according to the GitLab environment declared by the job: `<APP_NAME>/<environment>`. Use the narrowest scope that matches your application naming convention. Protect production variables and protect the production environment.

## Nexus values stored in inventory

Each environment's `group_vars/all.yml` defines:

- `container_registry_host`: the Nexus Docker connector host and optional port, without a URL scheme;
- `container_registry_image_prefix`: the allowed beginning of image references, including the trailing slash.

For example, `nexus.internal:8086/team/` is a prefix. It must match the repository path used by the application's `APP_IMAGE` value.

Use a read-only Nexus account for deployments. Application build jobs should use a separate account with push permissions.
