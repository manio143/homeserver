# Home offline library — setup plan

## 1. Goals and design principles

Build a self-hosted library that remains useful when the internet is unavailable.

The system should provide:

- A family-friendly browser interface for offline reference material.
- A searchable collection of personal documents and downloaded resources.
- Offline maps and practical emergency information.
- A unified search experience across independent sources.
- An MCP interface so an AI agent on the MacBook can search and retrieve material.
- Straightforward maintenance, updates and backups.

**Constraints**

- Approximately 1 TB of storage.
- Existing Docker home server.
- No need for enterprise-grade access control or document management.
- Prefer established software and simple configuration over custom infrastructure.
- Avoid copying all content into one central search database.

## 2. Proposed architecture

Keep each content source responsible for storing and serving its own material.

```text
                       Family devices
                             |
                      Browser / LAN
                             |
                         SearXNG
                       /    |     \
                      /     |      \
                 Recoll   Kiwix   Other sources
                   |        |          |
               Documents   ZIMs     Local sites
                   |
             Original files


                       MacBook agent
                             |
                            MCP
                             |
                    Small MCP gateway
                       /           \
                  SearXNG        Source APIs
```

### Components

| Component | Responsibility |
|---|---|
| Kiwix | Serve offline encyclopaedias, reference material and other ZIM archives. |
| Recoll | Index and search documents stored in selected folders. |
| recoll-webui | Give Recoll a web interface and an HTTP endpoint that SearXNG can use. |
| SearXNG | Aggregate results from the independent search sources. |
| MCP gateway | Expose search and retrieval operations to the MacBook agent. |
| Organic Maps / OsmAnd | Offline maps on phones and tablets. |
| Jellyfin (optional) | Family video and audio library. |

Do not introduce a vector database, enterprise search platform, message broker or general-purpose ingestion pipeline initially.

## 3. Storage layout

Use one obvious directory structure on the server. Keep content separate from indexes and application configuration.

Suggested layout:

```text
/data/
  library/
    zim/
    documents/
      emergency/
      health/
      family/
      education/
      reference/
    websites/
    maps/
    media/
    software/

  indexes/
    recoll/

  backups/
    configs/
```

The folders under `library` are the source of truth. Search indexes should be disposable and rebuildable.

### Suggested 1 TB allocation

These are starting budgets, not hard limits.

| Content | Allocation |
|---|---:|
| ZIM archives | 250 GB |
| Documents, books and reference material | 100 GB |
| Maps and geographical data | 100 GB |
| Family media | 400 GB |
| Software, installers and technical resources | 50 GB |
| Headroom and future growth | 100 GB |
| **Total** | **1,000 GB** |

If media is already stored elsewhere, give the extra capacity to reference material and maps.

## 4. Content to collect

Prioritise material that is useful without connectivity. Avoid downloading huge collections simply because they are available.

### Reference and education

Use Kiwix as the main source of packaged offline knowledge.

Initial collection:

- English Wikipedia, choosing a suitable size/version.
- Polish Wikipedia, if space permits.
- WikiMed.
- Wikivoyage.
- Wiktionary.
- Selected Wikibooks.
- Project Gutenberg books, stored separately where appropriate.

Start with a small collection and expand once the search experience works.

### Emergency and practical information

Create a dedicated `documents/emergency` collection.

Include:

- Irish emergency guidance and contact information.
- HSE first-aid and health guidance.
- Citizens Information resources.
- Met Éireann preparedness information.
- ESB Networks outage and electrical safety information.
- Water safety, food storage and sanitation.
- Home heating, cooking and basic repairs.
- First aid and CPR references.
- Offline copies of important household instructions.

Prefer authoritative Irish sources for local procedures. Keep a small number of broader international references as supplementary material.

Store documents as PDF or HTML where possible, retaining the original source URL and download date.

### Maps

Use Organic Maps or OsmAnd on mobile devices, with offline map regions downloaded in advance.

For the server, keep selected OpenStreetMap extracts if useful for future applications or GIS work.

Prioritise:
- Ireland.
- Nearby parts of the UK.
- Poland.
- Any places where the family regularly travels.

Maps are best treated as a separate application rather than forcing them into the unified text search.

### Family and personal library

Include:
- Important family documents.
- Manuals for household appliances and equipment.
- Selected children's books and educational material.
- Photos, videos and other media.
- Exported copies of useful personal information.

Keep particularly important documents in a separate backup.

### Software and technical resources

A small collection of offline technical resources can be valuable:

- Linux and Docker documentation.
- .NET documentation.
- PostgreSQL documentation.
- Networking and security references.
- Important software installers and recovery utilities.
- Selected Git repositories or source archives.

Avoid mirroring entire package ecosystems. Save the specific resources that would be difficult to obtain during an outage.

## 5. Build the system in stages

### Stage 1 — Prepare storage and folders

