#!/bin/bash
# Download one pack release of zoog136-hash/twm (resource parts + add-ons) and
# extract it with the fail-closed checks of tools/ci_source523_pack.py.
#   ci_fetch_pack.sh <release tag> <output dir>     (needs GH_TOKEN)
set -euo pipefail
release=$1; output=$2
repo=${PACK_REPO:-zoog136-hash/twm}
# One release asset, retried with backoff on a dropped connection or a
# short file (the CDN resets long transfers now and then).
fetch_asset() {
  local id=$1 size=$2 target=$3 attempt
  for attempt in 1 2 3 4 5; do
    if gh api "repos/$repo/releases/assets/$id" -H 'Accept: application/octet-stream' > "$target" \
        && [ "$(stat -c %s "$target")" = "$size" ]; then return 0; fi
    echo "PACK_ASSET_RETRY $id attempt $attempt" >&2
    sleep $((attempt * 10))
  done
  return 1
}
zips="$(mktemp -d)"
gh api "repos/$repo/releases/tags/$release" \
  --jq '.assets[] | select(.name | test("^twilight523-(resources-[0-9]+of[0-9]+|addon-[a-z0-9-]+)\\.zip$")) | "\(.id) \(.size) \(.name)"' > "$zips/assets.txt"
awk '{s+=$2} END {printf "PACK_ASSETS %d files, %.2f GB\n", NR, s/1e9}' "$zips/assets.txt"
test -s "$zips/assets.txt"
mkdir -p "$zips/z"
while read -r id size name; do
  fetch_asset "$id" "$size" "$zips/z/$name"
done < "$zips/assets.txt"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
python3 "$here/ci_source523_pack.py" --zips "$zips/z" --output "$output"
rm -rf "$zips"
du -sh "$output"
