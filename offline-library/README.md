# Offline library

Self-hosted, internet-independent family library on the home server:
offline reference (Kiwix/ZIMs), searchable personal documents (Recoll),
unified search (SearXNG), an authenticated file interface, and later an
MCP gateway for an AI agent on the MacBook.

Deployed via **Coolify** from this repo. External HDD (~1 TB) on auto-mount
holds content; internal SSD holds configs, indexes, and databases.

## Status (2026-12-29)

Planning phase. No services deployed yet. Stages 1–7 defined in
[`stages.md`](stages.md); Stage 1 (storage / mount verification) is next.

## Contents

| File | What it is |
|---|---|
| [`plan-original.md`](plan-original.md) | Original ChatGPT-assisted plan (`~/Personal/offline_library_plan.md`), preserved as-is. Superseded where decisions differ — see `decisions.md`. |
| [`decisions.md`](decisions.md) | Decision log: what was decided, why, and what was rejected. |
| [`architecture.md`](architecture.md) | Revised architecture, storage layout, components, auth/token flows. |
| [`stages.md`](stages.md) | Build stages in order, with acceptance checks and open questions. |
| [`research-notes.md`](research-notes.md) | Evidence gathered during validation (images, engine configs, APIs). Dated; re-verify pins before deploying. |

## Ground rules

- Main planning session stays high-level; details are researched via
  subagents, one at a time. No direct SSH/browser access — the owner runs
  commands on the server.
- Secrets (Authentik/Quantum tokens, SearXNG `secret_key`) live in Coolify
  env vars, never in this repo.
- Pin image versions; no floating `latest` in production.
- Kiwix and Recoll must remain usable directly if SearXNG or the MCP
  gateway is down.