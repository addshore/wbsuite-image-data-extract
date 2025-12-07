#!/usr/bin/env bash
set -uo pipefail

# Usage: extract-meta.sh DIGEST_JSON OUTPUT_TSV
# DIGEST_JSON: mapping digest -> [tags] (created by map-digests)
# OUTPUT_TSV: TSV with header: digest\ttags\tphp_version\twikidiff2_version\ticu_version\tmw_version

DIGEST_JSON=${1:-wikibase-digest-to-tags.json}
OUT_TSV=${2:-wikibase-digest-meta.tsv}

command -v docker >/dev/null 2>&1 || { echo "docker is required" >&2; exit 2; }
command -v jq >/dev/null 2>&1 || { echo "jq is required" >&2; exit 2; }

if [ ! -f "$DIGEST_JSON" ]; then
  echo "Digest JSON '$DIGEST_JSON' not found" >&2
  exit 3
fi

echo -e "digest\ttags\tphp_version\twikidiff2_version\ticu_version\tmw_version" > "$OUT_TSV"

# Iterate over digests
jq -r 'to_entries[] | "\(.key)\t\(.value | join(","))"' "$DIGEST_JSON" | while IFS=$'\t' read -r digest tags; do
  echo "Processing $digest (tags: $tags)" >&2
  image_ref="wikibase/wikibase@${digest}"

  # Pull image (docker run will pull automatically, but pulling first gives clearer errors)
  if ! docker pull "$image_ref" >/dev/null 2>&1; then
    echo "Warning: failed to pull $image_ref, attempting run which may auto-pull" >&2
  fi

  # Helper to run a command in the image and return trimmed output or empty on failure
  run_in_image() {
    local entrypoint="$1"; shift
    local args=("$@")
    # Run non-interactive; capture stdout only
    out=$(docker run --rm --entrypoint "$entrypoint" "$image_ref" "${args[@]}" 2>/dev/null || true)
    # Trim whitespace and newline
    echo "$out" | tr -d '\r' | awk '{$1=$1;print}'
  }

  # Extract fields, allow empty values on errors
  php_version=$(run_in_image php -r 'echo PHP_VERSION;') || php_version=""
  wikidiff2_version=$(run_in_image php -r 'echo (function_exists("phpversion") ? phpversion("wikidiff2") : "");') || wikidiff2_version=""
  icu_version=$(run_in_image php -r 'echo (defined("INTL_ICU_VERSION") ? INTL_ICU_VERSION : "");') || icu_version=""
  # MW_VERSION: cat the defines file and extract like earlier approach
  # Try Modern: defines constant in includes/Defines.php
  mw_version=$(docker run --rm --entrypoint cat "$image_ref" includes/Defines.php 2>/dev/null | grep -m1 "MW_VERSION" | awk -F"'" '{print $4}' || true)
  mw_version=$(echo "$mw_version" | tr -d '\r' | awk '{$1=$1;print}')

  # If not found, older MediaWiki versions set $wgVersion in DefaultSettings.php
  if [ -z "$mw_version" ]; then
    mw_version=$(docker run --rm --entrypoint cat "$image_ref" includes/DefaultSettings.php 2>/dev/null | sed -n "s/.*\$wgVersion *= *'\([^']\+\)'.*/\1/p" || true)
    mw_version=$(echo "$mw_version" | tr -d '\r' | awk '{$1=$1;print}')
  fi

  # Also try the common /var/www/html/includes path if still not found
  if [ -z "$mw_version" ]; then
    mw_version=$(docker run --rm --entrypoint cat "$image_ref" /var/www/html/includes/DefaultSettings.php 2>/dev/null | sed -n "s/.*\$wgVersion *= *'\([^']\+\)'.*/\1/p" || true)
    mw_version=$(echo "$mw_version" | tr -d '\r' | awk '{$1=$1;print}')
  fi

  # Fallback to empty strings if null
  php_version=${php_version:-}
  wikidiff2_version=${wikidiff2_version:-}
  icu_version=${icu_version:-}
  mw_version=${mw_version:-}

  # Escape any tabs/newlines in fields by replacing with space
  safe_tags=$(echo "$tags" | tr '\t\n' '  ')
  safe_php=$(echo "$php_version" | tr '\t\n' '  ')
  safe_wikidiff2=$(echo "$wikidiff2_version" | tr '\t\n' '  ')
  safe_icu=$(echo "$icu_version" | tr '\t\n' '  ')
  safe_mw=$(echo "$mw_version" | tr '\t\n' '  ')

  printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$digest" "$safe_tags" "$safe_php" "$safe_wikidiff2" "$safe_icu" "$safe_mw" >> "$OUT_TSV"
done

echo "Wrote $OUT_TSV"

exit 0
