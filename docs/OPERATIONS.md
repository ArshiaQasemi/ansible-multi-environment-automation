# Operating the deployment project

## Run a deployment from an application pipeline

The normal path is an upstream application pipeline that passes the `environment` input and the release metadata variables. See `examples/application-deployment-jobs.yml`.

## Run a deployment manually

You can select an environment using **Build → Pipelines → Run pipeline**. The central project accepts the `environment` input. You must also provide the non-secret pipeline variables required by the deployment job:

```text
APP_NAME
TARGET_HOST
SOURCE_PROJECT_ID
SOURCE_COMMIT
COMPOSE_PATH
APP_IMAGE
APP_HTTP_PORT
```

The central project still applies the fixed runner tag and selected inventory. The production job remains manual and should be protected with GitLab environment permissions.

## Useful local commands

Install the pinned collection:

```sh
ansible-galaxy collection install -r requirements.yml -p ./collections
```

List development hosts:

```sh
ansible-inventory -i inventories/development/hosts.yml --graph
```

Inspect merged variables for a host:

```sh
ansible-inventory -i inventories/development/hosts.yml --host dev-docker-01
```

Syntax-check the playbook:

```sh
ansible-playbook -i inventories/development/hosts.yml playbooks/deploy.yml --syntax-check
```

Check SSH connectivity (after installing the collection is not required for this command):

```sh
ansible -i inventories/development/hosts.yml dev-docker-01 -m ansible.builtin.ping
```

## Deployment behavior

- Every application has its own directory under the environment's `deployment_root`.
- The Compose project name is the `APP_NAME` value.
- `pull: always` means the target pulls the referenced image on each deployment.
- `recreate: auto` recreates containers when the Compose configuration or image changes.
- `remove_orphans: true` removes old containers belonging to the same Compose project when services are removed from the Compose file.
- The role removes the temporary Docker credential directory after deployment.

Do not reuse an application name for unrelated projects on the same host. Do not run `docker compose down --volumes` as a routine deployment step; named data volumes can contain persistent application data.

## Rollback

The simplest rollback is to trigger the same application deployment pipeline with the previous immutable image tag and the corresponding application Compose commit. Do not reuse mutable `latest` tags for production releases.

## Troubleshooting

| Symptom | Check |
|---|---|
| Runner cannot connect | Runner network route, firewall, SSH port and `ansible_host` |
| Host key verification fails | `SSH_KNOWN_HOSTS` contents and exact host/IP match |
| Permission denied | Correct environment key, SSH user and `authorized_keys` permissions |
| `sudo` fails in dev/staging | Non-interactive sudo policy for `ansible_deploy` |
| Docker socket permission denied | Rootful sudo configuration or rootless socket ownership/service |
| Compose plugin missing | `docker compose version` on the destination host |
| Nexus pull denied | Registry URL, read-only account, image prefix and registry CA |
| Compose config fails | Compose file variables, `.env`, `.runtime.env`, file paths and YAML |
| Target host not found | `TARGET_HOST` alias must exist in the selected inventory |
