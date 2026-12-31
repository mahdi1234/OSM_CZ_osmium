#!/bin/bash
# Fetch the Czech extract, falling back to mirrors, then cut out our regions.
set -euo pipefail

ROUNDS=${ROUNDS:-4}
WAIT=${WAIT:-60}          # seconds before round 2; doubles each round
MIN_SIZE=${MIN_SIZE:-500000000}

if [ -n "${SOURCES:-}" ]; then
  read -ra urls <<< "$SOURCES"
else
  urls=(
    https://download.geofabrik.de/europe/czech-republic/czech-republic-latest.osm.pbf
    "https://osm.fit.vut.cz/extracts/czech_republic/czech_republic-$(date -u -d yesterday +%F).osm.pbf"
    https://download.openstreetmap.fr/extracts/europe/czech_republic-latest.osm.pbf
  )
fi

fetch() {
  rm -f extract.pbf
  curl -fL --silent --show-error --connect-timeout 20 \
    --speed-limit 100000 --speed-time 60 --max-time 1800 \
    -o extract.pbf "$1" || return 1
  # Reject HTML error pages and other non-PBF answers
  [ "$(stat -c %s extract.pbf)" -ge "$MIN_SIZE" ] || { echo "file too small" >&2; return 1; }
  osmium fileinfo extract.pbf > /dev/null
}

download() {
  local round url
  for ((round = 1; round <= ROUNDS; round++)); do
    for url in "${urls[@]}"; do
      echo "Round $round: $url"
      if fetch "$url"; then echo "Downloaded from $url"; return 0; fi
      echo "::warning::Download failed: $url"
    done
    if ((round < ROUNDS)); then
      echo "All sources failed, waiting ${WAIT}s"
      sleep "$WAIT"; WAIT=$((WAIT * 2))
    fi
  done
  echo "::error::No source worked after $ROUNDS rounds"
  return 1
}

download
osmium extract -p czech_republic.geojson extract.pbf --overwrite -o czech-republic-latest.osm.pbf
osmium extract -p brno.geojson extract.pbf --overwrite -o brno-latest.osm.pbf
osmium extract -p praha.geojson extract.pbf --overwrite -o praha-latest.osm.pbf
