.PHONY: fetch-wikibase-tags fetch help

# Output file (override on the command line):
OUTPUT ?= wikibase-tags.txt

# Commands (can override if you need a proxy or specific path):
CURL ?= curl
JQ ?= jq

fetch-wikibase-tags:
	@echo "Fetching Wikibase tags to $(OUTPUT)..."
	@$(CURL) -s "https://hub.docker.com/v2/repositories/wikibase/wikibase/tags/?page_size=10000" | $(JQ) -r '.results[].name' > $(OUTPUT)
	@echo "Saved to $(OUTPUT)."

fetch: fetch-wikibase-tags

help:
	@echo "Usage: make fetch-wikibase-tags OUTPUT=filename"
	@echo "Requires: `curl` and `jq` to be installed and available on PATH."


# --- digest mapping -------------------------------------------------
# Default tag list (created by fetch-wikibase-tags)
TAG_FILE ?= wikibase-tags.txt
# Output files for digest mapping
DIGEST_TSV ?= wikibase-digest-tags.tsv
DIGEST_JSON ?= wikibase-digest-to-tags.json
# Script to perform the mapping
SCRIPT ?= scripts/map-digests.sh

.PHONY: map-digests
map-digests: $(TAG_FILE)
	@echo "Mapping digests for tags listed in $(TAG_FILE)..."
	@bash $(SCRIPT) $(TAG_FILE) $(DIGEST_TSV) $(DIGEST_JSON)
	@echo "Wrote $(DIGEST_TSV) and $(DIGEST_JSON)."

.PHONY: extract-meta
EXTRACT_SCRIPT ?= scripts/extract-meta.sh
META_TSV ?= wikibase-digest-meta.tsv

extract-meta: $(DIGEST_JSON)
	@echo "Extracting metadata for each unique digest (this will pull images)..."
	@bash $(EXTRACT_SCRIPT) $(DIGEST_JSON) $(META_TSV)
	@echo "Wrote $(META_TSV)."

.PHONY: mw-php-combinations
MW_PHP_SCRIPT ?= scripts/mw-php-combinations.sh
MW_PHP_TSV ?= mw-php-combinations.tsv

mw-php-combinations: $(META_TSV)
	@echo "Generating MW x PHP combinations from $(META_TSV)..."
	@bash $(MW_PHP_SCRIPT) $(META_TSV) $(MW_PHP_TSV)
	@echo "Wrote $(MW_PHP_TSV)."

.PHONY: scan-mariadb-head
SCAN_MARIADB_SCRIPT ?= scripts/scan-mariadb-versions.sh
MARIADB_HEAD ?= mariadb-versions-head.txt

scan-mariadb-head:
	@echo "Cloning HEAD of wmde/wikibase-release-pipeline and scanning for mariadb image versions..."
	@bash $(SCAN_MARIADB_SCRIPT) https://github.com/wmde/wikibase-release-pipeline.git $(MARIADB_HEAD)
	@echo "Wrote $(MARIADB_HEAD)."

.PHONY: scan-mariadb-history
SCAN_MARIADB_HISTORY_SCRIPT ?= scripts/scan-mariadb-versions-history.sh
MARIADB_HISTORY ?= mariadb-versions-history.txt

scan-mariadb-history:
	@echo "Cloning full history of wmde/wikibase-release-pipeline and scanning all commits for mariadb image versions..."
	@bash $(SCAN_MARIADB_HISTORY_SCRIPT) https://github.com/wmde/wikibase-release-pipeline.git $(MARIADB_HISTORY)
	@echo "Wrote $(MARIADB_HISTORY)."

