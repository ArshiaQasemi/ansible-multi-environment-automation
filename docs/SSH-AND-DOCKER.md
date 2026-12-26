# SSH and Docker security

## SSH client key and SSH host key are different

- `ANSIBLE_SSH_PRIVATE_KEY` identifies the Ansible deployment client. Its public key belongs in the destination user's `authorized_keys`.
- The destination server's SSH host key identifies the server. Its verified public host key belongs in `SSH_KNOWN_HOSTS`.

Use a different client key for development, staging and production. A key may be trusted by several servers in one environment if they share the same deployment identity. Never reuse the production private key in development or staging.

## Rootful Docker in development and staging

The inventory uses:

- SSH user: `ansible_deploy`;
- Docker socket: `/var/run/docker.sock`;
- `docker_become: true` for Docker operations;
- deployment root: `/opt/apps`.

The account must be able to use non-interactive sudo for tasks that access the rootful daemon. This is highly privileged. Membership in the `docker` group is also effectively root-equivalent, so do not treat it as an unprivileged alternative.

## Rootless Docker in production

The inventory uses:

- SSH user: `docker`;
- `docker_become: false`;
- deployment root: `/home/docker/apps`.

The role obtains the UID from Ansible facts and connects to `/run/user/<uid>/docker.sock`. The rootless user daemon must be running during deployment. Configure user lingering so the daemon remains available after logout/reboot.

## Docker Compose requirements

The destination server must have:

- Docker CLI;
- Docker Compose CLI plugin v2.18.0 or later;
- Python 3 for Ansible modules;
- a trusted TLS certificate chain for the registry.

`community.docker.docker_compose_v2` uses the Docker CLI Compose plugin. It does not use the Docker SDK for Python. The Ansible controller installs the collection from `requirements.yml`; the Docker CLI and Compose plugin are installed on the destination server.

## Runner boundaries

The Ansible job container runs inside the environment's Docker-executor runner. It uses SSH to administer destination hosts. Do not mount the runner host's Docker socket into the Ansible job, and do not enable privileged mode for the Ansible runners.

The central pipeline uses fixed tags. Do not let an application pipeline pass a runner tag or arbitrary inventory path. Network ACLs should also prevent the development runner from reaching production hosts.
