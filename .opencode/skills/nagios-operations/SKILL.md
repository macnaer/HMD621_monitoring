---
name: nagios-operations
description: Use when operating the Nagios Core Docker deployment for HMD621, including building the image, validating configuration with nagios -v, restarting, reading container logs, checking the web interface, changing the admin password, and troubleshooting startup problems. Covers the runbook procedures on the monitoring host.
---

# Nagios operations

The operator runs these commands on the server. The agent has no server access and asks for the output.

The stack has two containers: `hmd621-nagios` (the Nagios core, service `nagios`) and `hmd621-thruk` (the web interface, service `thruk`). The primary web interface is Thruk at `https://10.7.99.103:4433/thruk/`, the CGI of the core stays inside the Docker network.

## Preconditions

- Run commands from `~/HMD621_monitoring/docker`, where `docker-compose.yml` lives.
- The secret files in `docker/secrets/` exist with permissions 600, see `docker/secrets/README.md`.
- Update the repository with `git pull` before building.

## Procedures

| Task | Command |
|---|---|
| Build and start | `docker compose up -d --build` |
| Status | `docker compose ps` |
| Logs | `docker compose logs --tail=100 nagios` |
| Validate configuration | `docker compose exec nagios /usr/local/nagios/bin/nagios -v /usr/local/nagios/etc/nagios.cfg` |
| Validate without touching the running container | `docker compose run --rm --no-deps nagios validate` |
| Restart after a valid change | `docker compose restart nagios` |
| Change the admin password | Write the new value into `secrets/nagios_admin_password`, then run `docker compose up -d --force-recreate` |
| Regenerate the certificate | `rm -f certs/nagios.crt certs/nagios.key`, then `docker compose restart nagios` |

## Thruk web interface

ADR 0002 (`docs/adr/0002-thruk-livestatus.md`) defines the UI stack. It is implemented: the Thruk container serves `https://10.7.99.103:4433/thruk/` with basic auth, the CGI of the core stays inside the Docker network. Thruk reads the core through the Livestatus socket in the shared volume. Verification after a deployment: runbook sections 7 and 7a.

## Rules

- Validate with `nagios -v` before every restart. Do not restart after a failed validation.
- The container name is `hmd621-nagios`. Do not stop, remove, or change containers that this project does not own.
- Never print the values of the secret files or the SNMP community in the chat. To check that a file exists and is not empty, use a command such as `test -s secrets/snmp_community && echo present`.
- The Jenkins pipeline builds and validates, it never deploys. See the `ci-cd` skill.

## Troubleshooting

| Symptom | Likely cause | Check |
|---|---|---|
| Name conflict on start | Another container uses the same name | `sudo docker ps` |
| Entrypoint exits with "The secret file ... is missing" | A file in `docker/secrets/` is absent or empty | `ls -l secrets/` and `docker/secrets/README.md` |
| Container restart-loops, the log shows "Cannot open config file ... Permission denied" | The modes of the configuration files, the entrypoint normalizes them at every start | Check `docker compose logs nagios` for the step before the exit |
| Build fails in `configure` | Missing build dependency | The log line before the error |
| Web page shows PHP source | PHP is not installed in the image | Rebuild after the PHP change |
| Checks return UNKNOWN | SNMP blocked or wrong community | Runbook section 6a and the router ACL |
| Thruk shows the backend down | The livestatus socket is missing or not readable | `docker compose logs nagios \| grep -i livestatus` and runbook section 7a |

## Reporting

When asking for help, request the last 100 lines of `docker compose logs` and the output of the failing command. Remove secrets before sharing.
