# Decision log

Recorded 2026-12-29, from planning sessions with the owner. Newest last.
"Original plan" = `plan-original.md`.

## D1 — One Coolify Docker Compose stack, from this repo

Kiwix, Recoll/recoll-webui, SearXNG (and the file interface) share one
Coolify "Docker Compose" resource so they share a Docker network
(SearXNG reaches `recoll-webui` by service name). Configs/secrets via
Coolify env vars; compose + non-secret config committed here. Split into
separate stacks only if independent deploy cadences are needed.

## D2 — Pin image versions

No floating `latest` in production. Pin `kiwix-serve`, `searxng`, and
FileBrowser Quantum to dated/version tags; record working versions.

## D3 — Recoll: build and pin a custom image

No official Recoll Docker image exists; third-party images are stale
(2016–2024). Build a Debian-based image (Recoll + `recoll-webui` from
framagit) and pin it in this repo. Rejected: running Recoll natively on
the host (outside Coolify, harder to reproduce).

## D4 — SearXNG must enable JSON explicitly

Default `settings.yml` is HTML-only. `search.formats` must include `json`
or the MCP gateway gets nothing. The built-in `recoll` engine is used
(`base_url` = internal `recoll-webui` service, `mount_prefix` = Recoll's
index root, `dl_prefix` = file-interface URL).

## D5 — Kiwix aggregation last, Kiwix stays direct

No built-in SearXNG Kiwix engine; `kiwix-serve` search is HTML/XML only
(no JSON). A custom SearXNG engine parsing RSS XML is possible but bespoke
(and multizim/mixed-language issues). Do it only after the Recoll path
works. Kiwix must be fully usable without SearXNG/MCP.

## D6 — Content on HDD, state on internal SSD

`/data/library/*` (ZIMs, documents, websites, maps, media, software) on
the external HDD. Configs, Recoll indexes, FileBrowser config, and any
databases on the internal SSD. Rationale: bind mounts resolve at
container start; an unmounted HDD must not corrupt indexes/DBs, and
Recoll indexes are rebuildable.

## D7 — HDD mount timing matters at start/restart only

If the HDD is unmounted when a container starts, Docker may create an
empty directory on the internal disk and the container will serve an
empty library while looking healthy. If it unmounts after start, reads
go stale/empty rather than crashing. Mitigations: `restart:
unless-stopped`, read-only mounts where possible, and guard Recoll
re-index with a `mountpoint` check. Stage 1 verifies mount ordering
relative to `docker.service`.

## D8 — Nextcloud rejected (overkill)

Nextcloud's built-in search is filename-only; real full-text needs
Elasticsearch + 3 apps — strictly more than Recoll. Also heavy
(~513 MB image + DB + app-store upgrades). The actual need was narrower:
an authenticated interface to upload/browse files without `scp`, reusing
the existing Authentik. A Nextcloud+Recoll hybrid was considered and
declined; if a friendly file UI is wanted later, revisit deliberately.

## D9 — File interface: FileBrowser Quantum, OIDC via Authentik

Use `gtstef/filebrowser` (maintained "Quantum" fork) — upstream
`filebrowser/filebrowser` was archived 2026-09-01 and has no OIDC.
Quantum: ~102 MB, no database, serves the raw bind mount read-write, so
uploads land in `/data/library/documents` and Recoll sees them. Auth via
Authentik OIDC provider (redirect URI
`https://files.<domain>/api/auth/oidc/callback`).

## D10 — Per-user logins, everyone sees all files

Per-person Authentik accounts (auditable); identity is metadata only —
all users get access to the whole document tree. No per-folder
permissions in v1. Grant `permissions.api` to OIDC users (required for
token minting, see D12).

## D11 — `dl_prefix` authenticated only; no anonymous links

SearXNG result links use the plain `https://files.<domain>` prefix; no
`?auth=` query strings, no public share hashes. Anonymous/share URLs
were rejected: the hash becomes a bearer secret in every result/log,
folder shares expose whole subtrees, and there is no per-user
attribution — for no functional gain once D12 exists.

