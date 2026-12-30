#!/usr/bin/env bash
# Kiwix ZIM suite — en / pl / uk (uk, NOT ua). Verified against
# https://lb.download.kiwix.org/zim/*/ listings, 2026-12-29.
# Resumable (curl -C -) and self-healing: a file is retried forever
# with backoff until its size matches the server Content-Length.
# curl -C - appends to the existing partial file; if a mirror ever
# ignored the Range header, curl exits 33 and leaves the partial
# untouched (verified) — it never restarts from zero.
# Only permanent HTTP errors (404/410) abort the whole run.
# Budget: 128.0 GiB total. Do NOT add wikipedia_en_all_maxi
# (121 GiB) or crashcourse_en_all (23 GiB) on top of this list.
set -uo pipefail
DEST="${1:-/mnt/media/zim}"
mkdir -p "$DEST"
cd "$DEST"

BASE="https://lb.download.kiwix.org/zim"

# "category filename" — filename is the sole identity; if a 2026-xx
# release is rolled over, re-check the category listing before editing.
FILES=(
  "wikipedia wikipedia_en_all_nopic_2026-06.zim"     # 49.07 GiB
  "wikipedia wikipedia_pl_all_maxi_2026-12.zim"      # 17.81 GiB
  "wikipedia wikipedia_uk_all_maxi_2026-04.zim"      # 26.22 GiB
  "wiktionary wiktionary_en_all_nopic_2026-11.zim"   # 13.83 GiB
  "wiktionary wiktionary_pl_all_nopic_2026-12.zim"   #  0.91 GiB
  "wiktionary wiktionary_uk_all_nopic_2026-10.zim"   #  0.07 GiB
  "wikisource wikisource_en_all_nopic_2026-09.zim"   #  3.64 GiB
  "wikisource wikisource_pl_all_nopic_2026-09.zim"   #  1.92 GiB
  "wikisource wikisource_uk_all_nopic_2026-10.zim"   #  0.58 GiB
  "wikiquote wikiquote_en_all_nopic_2026-10.zim"     #  0.37 GiB
  "wikiquote wikiquote_pl_all_nopic_2026-10.zim"     #  0.08 GiB
  "wikiquote wikiquote_uk_all_nopic_2026-10.zim"     #  0.06 GiB
  "wikibooks wikibooks_en_all_nopic_2026-10.zim"     #  3.30 GiB
  "wikibooks wikibooks_pl_all_nopic_2026-10.zim"     #  0.05 GiB
  "wikibooks wikibooks_uk_all_nopic_2026-10.zim"     #  0.01 GiB
  "wikivoyage wikivoyage_en_all_nopic_2026-12.zim"   #  0.26 GiB
  "wikivoyage wikivoyage_pl_all_nopic_2026-12.zim"   #  0.05 GiB
  "wikivoyage wikivoyage_uk_all_nopic_2026-12.zim"   #  0.01 GiB
  "wikipedia wikipedia_en_medicine_maxi_2026-10.zim" #  1.74 GiB
  "wikipedia wikipedia_uk_medicine_maxi_2026-07.zim" #  0.39 GiB
  "libretexts libretexts.org_en_bio_2025-01.zim"     # ~2.1 GiB
  "libretexts libretexts.org_en_chem_2025-01.zim"    # ~2.0 GiB
  "libretexts libretexts.org_en_med_2025-01.zim"     #  1.11 GiB
  "maps maps_en_poland_2026-06.zim"                  #  2.13 GiB
  "phet phet_en_all_2026-11.zim"                     #  0.11 GiB
  "phet phet_pl_all_2026-11.zim"                     #  0.11 GiB
  "phet phet_uk_all_2026-11.zim"                     #  0.08 GiB
  "freecodecamp freecodecamp_en_all_2026-11.zim"     #  0.01 GiB
  "gutenberg gutenberg_pl_all_2026-01.zim"           #  0.02 GiB
)

local_size() { [ -f "$1" ] && wc -c < "$1" | tr -d ' ' || echo 0; }

# Server Content-Length for $1 (last header wins across redirects).
# Returns empty on failure; caller proceeds without a size check.
expected_size() {
  curl -fsIL --max-time 60 "$1" 2>/dev/null \
    | grep -i '^content-length:' | tail -1 | tr -d '\r' | awk '{print $2}'
}

# Permanent-error probe for a --fail (rc 22) failure: returns the
# final HTTP status code, empty on transport failure.
http_status() {
  curl -sL -o /dev/null -w '%{http_code}' --max-time 60 -I "$1" 2>/dev/null
}

download_one() {
  local url="$1" file="$2" expected attempt=0 delay=10 rc status
  local proto_args=()  # empty = HTTP/2 (default); --http1.1 after first rc 92
  expected="$(expected_size "$url")"
  while :; do
    if [ -n "$expected" ] && [ "$(local_size "$file")" = "$expected" ]; then
      echo "SKIP (complete): $file"; return 0
    fi
    attempt=$((attempt + 1))
    echo "==> attempt $attempt: $file (local $(local_size "$file") bytes, expected ${expected:-unknown})"
    curl "${proto_args[@]}" -L --fail --retry 3 --retry-delay 5 -C - -o "$file" "$url"
    rc=$?
    if [ $rc -eq 92 ] && [ ${#proto_args[@]} -eq 0 ]; then
      echo "HTTP/2 stream error — falling back to HTTP/1.1 for the rest of this file" >&2
      proto_args=(--http1.1)
    fi
    if [ $rc -eq 0 ]; then
      if [ -n "$expected" ] && [ "$(local_size "$file")" != "$expected" ]; then
        echo "WARNING: curl exited 0 but size mismatch — resuming" >&2
      else
        echo "OK: $file"; return 0
      fi
    elif [ $rc -eq 22 ]; then
      # HTTP error. 416 (already complete) is fine; 404/410 is permanent.
      if [ -n "$expected" ] && [ "$(local_size "$file")" = "$expected" ]; then
        echo "OK (already complete, server returned 416): $file"; return 0
      fi
      status="$(http_status "$url")"
      case "$status" in
        404|410)
          echo "FATAL: HTTP $status for $url — filename gone, fix FILES list" >&2
          exit 1 ;;
        *)
          echo "HTTP error (status=${status:-unknown}, curl rc=$rc) — retrying in ${delay}s" >&2 ;;
      esac
    else
      echo "curl rc=$rc (connection/transfer error) — retrying in ${delay}s" >&2
    fi
    sleep "$delay"
    delay=$(( delay * 2 > 120 ? 120 : delay * 2 ))
  done
}

for entry in "${FILES[@]}"; do
  download_one "$BASE/${entry%% *}/${entry#* }" "${entry#* }"
done

echo "== done =="
ls -lh *.zim | sort -k5 -h
du -sh .
echo "Count: $(ls -1 *.zim | wc -l) files"
echo "Restart Kiwix so it indexes the new ZIMs: docker restart offline-library-kiwix"