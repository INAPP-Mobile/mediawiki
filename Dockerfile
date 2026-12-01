# MediaWiki 1.43.13 wrapper for Railway (one-click template).
#
# Upstream: wikimedia/mediawiki, GPL-2.0-or-later, 3k+ stars. The wiki
# software that runs Wikipedia — collaborative pages, revision history,
# file uploads, and a full API. The template ships a single service
# from this repo.
#
# Pin: manifest-list digest for the 1.43.13 tag (LTS; amd64 image
# sha256:893c8186bb0e6d37736c90ad2d9addebcfccbf5b31f813b6e65d7dffc239d092).
# Digest-only refs (no tag) — Railpack 0.43.0 fails to detect a
# Dockerfile whose FROM carries both a tag and a digest (proven
# 2026-11-05, TimeTagger).
#
# Why SQLite instead of a database companion:
# - The official image's own docs say SQLite "can be used to avoid a
#   second container and write to flat-files" — one service, one
#   volume, zero companion wiring. MediaWiki on SQLite is the
#   officially supported small-wiki shape.
# - The image ships a pre-created /var/www/data SQLite directory; the
#   wrapper points --dbpath at the Railway volume (/data) instead.
#
# Why a wrapper entrypoint instead of the web installer:
# - The web wizard needs a human to click through database setup. The
#   wrapper runs maintenance/install.php once at first boot with the
#   wiki name, admin account, and server URL from env, so a one-click
#   deploy lands on a working wiki (same silent-install shape as the
#   GLPI template's all-five GLPI_DB_* vars, proven 2026-11-03).
# - LocalSettings.php is written straight to the volume
#   (--confpath=/data) and copied into the docroot on every boot, so
#   redeploys never re-run the installer and never lose the secret
#   keys. (A symlink did not work: MediaWiki 1.43 reported
#   "LocalSettings.php not found" with a valid symlink in place.)
# - $wgServer is re-derived from the live RAILWAY_PUBLIC_DOMAIN on
#   every boot (Spliit/Grist lesson) — the first boot may run before
#   any domain attaches, and deriving every boot picks it up later.
#
# PORT: the image is php:8.3-apache, which listens on fixed port 80.
# Railway injects its own PORT, so the entrypoint rewrites Apache's
# Listen and VirtualHost lines to $PORT on every boot (same sed pair
# as the Yamtrack nginx remap, 2026-11-19).
#
# USER root: Railway mounts persistent volumes root-owned; Apache's
# workers run as www-data, so the entrypoint chowns /data to www-data
# before starting Apache (same shape as the Duplicati /data chmod fix,
# 2026-10-27). Uploads live under /data/images via a symlink from the
# docroot images/ dir, so they survive redeploys.
#
# Healthcheck is "/health" — a static extensionless file in the
# docroot (see Dockerfile). Railway's healthcheck does not follow
# redirects ("/" 301s to the Main Page) and its healthcheckPath
# validator rejects dots ("/index.php" is "Invalid input").
#
# No Docker HEALTHCHECK: rely on Railway's external healthcheckPath.
FROM mediawiki@sha256:893c8186bb0e6d37736c90ad2d9addebcfccbf5b31f813b6e65d7dffc239d092

USER root

# MediaWiki 1.43.13 (LTS) on php:8.3-apache. The php base image ships
# the sqlite3 extension the SQLite backend needs; nothing to install.
# curl is added for in-container debugging only.
RUN apt-get update && apt-get install -y --no-install-recommends curl \
    && rm -rf /var/lib/apt/lists/*

# Deploy-form defaults baked in (the form carries only the admin
# password, a generated secret — see template-vars.json). The wiki
# name and admin username are baked so the deploy form stays minimal;
# both can be changed after install ($wgSitename, Special:RenameUser).
ENV MW_WIKI_NAME="My Wiki" \
    MW_ADMIN_USER="Admin" \
    MW_ADMIN_PASSWORD="" \
    MW_DB_NAME="mediawiki"

# Healthcheck file: Railway's healthcheck does not follow redirects
# and its healthcheckPath validator rejects dots ("/index.php" is
# "Invalid input"), while MediaWiki's "/" 301-redirects to the Main
# Page — so no stock MediaWiki URL works as a healthcheck. This
# extensionless static file is served as-is with a 200 (the short-URL
# rewrite only fires when the file does not exist).
COPY health /var/www/html/health

COPY entrypoint.sh /railway-entrypoint.sh
RUN chmod +x /railway-entrypoint.sh

EXPOSE 8080

# ENTRYPOINT (not CMD): the upstream image's CMD is
# apache2-foreground. Our shell script remaps Apache to $PORT, runs
# the silent CLI install on first boot, then execs apache2-foreground
# so PID 1 stays Apache and signals propagate.
ENTRYPOINT ["/railway-entrypoint.sh"]

LABEL org.opencontainers.image.source="https://github.com/INAPP-Mobile/mediawiki"
# Healthcheck note: /health is a static file so Railway healthcheck gets a 200.
