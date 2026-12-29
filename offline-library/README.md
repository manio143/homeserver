# Offline library

Self-hosted, internet-independent family library on the home server:
offline reference (Kiwix/ZIMs), searchable personal documents (Recoll),
unified search (SearXNG), an authenticated file interface, and later an
MCP gateway for an AI agent on the MacBook.

Deployed via **Coolify** from this repo as **one resource per
service**, each in its own `<service>/docker-compose.yml`, sharing
a host-created external Docker network named `library` (inter-service
traffic only — Coolify adds its own per-resource network for
Traefik). Stopping one service affects none of the others. Create
the network once on the host:

```sh
docker network create --attachable --driver bridge library
```

A 2 TB external HDD, autofs-mounted on demand at `/mnt/media`,
holds content; the internal SSD (`/home/manio/offline-library/state/`)
holds configs, indexes, and databases.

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
| [`kiwix/docker-compose.yml`](kiwix/docker-compose.yml) | Kiwix service (own Coolify resource). |
| [`recoll/`](recoll/) | Recoll + recoll-webui: `Dockerfile`, `entrypoint.sh`, `recoll.conf`, `docker-compose.yml` (own Coolify resource). |
| [`quantum/`](quantum/) | FileBrowser Quantum: `docker-compose.yml` + `config.yaml` template (own Coolify resource). |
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

Deploy in Coolify: its own Docker Compose resource pointing at
`kiwix/docker-compose.yml`, domain `wiki.<domain>` on the `kiwix`
service (Coolify needs `:8080` in the domain value for non-80 ports).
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

## Stage 3 runbook (Recoll)

Host setup once:

```sh
sudo mkdir -p /mnt/media/documents/{emergency,health,family,education,reference,websites}
sudo chown -R manio:manio /mnt/media/documents
mkdir -p /home/manio/offline-library/state/indexes/recoll
```

Index scope: whole `/mnt/media` except `zim/` and `Backupy/`
(excluded via `skippedPaths` in `recoll.conf` — no content,
filename, or md5). Everything else is searchable, including Films
and Renata — owner decision, 2026-12-29.

Deploy in Coolify: its own Docker Compose resource pointing at
`recoll/docker-compose.yml`. No domain — recoll-webui is
internal-only.
On first start the entrypoint indexes `/mnt/media/documents`
(guarded: fails loudly if the HDD isn't mounted) and then serves
`/json` on the `library` network. Later restarts update the index
incrementally.

Verify with a unique token in a test file (`ZQXJ7`):

```sh
docker logs -f offline-library-recoll
printf 'ZQXJ7 test\n' > /mnt/media/documents/reference/test.txt
# add a PDF, .docx, .odt and .html containing ZQXJ7, then:
docker restart offline-library-recoll
docker exec offline-library-kiwix curl -s \
  'http://recoll-webui:8080/json?query=ZQXJ7&page=1&highlight=0' | head -c 600
du -sh /home/manio/offline-library/state/indexes/recoll
```

Pass: hits for all test formats. Debug: `docker exec -u 0
offline-library-recoll recoll -c /etc/recoll -d`.

## Ground rules

- Main planning session stays high-level; details are researched via
  subagents, one at a time. No direct SSH/browser access — the owner runs
  commands on the server.
- Secrets (Authentik/Quantum tokens, SearXNG `secret_key`) live in Coolify
  env vars, never in this repo.
- Pin image versions; no floating `latest` in production.
- Kiwix and Recoll must remain usable directly if SearXNG or the MCP
  gateway is down.