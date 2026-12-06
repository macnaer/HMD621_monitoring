# CI/CD

The `Jenkinsfile` in the repository root describes the pipeline. It runs on the
`remote-docker` agent, which is the monitoring host itself, so the image is
rebuilt in place.

The pipeline builds and validates. It never deploys: the production container
is never touched by Jenkins, and the deployment stays a manual step of
[server-setup.md](runbooks/server-setup.md).

## Pipeline stages

1. Checkout the repository on the agent.
2. Verify the agent: Docker and Docker Compose are installed, the secret file
   exists and holds the required keys, and curl is available for the Telegram
   notification.
3. Validate the Compose file with `docker compose config -q`. The quiet flag
   keeps the secret values out of the build log.
4. Build the image into the tag `hmd621/nagios-core:ci`. The production tag
   `hmd621/nagios-core:4.5.14` is not touched, so a manual deployment never
   picks up an image that was built by a pipeline run.
5. Validate the Nagios configuration in a throwaway container with
   `nagios -v`. The container is removed afterwards, the production container
   and its state are not affected.

Every branch is built and validated, there is no deployment stage and no
branch condition.

## The validate mode of the entrypoint

`docker compose run --rm --no-deps nagios validate` runs the entrypoint with
the argument `validate`. The mode writes the resource file with `$USER1$` and
`$USER5$`, then runs `nagios -v` and exits with its status code.

Apache and the core are not started, which matters because the service uses
host networking: a second Apache would fail to bind port 443 while the
production container is running.

The mode reads only the object configuration from `nagios/conf.d`, which the
pipeline mounts from the workspace. A broken object configuration therefore
fails the build before anything is deployed.

## Secrets during a pipeline run

The secret values never reach the workspace, the command line or the build log.
They stay in one file on the monitoring host, outside the Jenkins workspace, and
the pipeline only checks that the file exists. It never reads the values.

The file is the same one that the manual deployment uses, `docker/.env` in the
clone on the server. The path is set in the `Jenkinsfile`:

```groovy
NAGIOS_ENV_FILE = '/home/master/HMD621_monitoring/docker/.env'
```

Change it when the clone lives somewhere else, or point it at a dedicated file
outside the workspace. The file holds one `KEY=value` pair per line:

| Key | Content |
| --- | --- |
| `NAGIOS_ADMIN_USER` | the Nagios web interface user |
| `NAGIOS_ADMIN_PASSWORD` | the Nagios web interface password |
| `CERT_IP` | the IP address that the monitoring host has |
| `SNMP_RO_COMMUNITY` | the SNMPv2c read-only community of the router |

The `Verify agent` stage checks that the file exists and that it holds all four
keys. The check prints the names of the missing keys, never their values.

The Compose file reads the file from the path in `NAGIOS_ENV_FILE`:

```yaml
env_file: ${NAGIOS_ENV_FILE:-.env}
```

The only secrets in the Jenkins credential store are the Telegram token and the
chat id of the build notification, see
[Telegram build notifications](#telegram-build-notifications).

The secret file must be readable by the Jenkins user only:

```sh
chmod 600 /home/master/HMD621_monitoring/docker/.env
```

## Compose variables

| Variable | Default | Meaning |
| --- | --- | --- |
| `NAGIOS_ENV_FILE` | `.env` | Path of the secret file that Compose reads. The pipeline sets it to the file on the server |
| `NAGIOS_IMAGE` | `hmd621/nagios-core:4.5.14` | Image tag that the build and the run use. The pipeline sets it to `hmd621/nagios-core:ci` |

The project name is pinned in the Compose file (`name: hmd621_monitoring`), so
the container and the volume keep their names regardless of the directory the
Compose file is used from.

## Jenkins job configuration

- Job type: Pipeline, script from SCM.
- SCM: Git, `https://github.com/macnaer/HMD621_monitoring`, branch `master`.
- Trigger: poll the repository on a schedule, for example `*/15 * * * *`.
  The repository is public, so no credentials are needed.
- The job must be restricted to the `remote-docker` node. The agent user needs
  membership in the `docker` group and a Docker Compose v2 installation.
- The workspace root has to exist and be writable by the agent user, otherwise
  the checkout fails with `Failed to exec spawn helper`:

```sh
sudo mkdir -p /home/master/nagios/workspace
sudo chown -R master:master /home/master/nagios
```

The secret file is read by its path from the manual clone, not from the
workspace. The workspace holds no secrets, so the directory that keeps the
production `docker/.env` must not be used as the workspace.

The image is compiled from source in the build stage. The build uses the CPU
and the memory of the monitoring host, so schedule it outside the busy hours.

## Telegram build notifications

The pipeline reports its own build results to Telegram. The `post` block sends
a message after every build, for successful, failed and aborted runs alike.
The message contains the job name, the build number, the branch, the short
commit hash and the build result.

The bot token and the chat id come from the Jenkins credential store as two
Secret text credentials:

| Credential ID | Content |
| --- | --- |
| `TELEGRAM_TOKEN_MD621` | the Telegram bot token |
| `CHAT_ID_MD621` | the chat id that receives the messages |

The pipeline binds them to the variables `TELEGRAM_TOKEN_MD621` and
`TELEGRAM_CHAT_ID_MD621`.

The notification never influences the build result. A missing credential, a
wrong token or an unreachable Telegram API only adds a
`Telegram notification failed` warning to the build log.

The token is not passed as a command line argument. The request URL is written
to a temporary file with mode 0600 and handed to curl through `--config`; the
file is removed when the step ends, also when the request fails.

These notifications are about the build, not about the monitored devices. The
monitoring alerts to Telegram are a separate phase, see ADR 0001.

## Reproducing the pipeline on the server

The same checks can be run by hand, with the production secret file:

```bash
cd ~/HMD621_monitoring/docker
NAGIOS_ENV_FILE=.env NAGIOS_IMAGE=hmd621/nagios-core:ci \
  docker compose -p hmd621_monitoring config -q
NAGIOS_ENV_FILE=.env NAGIOS_IMAGE=hmd621/nagios-core:ci \
  docker compose -p hmd621_monitoring build
NAGIOS_ENV_FILE=.env NAGIOS_IMAGE=hmd621/nagios-core:ci \
  docker compose -p hmd621_monitoring run --rm --no-deps nagios validate
```

The validation prints the summary of `nagios -v`. It ends with
`Total Errors: 0` when the object configuration is correct.
