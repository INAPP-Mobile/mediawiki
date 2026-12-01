#!/bin/bash
# Railway entrypoint for MediaWiki: remap Apache to Railway's PORT,
# run the silent CLI install on first boot, then start Apache.
#
# - PORT: php:8.3-apache listens on fixed port 80; Railway injects
#   PORT, so rewrite Listen + VirtualHost every boot (Yamtrack sed
#   pair, 2026-11-19).
# - First boot: maintenance/install.php creates the SQLite database at
#   /data/<dbname>.sqlite and writes LocalSettings.php straight to the
#   volume (--confpath=/data), so a redeploy never re-installs. The
#   wiki name, admin user, and admin password come from env; the
#   password is the one generated deploy-form field (${{secret(16)}}).
# - $wgServer is re-derived from the live RAILWAY_PUBLIC_DOMAIN on
#   every boot (Spliit/Grist lesson): the first boot may run before a
#   domain attaches, and the sed below picks it up on the next boot.
# - $wgScriptPath is forced to "" (root install) on every boot: the
#   first e2e install passed --scriptpath=/, which writes
#   $wgScriptPath = "/" and makes $wgScript "//index.php" — a
#   protocol-relative URL that breaks every internal link (found
#   2026-12-01, before any publish).
# - Apache MPM: the php:8.3-apache base disables mpm_event at build
#   time, but the first e2e boot died with AH00534 "More than one MPM
#   loaded" — so the entrypoint now logs the enabled MPMs and
#   force-disables event/worker + enables prefork (mod_php requires
#   prefork) before starting Apache.
# - Uploads live on the volume: the docroot images/ dir is replaced
#   with a symlink to /data/images (contents, if any, are moved
#   first), so uploads survive redeploys.
# - /data is chowned to www-data: Apache starts as root but its
#   workers run as www-data, and Railway mounts the volume root-owned
#   (Duplicati lesson, 2026-10-27).
set -e

PORT="${PORT:-8080}"

# 1. Apache listens on Railway's PORT.
sed -i "s/^Listen 80$/Listen ${PORT}/" /etc/apache2/ports.conf
sed -i "s|<VirtualHost \*:80>|<VirtualHost *:${PORT}>|" /etc/apache2/sites-enabled/000-default.conf

# 2. Volume layout (idempotent on every boot).
mkdir -p /data /data/images
chown -R www-data:www-data /data
if [ ! -L /var/www/html/images ]; then
  cp -a /var/www/html/images/. /data/images/ 2>/dev/null || true
  rm -rf /var/www/html/images
  ln -s /data/images /var/www/html/images
fi

# 3. Silent install on first boot only.
if [ ! -f /data/LocalSettings.php ]; then
  if [ -z "$MW_ADMIN_PASSWORD" ]; then
    echo "MW_ADMIN_PASSWORD is not set; refusing to install with an empty admin password." >&2
    exit 1
  fi
  SERVER="https://${RAILWAY_PUBLIC_DOMAIN:-localhost}"
  cd /var/www/html
  php maintenance/install.php \
    --dbtype=sqlite \
    --dbpath=/data \
    --dbname="${MW_DB_NAME:-mediawiki}" \
    --confpath=/data \
    --server="$SERVER" \
    --scriptpath= \
    --lang=en \
    --pass="$MW_ADMIN_PASSWORD" \
    "${MW_WIKI_NAME:-My Wiki}" \
    "${MW_ADMIN_USER:-Admin}"
  # The installer runs as root and creates the SQLite files root-owned;
  # Apache's www-data workers need write access to the DB + its
  # journal files, or every request dies with DBConnectionError
  # (found 2026-12-01 on the template-source install — the e2e service
  # only worked because a later boot's chown had fixed it).
  chown -R www-data:www-data /data
fi

# 4. (LocalSettings.php is copied into the docroot in step 5b, after
#    the $wgServer/$wgScriptPath seds — the copy must follow the edits.)
echo "Volume contents: $(ls /data/ 2>&1 | tr '\n' ' ')"
runuser -u www-data -- php -r 'var_dump(is_readable("/data/LocalSettings.php"));' 2>&1 || true

# 5. Re-derive $wgServer from the live public domain on every boot,
#    and force $wgScriptPath to "" (root install — heals the first
#    e2e install, which wrote "/").
if [ -n "$RAILWAY_PUBLIC_DOMAIN" ]; then
  sed -i "s|^\$wgServer = .*|\$wgServer = \"https://${RAILWAY_PUBLIC_DOMAIN}\";|" /data/LocalSettings.php
fi
sed -i 's|^\$wgScriptPath = .*|$wgScriptPath = "";|' /data/LocalSettings.php

# 5b. Copy the volume's LocalSettings.php into the docroot on every
#     boot. A symlink to /data/LocalSettings.php did NOT work —
#     MediaWiki 1.43 still reported "LocalSettings.php not found" with
#     a valid symlink in place (2026-12-01); a real file in the docroot
#     is the robust shape. /data stays the source of truth.
rm -f /var/www/html/LocalSettings.php
cp /data/LocalSettings.php /var/www/html/LocalSettings.php
chown www-data:www-data /var/www/html/LocalSettings.php
echo "LocalSettings state: $(ls -la /data/LocalSettings.php /var/www/html/LocalSettings.php 2>&1 | tr '\n' ';')"
runuser -u www-data -- php -r 'var_dump(is_readable("/var/www/html/LocalSettings.php"));' 2>&1 || true

# 6. Apache MPM: log what is enabled, force prefork only (mod_php
#    requires it), and verify the config before starting.
echo "Enabled MPMs: $(ls /etc/apache2/mods-enabled/ | grep -o 'mpm_[a-z]*' | tr '\n' ' ')"
a2dismod mpm_event mpm_worker 2>/dev/null || true
a2enmod mpm_prefork 2>/dev/null || true
apache2ctl configtest || true

exec apache2-foreground
