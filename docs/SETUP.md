# Setup guide

Follow these steps once before using the central deployment project.

## 1. Create the central GitLab project

Create a separate GitLab project, for example:

```text
platform/ansible-deploy
```

Push this directory to its `main` branch. Protect `main` and require review for changes to inventories, deployment roles and the central `.gitlab-ci.yml`.

Your local workspace can keep `nextjs-app/` and `ansible-deploy/` as sibling directories. They remain separate Git repositories and separate GitLab projects.

## 2. Register the three GitLab Docker-executor runners

Register one runner in each environment and use these exact tags:

| Runner | Tag |
|---|---|
| Development runner | `ansible-development` |
| Staging runner | `ansible-staging` |
| Production runner | `ansible-production` |

The runners must be able to:

- pull `cytopia/ansible:2.17`;
- reach the GitLab API;
- reach the Nexus Docker registry;
- SSH only to the destination servers in their own environment;
- reach Alpine package repositories and Ansible Galaxy, or use internal mirrors.

The job container does not need `/var/run/docker.sock` mounted from the runner host and does not need privileged mode. Ansible uses SSH to reach the remote Docker host.

The requested image is the minimal Alpine-based `cytopia/ansible:2.17` image. It includes Ansible but not the SSH client, `curl` or `jq`; the job installs those packages with `apk`. The image publisher documents the base/tools variants and their included programs: https://github.com/cytopia/docker-ansible.

For a restricted network, mirror the image and packages/collection internally. Do not silently skip host-key checking or TLS verification to work around connectivity problems.

## 3. Edit the inventories

Replace the documentation IP addresses in:

```text
inventories/development/host_vars/dev-docker-01.yml
inventories/staging/host_vars/staging-docker-01.yml
inventories/production/host_vars/prod-docker-01.yml
```

Use real IP addresses or DNS names. Add more servers by adding aliases under the matching `hosts:` section and creating a `host_vars/<alias>.yml` file.

Example with two development servers:

```yaml
all:
  children:
    docker_hosts:
      hosts:
        dev-docker-01: {}
        dev-docker-02: {}
```

The application pipeline must pass an inventory alias such as `dev-docker-01`, not an arbitrary IP address.

## 4. Set the Nexus values

Edit each environment's `group_vars/all.yml`:

```yaml
container_registry_host: nexus.example.internal:8086
container_registry_image_prefix: nexus.example.internal:8086/
```

Replace both values with your actual Nexus Docker connector and the prefix of image references that your applications push. Keep the trailing slash on the image prefix. The registry hostname must not include `https://` in `container_registry_host`.

If development, staging and production use different Nexus endpoints or namespaces, set the corresponding values separately in each inventory.

## 5. Prepare the destination servers

All target hosts need:

- Docker Engine;
- Docker Compose CLI plugin v2.18.0 or later;
- Python 3;
- SSH access from that environment's runner;
- a valid CA chain for Nexus if Nexus uses a private certificate authority.

### Development and staging (rootful Docker)

Create the `ansible_deploy` account. The role uses `become: true` for the rootful Docker and Compose operations, so the account needs non-interactive sudo for those tasks. The deployment root is `/opt/apps`.

Prepare the directory on each target once:

```sh
sudo install -d -o ansible_deploy -g ansible_deploy -m 0750 /opt/apps
```

The account's sudo access is privileged. Treat it as a production-grade administrative identity even in development. Anyone able to control the rootful Docker daemon can generally obtain root-equivalent access to the host.

### Production (rootless Docker)

Install and configure rootless Docker for the `docker` account. The role connects to:

```text
unix:///run/user/<docker-user-UID>/docker.sock
```

The role obtains the UID from Ansible facts. Ensure the user-level Docker daemon is active when deployments run, and configure systemd lingering so it remains available after logout/reboot. The deployment root is `/home/docker/apps`.

Production tasks run as the `docker` SSH user with `become: false`.

## 6. Configure the central project's CI/CD variables

In the central Ansible project, open **Settings → CI/CD → Variables** and create these variables:

| Variable | Type | Recommended environment scope | Purpose |
|---|---|---|---|
| `ANSIBLE_SSH_PRIVATE_KEY` | File | `*/development` | Development SSH private key |
| `ANSIBLE_SSH_PRIVATE_KEY` | File | `*/staging` | Staging SSH private key |
| `ANSIBLE_SSH_PRIVATE_KEY` | File | `*/production` | Production SSH private key |
| `SSH_KNOWN_HOSTS` | File | `*/development` | Pre-verified development host keys |
| `SSH_KNOWN_HOSTS` | File | `*/staging` | Pre-verified staging host keys |
| `SSH_KNOWN_HOSTS` | File | `*/production` | Pre-verified production host keys |
| `REGISTRY_USERNAME` | Variable | each environment | Nexus read-only username |
| `REGISTRY_PASSWORD` | Variable | each environment | Nexus read-only password/token |
| `APP_RUNTIME_ENV_FILE` | File | e.g. `my-app/development` | Optional app-specific runtime secrets/configuration |

Use separate SSH identities in each environment. One environment key may be installed on several servers in that same environment. The public key belongs in the destination account's `authorized_keys`; the private key stays in GitLab.

Prepare `SSH_KNOWN_HOSTS` from independently verified server host keys. Do not fetch a key with `ssh-keyscan` at deployment time and trust it without verification.

Mark production secrets as protected, and restrict who can execute protected deployment jobs. Do not store secrets in the Git repository, pipeline inputs, inventory files, application Compose files or `COMPOSE_ENV_OVERRIDES`.

The deployment job declares a GitLab environment named `<APP_NAME>/<environment>`. This permits environment-scoped variables such as `my-app/development` or wildcard scopes such as `*/development`.

## 7. Configure the GitLab job-token allowlists

There are two separate cross-project permissions:

1. **Application triggers central Ansible.** In the central Ansible project, allow the application project (or a trusted application group) in the CI job-token allowlist.
2. **Central Ansible downloads the Compose file.** In each application project, allow the central Ansible project (or a trusted deployment group) in that application's CI job-token allowlist.

The user who starts the upstream pipeline must also have permission to access the downstream project. Use the narrowest allowlists possible.

## 8. Add the application trigger jobs

Copy the relevant jobs from `examples/application-deployment-jobs.yml` into the application's `.gitlab-ci.yml`. Update:

- the central project path and branch;
- the application name;
- the Nexus image reference;
- the Compose file path;
- the target host alias;
- the published host port.

Keep your existing build, tests, security scans and reporting jobs in the application pipeline. The bridge job should run only after the image has been pushed successfully.

## 9. Test in order

1. Start with development and one test application.
2. Confirm that only `deploy-development` runs on `ansible-development`.
3. Confirm that the host uses rootful Docker and the expected `/var/run/docker.sock` endpoint.
4. Confirm that the deployed container is healthy and reachable.
5. Repeat in staging.
6. Enable production only after the first two environments work. Protect the production GitLab environment and test the manual gate.
