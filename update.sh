#!/usr/bin/env bash
# Points sources.json at the newest Ladybird release in upstream's release list.
# Prints the old and new version (equal when nothing is newer). Needs curl and jq.
#
# It stops with an error on anything unexpected: another manifest format, no x86_64 AppImage,
# or a download URL outside download.ladybird.org. A bad release never gets pinned.
set -euo pipefail
cd "$(dirname "$0")"

manifest=${LADYBIRD_MANIFEST:-https://download.ladybird.org/releases.json}
json=$(curl -fsS --retry 3 "$manifest")

format=$(jq -r '.format' <<<"$json")
[ "$format" = 1 ] || { echo "update.sh: manifest format is $format, expected 1" >&2; exit 2; }

# Newest by publish date, not by position in the list.
release=$(jq -c '.releases | max_by(.published)' <<<"$json")
version=$(jq -r '.version' <<<"$release")

entry=$(jq -c '[.downloads[]
  | select(.platform == "Linux" and .architecture == "x86_64" and (.name | endswith(".AppImage")))]' <<<"$release")
[ "$(jq length <<<"$entry")" = 1 ] \
  || { echo "update.sh: $version has no single x86_64 Linux AppImage" >&2; exit 2; }

url=$(jq -r '.[0].url' <<<"$entry")
sha256=$(jq -r '.[0].sha256' <<<"$entry")
[[ $url == https://download.ladybird.org/* ]] \
  || { echo "update.sh: unexpected download host: $url" >&2; exit 2; }
[[ $sha256 =~ ^[0-9a-f]{64}$ ]] \
  || { echo "update.sh: malformed sha256: $sha256" >&2; exit 2; }

old=$(jq -r '.version' sources.json)
jq -n --arg version "$version" --arg url "$url" --arg sha256 "$sha256" \
  '{version: $version, url: $url, sha256: $sha256}' > sources.json.new
mv sources.json.new sources.json
echo "$old $version"
