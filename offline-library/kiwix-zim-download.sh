#!/usr/bin/env bash
# Kiwix ZIM suite — en / pl / uk (uk, NOT ua). Verified against
# https://lb.download.kiwix.org/zim/*/ listings, 2026-12-29.
# Resumable (curl -C -). Re-running skips only files whose local size
# matches the server Content-Length; partials are resumed, never
# mistaken for complete. Budget: 128.0 GiB total. Do NOT add
# wikipedia_en_all_maxi (121 GiB) or crashcourse_en_all (23 GiB)
# on top of this list.
set -euo pipefail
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

for entry in "${FILES[@]}"; do
  cat="${entry%% *}"; file="${entry#* }"
  url="$BASE/$cat/$file"
  expected=""
  if [ -f "$file" ]; then
    # Only skip a complete file: local size must equal Content-Length.
    expected=$(curl -sIL "$url" | grep -i '^content-length:' | tail -1 \
               | tr -d '\r' | awk '{print $2}')
    if [ -n "$expected" ] && [ "$(stat -c%s "$file")" = "$expected" ]; then
      echo "SKIP (complete): $file"; continue
    fi
    echo "RESUME (incomplete): $file (local $(stat -c%s "$file") bytes, expected ${expected:-unknown})"
  fi
  echo "==> $cat/$file"
  if curl -L --fail --retry 5 --retry-delay 10 -C - -o "$file" "$url"; then
    :
  elif [ -n "$expected" ] && [ "$(stat -c%s "$file")" = "$expected" ]; then
    echo "OK (already complete, server returned 416): $file"
  else
    echo "FAILED: $file — re-run the script to resume" >&2; exit 1
  fi
done

echo "== done =="
ls -lh *.zim | sort -k5 -h
du -sh .
echo "Count: $(ls -1 *.zim | wc -l) files"
echo "Restart Kiwix so it indexes the new ZIMs: docker restart offline-library-kiwix"