## D12 — Agent access: Quantum API token held by the MCP gateway

Authentik tokens (OAuth2, device flow, app passwords) are real but
**not accepted by Quantum** — Quantum mints its own JWT after OIDC
login. The usable "browser prompt → key" flow is a **Quantum API
token**, minted once in the Quantum UI after OIDC login.

Design: the MCP gateway holds **one dedicated service-user Quantum API
token** server-side (Coolify env secret). The MacBook agent holds no
Quantum credential; it talks only MCP. `fetch` → gateway → Quantum
download API with `Authorization: Bearer <token>`. Token is revocable
and expirable; rotate by minting a new one. Direct curl is a documented
fallback (header form only), not the normal path.

## D13 — Coolify domains already configured

Coolify is already set up with a domain per webservice. One subdomain
per service (`wiki.`, `search.`, `files.`, …) to keep Authentik session
cookies and OIDC callbacks clean. No hand-written Traefik labels;
no host ports published.

## D14 — HDD: keep autofs, bind the parent with `rslave` (supersedes D7's mount-ordering approach)

Verified on the server 2026-12-29: HDD is a 2 TB Maxtor, ext4,
UUID `55bbb93e-d34d-494f-be3d-98c764867c30`, already 58% full
(736 GB free). It is mounted on demand by autofs at `/mnt/media`
(`/etc/auto.mnt`, timeout 60s) and is NOT in `fstab`. A persistent
`fstab` mount was rejected after the owner recalled boot-blocked
incidents when unplugging; `nofail` + a udev `SYSTEMD_WANTS`
auto-remount + container-restart recovery service was designed as
the fallback but not adopted.

Instead, containers bind-mount the **parent** `/mnt` (not
`/mnt/media`) with `bind-propagation: rslave`. `/mnt` is already
`shared` (it is the autofs master mount), so no `make-rshared` is
needed. Verified with a throwaway container: accessing a child path
(`/mnt/media/Films`) from inside triggered the host autofs mount,
the ext4 mount propagated into the container (`/proc/self/mounts`
inside showed `/dev/sda1 /mnt/media`), and after the 60s idle
timeout the mount expired on both host and container. Caveats:
bare `ls /mnt/media` may not trigger (child lookup needed); expiry
is an attempt — open handles / active scans keep it mounted;
container paths must be under `/mnt/media/...` (Quantum root is
`/mnt/media`, Kiwix/Recoll roots are subfolders under it).

## D15 — Backups deferred (owner decision, 2026-12-29)

No second backup target exists yet. Configs live in this repo +
Coolify env (source of truth); ZIMs are re-downloadable and the
Recoll index is rebuildable, so the at-risk data today is minimal
(only `zim/` exists on the HDD, and it is re-downloadable). Accept
the risk until a second drive / off-site target is available; do
not build backup automation before then. Revisit before collecting
irreplaceable documents.

## D16 — ZIM suite: comprehensive, en/pl/uk (owner decision, 2026-12-29)

29 files, ~128 GiB, researched live against
`lb.download.kiwix.org` (sizes HEAD-verified). Ukrainian code is
`uk`, not `ua`. Flagships: `wikipedia_en_all_nopic` (49.07 GiB),
`wikipedia_pl_all_maxi` (17.81 GiB), `wikipedia_uk_all_maxi`
(26.22 GiB) — all full-text; `mini` editions excluded (no full-text
index). Plus Wiktionary/Wikisource/Wikiquote/Wikibooks/Wikivoyage
in all three languages, medicine (en/uk), LibreTexts, PhET,
freeCodeCamp, Gutenberg PL, Poland map. No Wikidata ZIM exists.
Cut list if disk pressure: en Wiktionary first, then LibreTexts.
Download via `kiwix-zim-download.sh` (resumable, skips existing).

## D17 — One compose file per service, root `include:` (amends D1)

