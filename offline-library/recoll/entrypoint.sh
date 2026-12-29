#!/bin/sh
set -eu
CONFDIR="${RECOLL_CONFDIR:-/etc/recoll}"
DATADIR="${RECOLL_DATADIR:-/var/lib/recoll}"
TOPDIR="/mnt/media/documents"
WEBUI_DIR="/opt/recoll-webui"

# Mount guard: autofs only triggers on access to a child path, and a
# bare mountpoint check on the parent bind can pass before the HDD
# mounts. Poll until the HDD is up and the index root is readable,
# then fail loudly rather than indexing an empty tree.
deadline=$(( $(date +%s) + 300 ))
while :; do
  if mountpoint -q /mnt/media 2>/dev/null && [ -d "$TOPDIR" ] \
     && find "$TOPDIR" -maxdepth 0 -print >/dev/null 2>&1; then
    break
  fi
  if [ "$(date +%s)" -ge "$deadline" ]; then
    echo "FATAL: $TOPDIR not mounted after 300s" >&2
    exit 1
  fi
  sleep 5
done

# recollindex with no mode flag indexes everything incrementally
# (and purges docs for deleted files). -k retries previously failed
# files, e.g. after adding a handler (unrtf, exiftool, mutagen).
# First run: bare. Later restarts: -k so handler gaps get retried.
if [ -n "$(ls -A "$DATADIR" 2>/dev/null || true)" ]; then
  echo "Incremental update: recollindex -c $CONFDIR -k"
  recollindex -c "$CONFDIR" -k
else
  echo "Initial index: recollindex -c $CONFDIR"
  recollindex -c "$CONFDIR"
fi

exec python3 "$WEBUI_DIR/webui-standalone.py" -a 0.0.0.0 -p 8080 -c "$CONFDIR"