# MediaWiki

[![Deploy on Railway](https://railway.app/button.svg)](https://railway.com/deploy/mediawiki-2?utm_campaign=mediawiki)

![MediaWiki main page](assets/mediawiki-main-page.png)

Screenshot: the MediaWiki main page (Vector skin) — upstream screenshot (mediawiki.org, 2021), showing the wiki front page that ships with this template.

MediaWiki is the open-source wiki software that runs Wikipedia — collaborative pages with full revision history, file uploads, categories, and a complete API. This template ships MediaWiki 1.43.13 (LTS, GPL-2.0-or-later) pinned by digest as a single service with its database built in (SQLite on a persistent volume — no separate database service), so the deploy form has one field: the admin password.

## Source Repository

[https://github.com/INAPP-Mobile/mediawiki](https://github.com/INAPP-Mobile/mediawiki)

## Deploy and Host

One click deploys a single MediaWiki service with a persistent volume at `/data` (database, uploads, and settings survive redeploys). The first boot runs a silent CLI install — wiki name, admin account, and server URL are set automatically — so the deploy lands on a working wiki with no wizard to click through. Railway's injected `PORT` is honored on every boot, and the public URL is derived from the live domain.

What gets deployed:

- **mediawiki** — MediaWiki 1.43.13 (PHP 8.3 + Apache) with SQLite on volume `/data`
- **Admin account** — username `Admin` with the password from the deploy form; log in at Special:UserLogin

Log in as `Admin`, edit the Main Page, and create your first article. Uploads, page history, and settings all persist on the volume.

## Why Deploy

- **Zero-fuss start:** no database service, no install wizard — the first boot installs itself and the admin account is ready.
- **The real wiki:** the same software as Wikipedia — pages, revisions, talk pages, categories, templates, file uploads, and the action API.
- **Always-on by design:** the wiki runs continuously, so your team always has a live knowledge base.
- **Private by default:** pages and uploads stay on infrastructure you control.

## Common Use Cases

- Run a team knowledge base or internal docs wiki with full revision history.
- Replace a shared docs folder with a wiki anyone on the team can edit and link.
- Keep a personal notebook wiki with categories, templates, and file uploads.
- Host a public community wiki with account creation open to readers.

## Configuration

| Variable | Default | What it does |
|---|---|---|
| `MW_ADMIN_PASSWORD` | _(generated, required)_ | Password for the `Admin` account created at first boot. Log in at Special:UserLogin. |
| `MW_WIKI_NAME` | `My Wiki` (baked) | Name of the wiki ($wgSitename). Change it later in LocalSettings.php on the volume. |
| `MW_ADMIN_USER` | `Admin` (baked) | Username of the admin account created at first boot. |
| `MW_DB_NAME` | `mediawiki` (baked) | SQLite database file name, stored as `/data/mediawiki.sqlite`. |
| `PORT` | _(injected by Railway)_ | Apache is remapped to the injected port on every boot. |
| `RAILWAY_PUBLIC_DOMAIN` | _(derived at boot)_ | The public domain; $wgServer is re-derived from it on every boot. |

Baked internals: `MW_WIKI_NAME=My Wiki`, `MW_ADMIN_USER=Admin`, `MW_DB_NAME=mediawiki`; SQLite at `/data`, uploads at `/data/images` (symlinked from the docroot), LocalSettings.php on the volume at `/data/LocalSettings.php`.

### Deployment Dependencies

- Plan: Hobby; one service.
- Runtime: MediaWiki 1.43.13 (PHP 8.3 + Apache) with SQLite.
- Port: Railway's injected `PORT`, honored on every boot (default 8080).
- Persistence: one Railway volume at `/data`.
- Healthcheck: `/health` (static file in the docroot, unauthenticated 200 when Apache is up; first boot takes a minute while the silent install runs).
