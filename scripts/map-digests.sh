#!/usr/bin/env bash
set -euo pipefail

# Usage: map-digests.sh TAG_FILE OUTPUT_TSV OUTPUT_JSON
# Reads a list of tags (one per line) and queries Docker Hub for each tag's
# images, extracting image digest(s). Produces a TSV of `digest\ttag` pairs
# and a JSON file mapping digest -> [tags].

TAG_FILE=${1:-wikibase-tags.txt}
OUT_TSV=${2:-wikibase-digest-tags.tsv}
OUT_JSON=${3:-wikibase-digest-to-tags.json}

command -v curl >/dev/null 2>&1 || { echo "curl is required" >&2; exit 2; }
command -v jq >/dev/null 2>&1 || { echo "jq is required" >&2; exit 2; }

if [ ! -f "$TAG_FILE" ]; then
  echo "Tag file '$TAG_FILE' not found" >&2
  exit 3
fi

TMP=$(mktemp)
trap 'rm -f "$TMP"' EXIT

echo "Querying Docker Hub for each tag (this may take a while)..."

while IFS= read -r tag || [ -n "$tag" ]; do
  tag="$(echo "$tag" | tr -d '\r')"
  [ -z "$tag" ] && continue
  # Fetch tag metadata; the 'images' array contains digests per-architecture
  # Use the tags endpoint for a single tag
  resp=$(curl -s "https://hub.docker.com/v2/repositories/wikibase/wikibase/tags/${tag}")
  # If the tag is not found, skip
  if [ -z "$resp" ] || echo "$resp" | jq -e . >/dev/null 2>&1; then
    # Extract digests; there may be multiple per tag (different architectures)
    echo "$resp" | jq -r '.images[]?.digest' 2>/dev/null | while IFS= read -r digest; do
      [ -z "$digest" ] && continue
      printf '%s\t%s\n' "$digest" "$tag" >> "$TMP"
    done
  else
    # If response isn't valid JSON, print a warning and skip
    echo "Warning: invalid JSON for tag '$tag'" >&2
  fi
done < "$TAG_FILE"

# Deduplicate pairs and write TSV
sort -u "$TMP" > "$OUT_TSV"

# Convert TSV to JSON mapping digest -> [tags]
# Build small JSON objects then group with jq
awk -F'\t' '{printf("{\"digest\":\"%s\",\"tag\":\"%s\"}\n", $1, $2)}' "$OUT_TSV" | \
  jq -s 'group_by(.digest) | map({(.[0].digest): map(.tag)}) | add' > "$OUT_JSON"

echo "Done: $(wc -l < "$OUT_TSV") digest->tag pairs; unique digests: $(jq 'keys | length' "$OUT_JSON")"

exit 0
