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
    --scriptpath=/ \
    --lang=en \
    --pass="$MW_ADMIN_PASSWORD" \
    "${MW_WIKI_NAME:-My Wiki}" \
    "${MW_ADMIN_USER:-Admin}"
fi

# 4. LocalSettings.php lives on the volume; symlink it into the docroot.
if [ ! -L /var/www/html/LocalSettings.php ]; then
  rm -f /var/www/html/LocalSettings.php
  ln -s /data/LocalSettings.php /var/www/html/LocalSettings.php
fi

# 5. Re-derive $wgServer from the live public domain on every boot.
if [ -n "$RAILWAY_PUBLIC_DOMAIN" ]; then
  sed -i "s|^\$wgServer = .*|\$wgServer = \"https://${RAILWAY_PUBLIC_DOMAIN}\";|" /data/LocalSettings.php
fi

exec apache2-foreground
