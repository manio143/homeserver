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