**Superseded by D18** — `include:` still deploys as one unit, so
the split below was kept but the root file removed in favour of
independent Coolify resources on a shared external network.

Owner decision 2026-12-29: services live in their own files
(`kiwix/docker-compose.yml`, `recoll/docker-compose.yml`, …) so
stages are independently reviewable. The root
`docker-compose.yml` `include:`s them and defines the shared
`library` network, so Coolify still has a single Compose resource
and a single deploy. Build contexts are relative to each service
file. Do not revert to one monolithic compose file.

## D18 — Separate Coolify resources, shared external `library` network (owner decision, 2026-12-29)

Each service is its own Coolify Docker Compose resource pointing at
its own `offline-library/<service>/docker-compose.yml`. All declare
`networks: [library]` plus a top-level

```yaml
networks:
  library:
    external: true
    name: library
```

The `library` network is created once on the host
(`docker network create --attachable --driver bridge library`) and
is unmanaged by Coolify — never declare it without `external: true`,
and never `docker network prune` it away. Coolify injects its own
per-resource UUID network for Traefik routing and joins the proxy
to `library` too, so domains work independently of inter-service
traffic. The root `include:` file was deleted. Migration from the
old single resource: create `library` first, deploy Kiwix as its
own resource (brief stop/deploy swap — fixed `container_name`
prevents co-running), then Recoll, then Quantum; delete the old
resource last and confirm `library` survives.

## D19 — Recoll indexes whole /mnt/media minus zim/ (owner decision, 2026-12-29)

`topdirs = /mnt/media` with `skippedPaths = /mnt/media/zim`
(full tree prune: no content, filename, or md5). Films/Renata are
searchable — accepted by owner. Also fixed pre-deploy bugs found
while verifying: `recoll.conf` used non-existent directives
(`stemming`, `ignore`, `datadir`) — now `indexstemminglanguages`,
`skippedNames`, `dbdir`; entrypoint called the GUI binary with
invented flags (`recoll -i/-U`) — now `recollindex [-k]`; added
`unrtf`, `libimage-exiftool-perl`, `python3-mutagen` handlers.

## D24 — Quantum OIDC: no redirect-URI override; https via forwarded headers (2026-12-29)

`gtstef/filebrowser:2.1.1-stable` has no `callbackUrl`/redirect override
(verified in `backend/pkg/settings/auth.go` + `backend/internal/web/oidc.go`).
`OidcRedirectURL` is built per-request from `X-Forwarded-Proto` /
`X-Forwarded-Host` when `http.trustProxyHeaders: true`, defaulting to
https when a forwarded host is present. `http.externalUrl` is NOT used
for OIDC. Fix is therefore proxy-side: Coolify/Traefik must send those
headers (its default) and Authentik must register exactly
`https://files.<domain>/api/auth/oidc/callback`. `trustedProxies` only
affects client-IP resolution, not scheme/host trust. Callback 500s are
not opaque: the handler returns JSON `{"status":500,"message":...}`
(e.g. `failed to exchange token: ...`) and logs it — template now sets
`server.logging` to debug so the reason is visible in `docker logs`.
`quantum/verify-oidc.sh <https-url>` checks the emitted `redirect_uri`
and probes the callback (bogus state must yield 400, not 500).

## D24 addendum — Cloudflare Tunnel means Traefik sees HTTP (2026-12-29)

Public access is Cloudflare proxy over Tunnel: TLS ends at Cloudflare,
the tunnel delivers plain HTTP to Traefik, so the Coolify domain is
http and Traefik forwards `X-Forwarded-Proto: http`. Quantum then
builds an `http://` OIDC redirect_uri and Authentik rejects it at token
exchange (500 `failed to exchange token`). No Quantum config can fix
the scheme. Fix: a `traefik.http.middlewares.quantum-force-https`
headers label in `quantum/docker-compose.yml` forcing
`X-Forwarded-Proto: https`. Coolify scans `traefik.http.middlewares.*`
labels from the compose file and attaches them to its generated
router (verified in Coolify `bootstrap/helpers/docker.php`). Only the
proto header needs forcing; `X-Forwarded-Host` is already correct.
Verify after redeploy with `quantum/verify-oidc.sh https://files.<domain>`.

