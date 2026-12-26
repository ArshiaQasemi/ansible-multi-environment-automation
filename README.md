# Central Ansible deployment project

This repository is the **central deployment controller** for Docker Compose applications. It is intentionally separate from application source repositories.

Application repositories build and push immutable images to Nexus, then trigger this project with release metadata. This project retrieves the application's Compose file from the exact application commit and deploys it to the selected host using Ansible and `community.docker.docker_compose_v2`.

## Your local folder layout

Keep this folder next to your Next.js repository in your local workspace:

```text
workspace/
├── nextjs-app/       # Your existing Next.js application repository
└── ansible-deploy/   # This central Ansible project
```

In GitLab, create a **separate project** for this folder, for example `platform/ansible-deploy`. Do not copy the Ansible directory into the Next.js app repository. Keeping it separate lets you reuse the same deployment controller for Next.js, React, Java, PHP and other applications.

## Environment design

| Environment | Docker daemon | SSH deployment user | Ansible Docker privilege | GitLab Runner tag |
|---|---|---|---|---|
| Development | Rootful | `ansible_deploy` | `become: true` for Docker tasks | `ansible-development` |
| Staging | Rootful | `ansible_deploy` | `become: true` for Docker tasks | `ansible-staging` |
| Production | Rootless | `docker` | `become: false` | `ansible-production` |

Each runner must be located in, or have tightly controlled network access to, its own environment. The Docker executor only runs the Ansible job container; the Ansible process connects to the destination server over SSH. The Ansible job does **not** need the runner host's Docker socket or privileged mode.

## Repository structure

```text
ansible-deploy/
├── .gitlab-ci.yml
├── .gitignore
├── ansible.cfg
├── requirements.yml
├── README.md
├── inventories/
│   ├── development/
│   │   ├── hosts.yml
│   │   ├── group_vars/all.yml
│   │   └── host_vars/dev-docker-01.yml
│   ├── staging/
│   │   ├── hosts.yml
│   │   ├── group_vars/all.yml
│   │   └── host_vars/staging-docker-01.yml
│   └── production/
│       ├── hosts.yml
│       ├── group_vars/all.yml
│       └── host_vars/prod-docker-01.yml
├── playbooks/deploy.yml
├── roles/docker_compose_deploy/
│   ├── defaults/main.yml
│   └── tasks/main.yml
├── docs/
│   ├── SETUP.md
│   ├── VARIABLES.md
│   ├── SSH-AND-DOCKER.md
│   └── OPERATIONS.md
└── examples/
    ├── application-deployment-jobs.yml
    └── nextjs-compose.yaml
```

## How a deployment works

1. The application pipeline builds an image and pushes it to Nexus. Use an immutable tag, preferably the full commit SHA.
2. The application pipeline triggers this project and passes `environment` as a GitLab pipeline input. It forwards the app name, image, source project ID, source commit, Compose path, target inventory alias and host port as ordinary pipeline variables.
3. GitLab selects exactly one deployment job. Each job has a fixed runner tag and environment inventory.
4. The central pipeline verifies the requested host exists in that inventory and checks the image against the allowed Nexus image prefix.
5. The central pipeline downloads the Compose file from the exact application commit using `CI_JOB_TOKEN`.
6. Ansible copies the Compose file and generated environment files to the destination host, verifies Docker and Compose, logs in to Nexus, and deploys with Docker Compose.
7. The Compose module waits for services to become healthy when the Compose file defines health checks.

No application-specific Python deployment script is required. Applications own their Compose file; this project owns the deployment process.

## First-time setup

Read `docs/SETUP.md` in order. At minimum, you must:

1. Create a GitLab project such as `platform/ansible-deploy` and push this repository to its `main` branch.
2. Register the three Docker-executor runners with the exact tags shown above.
3. Replace all `192.0.2.x` documentation addresses with your real server addresses.
4. Replace the example Nexus hostname and image prefix in all three inventories.
5. Prepare Docker, Compose, Python 3 and SSH accounts on destination servers.
6. Configure SSH private keys, pre-verified `known_hosts`, and read-only Nexus credentials as CI/CD variables in the central project.
7. Configure the GitLab job-token allowlists in both directions.
8. Add the trigger jobs from `examples/application-deployment-jobs.yml` to your Next.js application's pipeline.

## Inputs and variables

The central project uses one validated pipeline input:

- `environment`: `development`, `staging`, or `production`.

The release details are forwarded as variables because they change on every application commit. Secrets are **not** pipeline inputs; they stay in GitLab CI/CD variables. Read `docs/VARIABLES.md`.

## Important operational notes

- The example inventory addresses and Nexus endpoint are placeholders. Deployment will not work until they are replaced.
- `community.docker.docker_compose_v2` needs Docker CLI and the Compose plugin v2.18.0 or later on the destination host. It does not use the Docker SDK for Python. See the [official module documentation](https://docs.ansible.com/projects/ansible/latest/collections/community/docker/docker_compose_v2_module.html).
- Development and staging rootful Docker access is highly privileged. The dedicated deployment account's sudo access and SSH key must be protected.
- The production rootless Docker daemon must be running for the `docker` account. Enable user lingering so the user service can remain available after logout/reboot.
- The project uses `remove_orphans: true` for the individual Compose project. Do not reuse the same `APP_NAME` for unrelated stacks on the same host.
- A single-replica Compose update is not automatically zero-downtime. Use a load balancer and multiple replicas or a separate rollout strategy if zero-downtime deployments are required.

## Local checks

From this directory, after installing Ansible 2.17 and the required collection:

```sh
ansible-galaxy collection install -r requirements.yml -p ./collections
ansible-inventory -i inventories/development/hosts.yml --graph
ansible-playbook -i inventories/development/hosts.yml playbooks/deploy.yml --syntax-check
```

These checks validate Ansible configuration and syntax. A live deployment still requires real inventory addresses, working SSH, prepared Docker hosts, Nexus credentials and a Compose file from an application repository.
