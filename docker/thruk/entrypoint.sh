#!/bin/sh
set -eu

# The secrets reach the container as read-only files in /run/secrets, see
# docker/secrets/README.md. A command substitution strips the trailing
# newline, an empty file is caught below.

: "${NAGIOS_ADMIN_USER:?NAGIOS_ADMIN_USER must be set in the Compose environment}"
: "${CERT_IP:?CERT_IP must be set in the Compose environment}"

if [ ! -f /run/secrets/nagios_admin_password ]; then
  echo "The secret file /run/secrets/nagios_admin_password is missing" >&2
  exit 1
fi
NAGIOS_ADMIN_PASSWORD="$(cat /run/secrets/nagios_admin_password)"
: "${NAGIOS_ADMIN_PASSWORD:?NAGIOS_ADMIN_PASSWORD must not be empty}"

# Apache authenticates the user with basic auth, Thruk trusts REMOTE_USER.
# The htpasswd file of the web server is therefore the user database of
# Thruk, the same user and password as the CGI of the core.
HTPASSWD_FILE=/etc/thruk/htpasswd
htpasswd -B -b -c "$HTPASSWD_FILE" "$NAGIOS_ADMIN_USER" "$NAGIOS_ADMIN_PASSWORD"
chown root:www-data "$HTPASSWD_FILE"
chmod 640 "$HTPASSWD_FILE"

if [ ! -f /certs/thruk.crt ] || [ ! -f /certs/thruk.key ]; then
  echo "Generating self-signed certificate for ${CERT_IP}"
  openssl req -x509 -nodes -newkey rsa:2048 -days 825 \
    -keyout /certs/thruk.key -out /certs/thruk.crt \
    -subj "/CN=${CERT_IP}" -addext "subjectAltName=IP:${CERT_IP}"
  chmod 600 /certs/thruk.key
fi

# Thruk writes its caches and its logs as www-data.
chown -R www-data:www-data /var/lib/thruk /var/cache/thruk /var/log/thruk

/usr/sbin/apache2ctl configtest

exec /usr/sbin/apache2ctl -D FOREGROUND
