# Offline library

Self-hosted, internet-independent family library on the home server:
offline reference (Kiwix/ZIMs), searchable personal documents (Recoll),
unified search (SearXNG), an authenticated file interface, and later an
MCP gateway for an AI agent on the MacBook.

Deployed via **Coolify** from this repo. A 2 TB external HDD,
autofs-mounted on demand at `/mnt/media`, holds content; the internal
SSD (`/home/manio/offline-library/state/`) holds configs, indexes,
and databases.

## Status (2026-12-29)

Stage 1 done (mount mechanism verified — D14; backups deferred —
D15). Stage 2 in progress: Kiwix compose written; ZIM download and
deploy pending.

## Contents

| File | What it is |
|---|---|
| [`plan-original.md`](plan-original.md) | Original ChatGPT-assisted plan (`~/Personal/offline_library_plan.md`), preserved as-is. Superseded where decisions differ — see `decisions.md`. |
| [`decisions.md`](decisions.md) | Decision log: what was decided, why, and what was rejected. |
| [`architecture.md`](architecture.md) | Revised architecture, storage layout, components, auth/token flows. |
| [`stages.md`](stages.md) | Build stages in order, with acceptance checks and open questions. |
| [`docker-compose.yml`](docker-compose.yml) | Single Coolify Compose resource for the whole stack (services added per stage). |
| [`research-notes.md`](research-notes.md) | Evidence gathered during validation (images, engine configs, APIs). Dated; re-verify pins before deploying. |

## Stage 2 runbook (Kiwix)

ZIM suite (en/pl/uk, ~128 GiB, 29 files — D16). Remove the two
test minis first, then run the resumable script (re-running skips
finished files and resumes partials):

```sh
rm -f /mnt/media/zim/wikipedia_en_chemistry_mini_*.zim \
      /mnt/media/zim/wikipedia_pl_top_mini_*.zim
./kiwix-zim-download.sh        # targets /mnt/media/zim by default
du -sh /mnt/media/zim          # expect ~128 GiB, 29 files
```

Filenames age out monthly — if a URL 404s, re-pick from the
`lb.download.kiwix.org/zim/<category>/` listing. Never add
`wikipedia_en_all_maxi` (121 GiB) or CrashCourse (23 GiB) on top.

Deploy in Coolify: Docker Compose resource pointing at this repo's
`docker-compose.yml`, domain `wiki.<domain>` on the `kiwix` service.
kiwix-serve scans `/mnt/media/zim` **once at startup** — restart the
container after adding/removing ZIMs.

Verify (full-text search proves the ZIM has a Xapian index):

```sh
docker logs offline-library-kiwix
curl -s 'https://wiki.<domain>/search?pattern=chemistry&books.filter.lang=eng&format=xml' | head -40
curl -s 'https://wiki.<domain>/search?pattern=w%C3%B3dka&books.filter.lang=pol&format=xml' | head -40
curl -s 'https://wiki.<domain>/search?pattern=%D0%B2%D1%96%D0%B4%D0%BA%D1%80%D0%B0&books.filter.lang=ukr&format=xml' | head -40
docker restart offline-library-kiwix   # autofs re-trigger check
```

## Ground rules

- Main planning session stays high-level; details are researched via
  subagents, one at a time. No direct SSH/browser access — the owner runs
  commands on the server.
- Secrets (Authentik/Quantum tokens, SearXNG `secret_key`) live in Coolify
  env vars, never in this repo.
- Pin image versions; no floating `latest` in production.
- Kiwix and Recoll must remain usable directly if SearXNG or the MCP
  gateway is down.