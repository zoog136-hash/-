#!/bin/bash
# Download a cooked actor pack release, accept only parts whose SHA-256 is
# pinned in scripts/boot/cooked_actor_pins.gd, and extract it so that
# <output>/<FORMAT_TAG>/ exists (the --twilight-cooked-actors=<output> root).
#   ci_fetch_cooked.sh <release tag> <output dir>     (needs GH_TOKEN)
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
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
work="$(mktemp -d)"
gh api "repos/$repo/releases/tags/$release" \
  --jq '.assets[] | select(.name | test("^twilight523-cooked-[0-9]+of[0-9]+\\.zip$")) | "\(.id) \(.size) \(.name)"' > "$work/assets.txt" \
  || { echo "::error title=Pack release::cannot read release $release of $repo. Twm is private: add a TWM_READ_TOKEN repository secret (fine-grained token, Twm Contents read-only)" >&2; exit 1; }
test -s "$work/assets.txt"
while read -r id size name; do
  fetch_asset "$id" "$size" "$work/$name"
  sha="$(sha256sum "$work/$name" | cut -d' ' -f1)"
  grep -q "\"$sha\": \[[0-9]*, [0-9]*, \"$name\"\]" "$here/scripts/boot/cooked_actor_pins.gd" || { echo "COOKED_PART_NOT_PINNED $name" >&2; exit 3; }
  (cd "$work" && unzip -qo "$name" && rm -f "$name")
done < "$work/assets.txt"
mkdir -p "$(dirname "$output")"
mv "$work/source523/cooked" "$output"
rm -rf "$work"
du -sh "$output"
