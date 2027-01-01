# Research notes

Evidence from subagent research, **2026-12-29**. Re-verify image pins
and endpoints before deploying; versions move.

## Images

| Component | Finding |
|---|---|
| Kiwix | Official GHCR image (built from `kiwix/kiwix-tools`): pin `:4.0.0` (verified 2026-12-29, digest `sha256:7fb50a2b…`). Compose: `command: ['/mnt/media/zim']` (directory scan once at startup, no glob), bind `/mnt:/mnt:ro,rslave`, `expose: 8080`. |
| SearXNG | Official `searxng/searxng`, rebuilt daily; date+sha tags exist — pin those. |
| Recoll | **No official image.** Upstream `recoll-webui` (framagit `medoc92/recollwebui`) ships as Python code only. Third-party images stale (2016–2024). Build Debian image: `apt install recoll python3-recoll python3-waitress`, run `webui-standalone.py`. |
| FileBrowser Quantum | `gtstef/filebrowser` (fork by gtsteffaniak), ~102 MB, active. Upstream `filebrowser/filebrowser` **archived 2026-09-01**, no OIDC. Quantum has OIDC + API tokens. |
| Nextcloud | `nextcloud:35.0.4-apache` exists (~517 MB). Rejected — see D8. |

## SearXNG recoll engine

Built-in engine, calls recoll-webui:

```text
GET {base_url}/json?query=&page=&after=&dir=&highlight=0
    -> {"query": ..., "results": [...]}
```

Config essentials:

```yaml
search:
  formats: [html, csv, json, rss]   # json NOT default
server:
  limiter: true
  secret_key: <random>              # Coolify env
  base_url: "https://search.<domain>/"
engines:
  - name: recoll
    engine: recoll
    shortcut: lib
    categories: files
    base_url: http://recoll-webui:8080   # internal Docker DNS
    mount_prefix: /data/library/documents  # path as seen by Recoll
    dl_prefix: https://files.<domain>      # D11: plain, authenticated
    search_dir: ""
    timeout: 30.0
    disabled: false                     # shipped examples: disabled
```

recoll-webui has no auth by design; keep it on the internal network.

## Kiwix search API

```text
GET /<zimid>/search?pattern=<q>&format=xml
```

- Parameter is `pattern`, not `q`. Book selection via `content=` /
  `books.id=`; `start`, `pageLength` (default 25, max 140).
- Formats: **html and xml only — no JSON.** XML is RSS 2.0 + OpenSearch.
- Full-text requires a Xapian index in the ZIM; missing → "fulltext-
  search-unavailable". Multizim mixed-language search throws
  "confusion-of-tongues" unless filtered.
- OPDS catalog `/catalog/v2`, `/catalog/v3` (JSON/XML) — listing only,
  useful for MCP `list_sources`.

## FileBrowser Quantum — auth and tokens

- OIDC config (2.1.1-stable, verified against source):
  `auth.methods.oidc` block in `config.yaml` (`issuerUrl`, `scopes`,
  `userIdentifier`, `groupsClaim`, `adminGroup`, `userGroups`); `clientId`
  / `clientSecret` come from `FILEBROWSER_OIDC_CLIENT_ID` / `_SECRET`
  env. **No `callbackUrl` / redirect-URI override exists** — Quantum
  builds `redirect_uri` per-request as
  `<scheme>://<host><baseURL>api/auth/oidc/callback` from
  `X-Forwarded-Proto` / `X-Forwarded-Host` (`http.trustProxyHeaders`).
  Authentik must register exactly
  `https://files.<domain>/api/auth/oidc/callback`; `http.externalUrl`
  does not apply to OIDC. Callback errors return JSON
  `{"status":500,"message":"..."}` and log the reason — see D24.
  New OIDC users need a `sources` entry (`defaultEnabled: true`) or
  they see nothing.
- Mounts: config volume (SSD) + `/data/library/documents:/srv`
  read-write, `PUID`/`PGID` matching the HDD owner.
- After OIDC login, Quantum mints its **own** HMAC JWT (cookie
  `filebrowser_quantum_jwt`, key = `auth.key`). It accepts only that
  JWT via `Authorization: Bearer`, `?auth=`, Basic, or cookie —
  **Authentik tokens are never validated**.
- API tokens (the D12 mechanism):
  ```text
  POST /api/auth/token?name=macbook-agent&days=90&minimal=true
  DELETE /api/auth/token?name=macbook-agent        # revoke
  GET  /api/resources/download?source=<s>&file=<path>   (Bearer header)
  ```
  Stored hashed, expirable, permission-capped at owner's. Header only,
  never `?auth=` in URLs.
- `auth.key` must persist or all tokens invalidate. Set `http.baseURL`
  + trusted proxies behind Traefik.
- Search is filename-only; previews cover images/video/office, not
  PDF text. Public share links exist (`/public/api/...?hash=`) —
  rejected per D11.

## Authentik token landscape (why Quantum tokens, not Authentik's)

| Mechanism | Real? | Usable for Quantum? |
|---|---|---|
| OAuth2 authorization-code + refresh (1 h / 30 d defaults) | Yes | No — Quantum never validates it |
| Device-code flow | Yes, needs custom default flow | No |
| Client-credentials (M2M) | Yes, server-side | No |
| Authentik API tokens / app passwords | Yes, Authentik-only | No |
| **Quantum API token (after OIDC login)** | **Yes** | **Yes — D12** |

## Coolify notes (from general knowledge — docs pages 404'd)

- "Docker Compose" resource cloned from GitHub; one stack for
  Kiwix+Recoll+SearXNG so they share a network.
- Env vars/secrets in the Coolify UI substitute `${VAR}` in compose.
- Domains per service → Traefik handles TLS; use LAN/internal domains
  rather than fighting Let's Encrypt offline. No hand-written labels.
- Named volumes live on Coolify's Docker root (good for configs);
  HDD bind mounts pass through as-is. `restart: unless-stopped`.