---
name: ci-cd
description: Use when changing the Jenkins pipeline of the HMD621 monitoring repository, including the Jenkinsfile, the pipeline stages, the Jenkins credentials, the temporary secret file, the Compose variables NAGIOS_ENV_FILE and NAGIOS_IMAGE, and the manual reproduction of the CI checks. Covers the build and validation pipeline of the monitoring host.
---

# CI/CD

The `Jenkinsfile` in the repository root describes the pipeline. It runs on the
`remote-docker` agent, which is the monitoring host `10.7.99.103` itself.

The pipeline builds and validates. It never deploys and never touches the
production container. The deployment stays a manual step of
`docs/runbooks/server-setup.md`.

Details are in `docs/ci-cd.md`.

## Stages

| Stage | Action |
|---|---|
| Checkout | `skipDefaultCheckout()` plus `checkout scm`, the branch lands in `env.GIT_BRANCH` |
| Verify agent | `docker version`, `docker compose version`, the secret file exists and holds the required keys, curl for the notification |
| Validate configuration | `docker compose config -q`, quiet, so no value reaches the log |
| Build image | `docker compose build` into the tag `hmd621/nagios-core:ci` |
| Validate the Nagios configuration | `docker compose run --rm --no-deps nagios validate`, that is `nagios -v` |

The `post` block sends the Telegram notification. The notification never
influences the build result.

## Rules

- The pipeline must never deploy. A stage that recreates the production
  container belongs in a runbook, not in the Jenkinsfile.
- The secret file lives on the server, outside the Jenkins workspace. The
  pipeline only checks that it exists and that it holds the required keys, it
  never reads the values. Never write a secret value into the Jenkinsfile, the
  Compose file or a file in the workspace.
- The path of the secret file is set in the `Jenkinsfile` as
  `NAGIOS_ENV_FILE`. It is the same file that the manual deployment uses.
- The pipeline builds into `hmd621/nagios-core:ci`. The production tag
  `hmd621/nagios-core:4.5.14` must stay untouched, otherwise a manual
  deployment without `--build` picks up an image that was built by a pipeline
  run.
- The validation runs in a throwaway container. The service uses host
  networking, so the validation must not start Apache. The mode `validate` of
  the entrypoint writes the resource file and runs `nagios -v` only.
- `docker compose config` without `-q` prints the secret values. Always use
  `-q`.

## Jenkins credentials

| Credential ID | Content |
|---|---|
| `TELEGRAM_TOKEN_MD621` | the Telegram bot token for build notifications |
| `CHAT_ID_MD621` | the chat id for build notifications |

The credential id and the variable of the pipeline are not always the same. The
chat id credential is bound to the variable `TELEGRAM_CHAT_ID_MD621`. The
values of the Nagios secrets are not in the credential store, they live in the
secret file on the server.

## Verification

Before opening a pull request, run the pipeline steps by hand on the
monitoring host, see `docs/ci-cd.md`:

```bash
cd ~/HMD621_monitoring/docker
NAGIOS_ENV_FILE=.env NAGIOS_IMAGE=hmd621/nagios-core:ci docker compose -p hmd621_monitoring config -q
NAGIOS_ENV_FILE=.env NAGIOS_IMAGE=hmd621/nagios-core:ci docker compose -p hmd621_monitoring build
NAGIOS_ENV_FILE=.env NAGIOS_IMAGE=hmd621/nagios-core:ci docker compose -p hmd621_monitoring run --rm --no-deps nagios validate
```

The validation ends with `Total Errors: 0`.
