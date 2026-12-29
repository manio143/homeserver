# Architecture (revised)

Supersedes the diagram in `plan-original.md` where it differs.

```text
                       Family devices
                             |
                      Browser / LAN
                             |
              ┌──────────────┼───────────────┐
              │              │               │
          wiki. (Kiwix)  search. (SearXNG)  files. (FileBrowser Quantum)
              │              │               │  OIDC via Authentik
              │         ┌────┴─────┐         │  (per-user, all files)
              │         │          │         │
              │    recoll-webui  (Kiwix     │
              │         │          engine    │
              │    Recoll         later)     │
              │         │                    │
              └─────────┴──── /mnt/media ─┘     (HDD, read-only for
                                                  Kiwix/Recoll, RW for Quantum)

                       MacBook agent
                             |
                            MCP (local)
                             |
                      MCP gateway (Coolify)
                       /           \
                 SearXNG JSON    Quantum API (Bearer token,
                                    service user, Coolify secret)
```

## Components

| Component | Image / source | Role |
|---|---|---|
| Kiwix | `ghcr.io/kiwix/kiwix-serve` (pinned) | Serves ZIM archives from `/mnt/media/zim`; own full-text search. Directly usable without anything else. |
| Recoll + recoll-webui | Custom Debian image built from this repo (D3) | Full-text index of `/mnt/media/documents`; `recoll-webui` exposes `/json` for SearXNG. |
| SearXNG | `searxng/searxng` (pinned) | Aggregates Recoll (built-in engine); JSON API for the MCP gateway. No login — protected by Coolify/Authentik proxy auth, LAN-facing. |
| FileBrowser Quantum | `gtstef/filebrowser` (pinned) | Authenticated browse/upload UI over the documents tree. OIDC via Authentik. Filename search only — full-text is Recoll's job. |
| MCP gateway | To build (Stage 6) | Stateless `search` / `fetch` / `list_sources`. Holds the service-user Quantum token. |
| Organic Maps / OsmAnd | Phone apps | Offline maps. Server keeps OSM extracts under `maps/` only if useful later. |
| Jellyfin | Optional | Family media. Not in v1. |

No vector database, crawler, or central ingestion pipeline in v1.

## Storage layout

```text
/mnt/media/                         (2 TB Maxtor ext4, autofs on demand — D14)
  zim/                              Kiwix (read-only)
  documents/                        Recoll (read-only), Quantum (read-write)
    emergency/ health/ family/ education/ reference/
  websites/                         Saved pages, indexed by Recoll
  maps/                             OSM extracts
  software/                         Installers, tech resources
  Films/ Renata/ Backupy/ ...       Pre-existing family files (untouched)

/home/manio/offline-library/state/   (SSD, 278 GB free)
  indexes/recoll/                   Recoll index (rebuildable, not backed up)
  filebrowser/config/               Quantum config / user DB
  app-config/                       SearXNG settings, etc.
```

Quantum's root is the whole `/mnt/media` (browse/upload everything);
Kiwix and Recoll mount subfolders under it. Containers bind the
parent `/mnt` with `bind-propagation: rslave` so autofs mounts
trigger and propagate (D14). Original plan put indexes under the
HDD; moved to SSD per D6. Content folders remain the source of
truth; indexes are disposable.

## Auth and tokens

- Humans: Authentik OIDC → Quantum (per-user, all files visible).
- SearXNG result links: plain `dl_prefix` to `files.<domain>`; the
  browser authenticates via Authentik if needed.
- Agent: MCP only. Gateway → Quantum with a **Quantum API token**
  (Bearer header) for a dedicated service user, stored as a Coolify
  secret. Authentik tokens are *not* used for Quantum — Quantum
  validates only its own JWTs.
- `auth.key` for Quantum must persist (rotation invalidates all tokens).

## Failure principles

- Kiwix, Recoll, and Quantum each work without the others.
- HDD unmounted: autofs mounts on first child-path access inside a
  container (D14); idle timeout expires it again. Indexes and DBs on
  SSD stay intact. Recoll re-index is `mountpoint`-guarded.
- Backups: compose/configs (this repo + Coolify), important documents,
  family media off-device. Recoll index and Quantum previews are
  regenerable — excluded from backups.