## D25 — Recoll 1.34: RECOLL_DATADIR is the share dir, confdir must be writable (2026-12-29)

Verified by running the image locally (build + fresh container + real
search). Two independent bugs made Recoll look dead:

1. `RECOLL_DATADIR` was set to `/var/lib/recoll` (the index dir) in the
   Dockerfile `ENV` and the compose file. In recoll 1.34 that variable
   is the installed **share** dir: `rclconfig.RclConfig` requires
   `$RECOLL_DATADIR/examples/recoll.conf` and the C++ side fails the
   same way. Every webui request 500s with "Can't open
   default/system recoll.conf. Please set RECOLL_DATADIR". Fix: leave
   it **unset** (auto-detects `/usr/share/recoll`); the index dir is
   `dbdir` in `recoll.conf`. The entrypoint no longer references it
   (renamed `DATADIR` → `INDEXDIR`).
2. `/etc/recoll` was root-owned. `recollindex` writes support files
   (`mimeview`, `missing`, `ptrans`, `index.pid`) into the confdir on
   first run and fails with "No/bad mimeview" when it cannot. Fix:
   `chown -R 1000:1000 /etc/recoll` in the Dockerfile.

Also added `aspell` + `aspell-en` (wildcard pins) so
`indexstemminglanguages = english` actually stems instead of warning.

Local verification: HTTP 200 on `/` and `/results`, search for a
planted word returns the right file via a named volume. (Bind mounts
under macOS Docker Desktop return EIO to recoll's text handler —
virtio-fs artifact only; the Linux server's autofs parent-bind of a
real HDD is unaffected, same as Kiwix.)

## D26 — SearXNG: enable_http, general category, SEARXNG_SECRET, limiter needs Valkey (2026-12-29)

Verified against pinned `searxng/searxng:2027.1.1-d2cb973ba`
(index digest `sha256:2ed14698…`), with a live local end-to-end test
(recoll-webui + SearXNG + Valkey on a throwaway network: JSON search
returned a recoll hit rewritten to `https://files.REPLACE_ME/...`).

- **recoll engine needs `enable_http: true`**: `searx/engines/__init__.py`
  defaults every engine to `enable_http: False`, so curl restricts
  protocols to https and plain-HTTP `http://recoll:8080` dies with
  `InvalidSchema`. The per-engine key is honored via
  `update_engine_attributes` setattr.
- **`categories: [general, files]`**: anonymous/API queries without a
  `categories` param fall back to `['general']` only
  (`webadapter.get_selected_categories`); a `files`-only engine would
  never be queried by a default search.
- **`dl_prefix` semantics resolved** (`engines/recoll.py response()`):
  literal string replace of `"file://" + mount_prefix` → `dl_prefix` in
  each result URL. `mount_prefix` = Recoll's `topdirs` (`/mnt/media`);
  Quantum serves `/mnt/media` at its root, so links resolve.
- **`SEARXNG_SECRET` (not `SEARXNG_SECRET_KEY`)** overrides
  `server.secret_key` at load (`settings_defaults.py` SCHEMA); same
  pattern as `SEARXNG_BASE_URL` / `SEARXNG_VALKEY_URL`. Compose wires
  it from the Coolify Environment tab; `settings.yml` keeps a loud
  `REPLACE_ME` placeholder.
- **`limiter: true` is a silent no-op without Valkey** (`limiter.py`).
  Compose ships a pinned `valkey` service. JSON API is capped at
  4 req/hour/IP by `ip_limit` — monitoring should use `/healthz`/html
  or add the caller to `pass_ip`.
- Settings/limiter are bind-mounted read-only from the repo
  directory (`./settings.yml`, `./limiter.toml`) to
  `/etc/searxng/`; cache bind to SSD `state/searxng`.
