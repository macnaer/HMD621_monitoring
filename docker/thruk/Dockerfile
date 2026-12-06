FROM ubuntu:24.04

ARG THRUK_VERSION=3.30
# The official Thruk packages for Ubuntu 24.04, pinned by version and
# checksum, see docs/adr/0002-thruk-livestatus.md.
ARG LIBTHRUK_SHA256=0bb90da752d83cae2e4b3b445c83c429d65780e4fd4841bca3c0a82ab8598fa4
ARG THRUK_BASE_SHA256=aba4d607b0ffbedddface095c0daef918bd6ef0955774a1e1e25704b6f963ecd
ARG THRUK_URL=https://download.thruk.org/pkg/v3.30/ubuntu24.04/amd64
# The gid of the nagios group of the Nagios image. The livestatus socket is
# created with mode 0660 and the group of the core process, so the web server
# needs the same gid as a supplementary group to read the socket.
ARG NAGIOS_GID=999

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      apache2 apache2-utils ca-certificates libapache2-mod-fcgid openssl wget \
 && rm -rf /var/lib/apt/lists/*

# The livestatus group takes the gid of the nagios group of the Nagios image,
# because the module creates the socket with mode 0660 and the group of the
# core process. The group is created before the Thruk packages are installed:
# their dependencies create system groups as well, and they would take the
# highest free system gid, which is the one this group needs.
RUN groupadd -g ${NAGIOS_GID} livestatus \
 && usermod -a -G livestatus www-data

RUN mkdir -p /tmp/thruk && cd /tmp/thruk \
 && wget -q "${THRUK_URL}/libthruk_3.26_ubuntu24.04_amd64.deb" \
 && echo "${LIBTHRUK_SHA256}  libthruk_3.26_ubuntu24.04_amd64.deb" | sha256sum -c - \
 && wget -q "${THRUK_URL}/thruk-base_3.30-1_ubuntu24.04_amd64.deb" \
 && echo "${THRUK_BASE_SHA256}  thruk-base_3.30-1_ubuntu24.04_amd64.deb" | sha256sum -c - \
 && apt-get update \
 && apt-get install -y --no-install-recommends \
      ./libthruk_3.26_ubuntu24.04_amd64.deb ./thruk-base_3.30-1_ubuntu24.04_amd64.deb \
 && rm -rf /tmp/thruk /var/lib/apt/lists/*

# The package postinst enables cookie based authentication and inserts the
# cookie auth include into the default vhosts, which exempts /thruk from the
# basic auth of the thruk conf. This setup uses basic auth instead: the
# include is removed from the vhost and the cookie auth conf is disabled.
RUN sed -i '/thruk_cookie_auth\.include/d' /etc/apache2/sites-available/default-ssl.conf \
 && a2disconf thruk_cookie_auth_vhost || true \
 && a2dissite 000-default \
 && a2enmod ssl fcgid rewrite \
 && a2ensite default-ssl \
 && echo "ServerName localhost" > /etc/apache2/conf-available/servername.conf \
 && a2enconf servername \
 && sed -i 's#/etc/ssl/certs/ssl-cert-snakeoil.pem#/certs/thruk.crt#; s#/etc/ssl/private/ssl-cert-snakeoil.key#/certs/thruk.key#' /etc/apache2/sites-available/default-ssl.conf

COPY thruk_local.conf /etc/thruk/thruk_local.conf
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
# COPY keeps the mode of the file from the build context, which depends on
# the umask of the checkout. The fcgid process of the web server runs as
# www-data and has to read the configuration, so the mode is set explicitly.
RUN chmod +x /usr/local/bin/entrypoint.sh \
 && chmod 644 /etc/thruk/thruk_local.conf

EXPOSE 443
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
