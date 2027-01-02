#!/usr/bin/env bash
# Diagnose Recoll on the host: container state, recent logs, webui
# reachability, and index size. Run as the user that runs Coolify
# (docker access required):
#   ./offline-library/recoll/check.sh
set -uo pipefail

# Coolify may rename the container (it runs its own compose project),
# so discover it by image, then by name fragment. Fall back to the
# name declared in docker-compose.yml.
C=$(docker ps -a --filter "ancestor=offline-library/recoll:1.34.3-webui-3c33e601" \
      --format '{{.Names}}' | head -n 1)
[ -n "$C" ] || C=$(docker ps -a --format '{{.Names}}' | grep -i recoll | head -n 1)
[ -n "$C" ] || C=offline-library-recoll
echo "using container: $C"

echo "== container =="
docker ps -a --filter "name=^${C}$" --format '{{.Names}} {{.Status}} {{.Image}}' \
  || echo "container ${C} not found"
if ! docker container inspect "$C" >/dev/null 2>&1; then
  echo
  echo "== all containers (find the Recoll one, if any) =="
  docker ps -a --format '{{.Names}}\t{{.Status}}\t{{.Image}}'
  echo
  echo "== recoll image present? =="
  docker images --format '{{.Repository}}:{{.Tag}}' | grep -i recoll || echo "no recoll image — the build never completed (check Coolify deployment logs)"
  echo
  echo "== library network? =="
  docker network ls --format '{{.Name}}' | grep -x library || echo "no 'library' network — create it first: docker network create --attachable --driver bridge library"
  exit 1
fi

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
