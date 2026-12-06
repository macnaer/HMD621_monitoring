---
name: nagios-operations
description: Use when operating the Nagios Core Docker deployment for HMD621, including building the image, validating configuration with nagios -v, restarting, reading container logs, checking the web interface, changing the admin password, and troubleshooting startup problems. Covers the runbook procedures on the monitoring host.
---

# Nagios operations

The operator runs these commands on the server. The agent has no server access and asks for the output.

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

## Planned: Thruk web UI

ADR 0002 (`docs/adr/0002-thruk-livestatus.md`) decides the UI stack: a separate Thruk container on `0.0.0.0:443`, Nagios CGI moved to `127.0.0.1:8080`, Livestatus socket in a shared volume at `/run/livestatus`. Until it is implemented, the current CGI interface on port 443 keeps working as described above. Do not change ports or add containers for Thruk without following that ADR.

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
| Build fails in `configure` | Missing build dependency | The log line before the error |
| Web page shows PHP source | PHP is not installed in the image | Rebuild after the PHP change |
| Checks return UNKNOWN | SNMP blocked or wrong community | Runbook section 6a and the router ACL |

## Reporting

When asking for help, request the last 100 lines of `docker compose logs` and the output of the failing command. Remove secrets before sharing.