1. Confirm the available storage and filesystem.
2. Create the directory structure above.
3. Mount the library directories into containers using stable paths.
4. Keep application configuration and indexes outside the content directories.
5. Establish a backup strategy before collecting large amounts of data.

Use read-only mounts for content where applications only need to search or serve it.

### Stage 2 — Install Kiwix

1. Deploy `kiwix-serve` using Docker.
2. Mount `/data/library/zim` into the container.
3. Make the ZIM library available on the home network.
4. Add a small initial selection of ZIM archives.
5. Test browsing and full-text search for each archive.
6. Confirm that the chosen ZIM files actually include full-text search indexes.

Kiwix should remain useful even if SearXNG or the MCP gateway is unavailable.

### Stage 3 — Install Recoll

1. Deploy Recoll and its web interface.
2. Mount `/data/library/documents` read-only.
3. Configure its index to live under `/data/indexes/recoll`.
4. Test indexing PDFs, office documents, plain text and HTML.
5. Confirm that search results link back to accessible original files.
6. Configure incremental indexing or a periodic re-index job.

Keep the indexed collection deliberately scoped. Do not index application directories, temporary files or the search index itself.

### Stage 4 — Install SearXNG

1. Deploy SearXNG.
2. Configure its JSON search format.
3. Enable the Recoll engine and point it at `recoll-webui`.
4. Configure source names and categories so results are recognisable.
5. Add other sources only when they have a usable search interface or API.
6. Test timeouts and behaviour when one source is unavailable.

For Kiwix, investigate a small custom SearXNG engine adapter. Kiwix has its own search endpoint, but it does not necessarily fit SearXNG's generic JSON engine configuration.

Do not make the entire setup depend on this integration. Kiwix must remain directly accessible.

### Stage 5 — Add selected website resources

Avoid building a general web crawler initially.

Instead:

1. Identify a small list of useful websites.
2. Prefer existing offline ZIM archives where available.
3. Save important pages or documents into `/data/library/websites`.
4. Keep source URLs and retrieval dates.
5. Let Recoll index the saved copies.

This is simpler to maintain than a large crawling and indexing system.

### Stage 6 — Add MCP

Only implement this after the browser-based search works.

Create a small MCP server/gateway, reachable by the MacBook agent over the home network or VPN.

Expose a minimal tool set:

**`search`**

- Query text.
- Optional source/category filter.
- Maximum result count.
- Returns title, source, snippet and a stable URL or source identifier.

**`fetch`**

- Accepts a result URL or source identifier.
- Retrieves the actual page or document from its owning source.
- Returns readable text, with metadata and the original source reference.

**`list_sources`**

- Returns the configured sources and a short description of each.
- Indicates whether a source is currently reachable.

The gateway should call SearXNG for aggregated search and use source-specific retrieval for full content.

Do not make the MCP server scrape the search results page or depend on the visual SearXNG interface. Use its JSON API.

Keep the gateway stateless and small. It should not own a second copy of the library or maintain its own search index.

### Stage 7 — Optional family interface

Once the core system is stable, consider adding:

- Jellyfin for media.
- A simple landing page linking to Kiwix, SearXNG, maps and other services.
- A curated collection of children's resources.
- A family-friendly emergency information page.

Avoid adding a full document-management system unless a concrete need appears.

## 6. Reliability and maintenance

The library should be usable even when individual services fail.

### Backups

- Back up Docker Compose files and configuration.
- Back up important personal documents separately.
- Keep a copy of irreplaceable family media elsewhere.
- Treat Recoll indexes as rebuildable.
- Keep a manifest of downloaded ZIM files and other large resources.

A second disk in the same server is useful for accidental deletion, but it is not a substitute for an off-device backup.

### Updates

- Update container images deliberately rather than automatically pulling every night.
- Keep a record of the current working versions.
- Periodically check for newer ZIM archives and important document revisions.
- Rebuild indexes after major content changes when necessary.
- Test the services after updates.

### Failure testing

Test these scenarios:

1. Disconnect the server from the internet. Can the family still browse the library?
2. Stop SearXNG. Can Kiwix and Recoll still be used directly?
3. Stop Recoll. Can Kiwix still work?
4. Restart the server. Do all services return automatically?
5. Restore a document from backup.
6. Connect the MacBook agent and retrieve a document through MCP.

## 7. Definition of done

The first version is complete when:

- Kiwix serves the selected offline reference collection.
- Recoll searches the local document collection.
- SearXNG aggregates at least Recoll and one other source.
- Search results clearly identify their originating source.
- Original content can be opened from search results.
- The MacBook agent can search and retrieve documents through MCP.
- The core services work without internet access.
- Important documents and configuration are backed up.

## 8. Explicitly out of scope for the first version

- Central ingestion of all content into one search engine.
- Semantic/vector search.
- Automatic crawling of arbitrary websites.
- Enterprise permissions and identity management.
- A complex document-management platform.
- Multiple redundant search engines.
- A custom family portal beyond a simple landing page.

The priority is a small, reliable offline library that can be expanded incrementally.