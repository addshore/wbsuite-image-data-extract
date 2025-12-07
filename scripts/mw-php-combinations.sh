#!/usr/bin/env bash
set -euo pipefail

# Usage: mw-php-combinations.sh META_TSV OUT_TSV
# Produce only observed (mw_version, php_version) pairs found in META_TSV.
META_TSV=${1:-wikibase-digest-meta.tsv}
OUT_TSV=${2:-mw-php-combinations.tsv}

if [ ! -f "$META_TSV" ]; then
  echo "Meta TSV '$META_TSV' not found" >&2
  exit 2
fi

echo -e "mw_version\tphp_version" > "$OUT_TSV"

# Extract observed pairs (mw in column 6, php in column 3), trim whitespace,
# ignore empty fields, deduplicate, and write sorted output.
awk -F"\t" 'NR>1 {
  mw=$6; php=$3;
  # trim
  sub(/^[ \t]+/, "", mw); sub(/[ \t]+$/, "", mw);
  sub(/^[ \t]+/, "", php); sub(/[ \t]+$/, "", php);
  if(mw!="" && php!="") print mw "\t" php;
}' "$META_TSV" | sort -u >> "$OUT_TSV"

echo "Wrote combinations to $OUT_TSV"
