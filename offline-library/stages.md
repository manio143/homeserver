# Stages

In order. Each stage must pass its checks before the next depends on it.
Status updated 2026-12-29: **Stage 1 not started.**

## Stage 1 — Storage and mount verification

1. Confirm HDD mount point, filesystem, and that it mounts before
   `docker.service` (fstab/systemd ordering). Record the SSD path for
   indexes/configs.
2. Create the `/data/library/*` layout (see `architecture.md`).
3. Establish backup strategy before collecting large data.
4. Decide/recall: does the mount survive a reboot? Document the
   `mountpoint` guard for Recoll.

*Acceptance:* mount survives reboot with Docker started after it;
layout exists; SSD paths recorded.

## Stage 2 — Kiwix

1. Deploy `kiwix-serve` via Coolify compose from this repo; read-only
   mount of `/data/library/zim`; pin image tag.
2. Add 1–2 small test ZIMs; verify browsing **and** full-text search
   (XML search endpoint, not just browsing) per ZIM.
3. Confirm chosen ZIMs include full-text (Xapian) indexes.

*Acceptance:* ZIMs browse and full-text search with internet off.

## Stage 3 — Recoll + recoll-webui + FileBrowser Quantum

1. Build/pin the Recoll image (D3); read-only documents mount;
   index on SSD; smoke-test `recoll-webui /json` with `curl`.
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