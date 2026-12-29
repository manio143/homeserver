# Stages

In order. Each stage must pass its checks before the next depends on it.
Status updated 2026-12-29: **Stage 1 in progress** — HDD is a 2 TB
Maxtor ext4, autofs at `/mnt/media`, parent-bind + `rslave`
verified (D14). Remaining: create layout, record SSD path, backup
strategy.

## Stage 1 — Storage and mount verification

1. [x] Confirm HDD: 2 TB Maxtor, ext4, UUID `55bbb93e-...`, 736 GB
   free. Mount is autofs on demand (D14) — no fstab, no Docker
   ordering needed; parent-bind + `rslave` verified with a throwaway
   container (trigger + propagation + idle expiry on both sides).
2. [~] Create the `/mnt/media/{zim,documents,websites,maps,software}`
   layout (see `architecture.md`). Only `zim/` created so far (owner
   decision); remaining folders as services land.
3. [~] Backups deferred — no second target yet (D15). Revisit
   before collecting irreplaceable documents.
4. [x] SSD path recorded: `/home/manio/offline-library/state/`
   (uid 1000, /home has 278 GB free).

*Acceptance:* layout exists; SSD paths recorded; backup strategy
written down. (Reboot test no longer applies — autofs mounts on
first child-path access.)

## Stage 2 — Kiwix

1. [x] Deploy `kiwix-serve` via Coolify compose from this repo;
   `ghcr.io/kiwix/kiwix-serve:4.0.0` pinned in `docker-compose.yml`;
   bind `/mnt` ro,rslave, command `['/mnt/media/zim']`. Domain
   `wiki.<domain>` set in Coolify UI. **Verified working 2026-12-29.**
2. Add 1–2 small test ZIMs; verify browsing **and** full-text search
   (XML search endpoint, not just browsing) per ZIM.
3. Confirm chosen ZIMs include full-text (Xapian) indexes.

*Acceptance:* ZIMs browse and full-text search with internet off.

## Stage 3 — Recoll + recoll-webui + FileBrowser Quantum

1. [~] Build/pin the Recoll image (D3): `recoll/` (Debian bookworm
   slim, recoll 1.34.3-1, recoll-webui commit 3c33e601, checksum
   pinned); parent bind ro,rslave; index on SSD; mount-guard
   entrypoint. Deploy pending (ZIM download in progress).
2. Test indexing PDFs, office docs, text, HTML; incremental re-index
   (guarded by `mountpoint`).
3. Deploy Quantum on `files.<domain>`, read-write documents mount,
   Authentik OIDC provider configured; per-user accounts verified.
4. Verify: upload via Quantum → Recoll picks it up; token minting
   works (needs `permissions.api` on OIDC users).

*Acceptance:* Recoll searches all tested doc types; Quantum upload
appears in Recoll; OIDC login works.

## Stage 4 — SearXNG

1. Deploy SearXNG; `formats` includes `json`; `limiter: true`;
   `secret_key` in Coolify env.
2. Enable the built-in `recoll` engine; `dl_prefix` →
   `https://files.<domain>` (plain, D11).
3. Test: results identify source, links open via Quantum, one source
   down degrades gracefully. JSON API responds.

*Acceptance:* SearXNG aggregates Recoll; result links open files;
JSON API works; Kiwix still usable with SearXNG stopped.

## Stage 5 — Website resources (lightweight)

Hand-pick a small list; prefer ZIMs; save important pages/documents
under `/data/library/websites` with source URL + retrieval date.
Recoll indexes them. No general crawler.

## Stage 6 — MCP gateway

Only after browser search works. Tools: `search` (SearXNG JSON),
`fetch` (Quantum download API with service-user Bearer token, D12),
`list_sources`. Stateless except the Coolify-secret token. No scraping
of SearXNG HTML.

*Acceptance:* MacBook agent searches and retrieves a document via MCP,
internet off.

## Stage 7 — Optional extras

Landing page, Jellyfin, curated children's/emergency pages, custom
Kiwix SearXNG engine (D5, last).

## Open questions / pilots

- [ ] Quantum: can a non-admin token be truly read-only, or does
      `minimal` inherit the owner's permissions? (Decide service-user
      permissions.)
- [ ] Quantum `dl_prefix` URL shape: confirm result links resolve in a
      logged-out browser (expect Authentik redirect).
- [ ] Traefik/Coolify body-size limits for large uploads.
- [ ] SearXNG `dl_prefix` semantics with the recoll engine (query
      string handling).
- [ ] Coolify UI menu names for the Compose resource — confirm in the
      live version (docs pages were restructured during research).