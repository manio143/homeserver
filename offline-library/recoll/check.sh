#!/usr/bin/env bash
# Diagnose Recoll on the host: container state, recent logs, webui
# reachability, and index size. Run as the user that runs Coolify
# (docker access required):
#   ./offline-library/recoll/check.sh
set -uo pipefail
C=offline-library-recoll

echo "== container =="
docker ps -a --filter "name=^${C}$" --format '{{.Names}} {{.Status}} {{.Image}}' \
  || echo "container ${C} not found (never deployed / renamed?)"

echo
echo "== last 40 log lines =="
docker logs "$C" --tail 40 2>&1 || true

echo
echo "== webui (in-container) =="
docker exec "$C" curl -s -o /dev/null -w 'GET / -> HTTP %{http_code} in %{time_total}s\n' http://127.0.0.1:8080/ \
  || echo "webui not answering yet (still indexing, or entrypoint died — see logs)"
# A real search exercises rclconfig + the index (catches e.g. a bad
# RECOLL_DATADIR, which 500s every request).
docker exec "$C" curl -s 'http://127.0.0.1:8080/results?query=zebra' -o /dev/null \
  -w 'GET /results?query=zebra -> HTTP %{http_code}\n' \
  || echo "search probe failed"

echo
echo "== index on SSD =="
docker exec "$C" sh -c 'du -sh /var/lib/recoll 2>/dev/null; ls -lh /var/lib/recoll 2>/dev/null | head -8' \
  || echo "cannot inspect index volume"

echo
echo "== HDD mount (host view) =="
mountpoint -q /mnt/media && echo "/mnt/media mounted" || echo "/mnt/media NOT mounted (autofs: access a child, e.g. ls /mnt/media)"
