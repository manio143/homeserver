#!/bin/sh
# Recoll entrypoint: wait for the HDD (autofs), index, serve the webui.
# Deliberately never exits on index failure: the webui must come up so
# "is it working?" is answerable from the UI / logs, and the periodic
# loop retries with -k.
set -eu
CONFDIR="${RECOLL_CONFDIR:-/etc/recoll}"
# Index (db) dir — set by dbdir in recoll.conf. NOT RECOLL_DATADIR:
# that env var means the installed share dir (/usr/share/recoll) and
# must stay unset.
INDEXDIR="/var/lib/recoll"
TOPDIR="/mnt/media"   # must match topdirs in recoll.conf
WEBUI_DIR="/opt/recoll-webui"

echo "[recoll] starting: confdir=$CONFDIR indexdir=$INDEXDIR topdir=$TOPDIR"
echo "[recoll] $(date -Is) waiting for HDD at $TOPDIR (autofs, up to 300s)"

# autofs mounts lazily on access to a child path, so probe by listing
# the directory itself. Log progress so a wait is never silent.
deadline=$(( $(date +%s) + 300 ))
last_log=0
while :; do
  if mountpoint -q "$TOPDIR" 2>/dev/null && [ -d "$TOPDIR" ] \
     && ls -A "$TOPDIR" >/dev/null 2>&1; then
    echo "[recoll] $(date -Is) HDD mounted"
    break
  fi
  now=$(date +%s)
  if [ $(( now - last_log )) -ge 30 ]; then
    echo "[recoll] $(date -Is) still waiting for $TOPDIR (autofs not triggered / HDD absent)"
    last_log=$now
  fi
  if [ "$now" -ge "$deadline" ]; then
    echo "[recoll] FATAL: $TOPDIR not mounted after 300s — check the HDD / autofs on the host" >&2
    exit 1
  fi
  sleep 5
done

hdd_mounted() {
  mountpoint -q "$TOPDIR" 2>/dev/null && [ -d "$TOPDIR" ] && ls -A "$TOPDIR" >/dev/null 2>&1
}

# recollindex with no mode flag indexes everything incrementally
# (and purges docs for deleted files). -k retries previously failed
# files, e.g. after adding a handler (unrtf, exiftool, mutagen).
# First run: bare. Later restarts: -k so handler gaps get retried.
if [ -n "$(ls -A "$INDEXDIR" 2>/dev/null || true)" ]; then
  echo "[recoll] $(date -Is) incremental update: recollindex -c $CONFDIR -k"
  index_args="-k"
else
  echo "[recoll] $(date -Is) initial index: recollindex -c $CONFDIR"
  index_args=""
fi
if recollindex -c "$CONFDIR" $index_args; then
  :
else
  rc=$?
  echo "[recoll] WARNING: recollindex failed (rc=$rc) — starting webui anyway; periodic loop will retry with -k" >&2
  echo "[recoll] hint: permission denied on $INDEXDIR? run on host: sudo chown -R 1000:1000 /home/manio/offline-library/state/indexes/recoll" >&2
fi

# Keep the index fresh without restarts: reindex every 15 minutes.
# Guarded by hdd_mounted() — indexing an unmounted (empty) tree
# would purge the whole index.
(
  while sleep 900; do
    if hdd_mounted; then
      echo "[recoll] $(date -Is) periodic reindex: recollindex -c $CONFDIR -k"
      recollindex -c "$CONFDIR" -k || echo "[recoll] periodic reindex failed (rc=$?)" >&2
    else
      echo "[recoll] $(date -Is) periodic reindex skipped: HDD not mounted"
    fi
  done
) &

echo "[recoll] $(date -Is) starting webui on 0.0.0.0:8080"
exec python3 "$WEBUI_DIR/webui-standalone.py" -a 0.0.0.0 -p 8080 -c "$CONFDIR"
