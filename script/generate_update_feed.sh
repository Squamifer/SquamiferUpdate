#!/bin/bash
# Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
# Signs an app-only archive and the feed with the dedicated key in the login Keychain.
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP="${1:?App bundle required}"; OUTPUT="${2:?Output directory required}"
DATA_DIR="${SQUAMIFER_RELEASE_DERIVED_DATA:-$HOME/Library/Caches/fr.squamifer.Update/ReleaseDerivedData}"
SPARKLE="$DATA_DIR/SourcePackages/artifacts/sparkle/Sparkle"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || exit 2
EXPECTED_KEY="$(/usr/libexec/PlistBuddy -c 'Print :SUPublicEDKey' "$APP/Contents/Info.plist")"
[[ "$("$SPARKLE/bin/generate_keys" --account fr.squamifer.Update -p)" == "$EXPECTED_KEY" ]] || { echo 'Signing key mismatch' >&2; exit 1; }
WORK="$(mktemp -d "${TMPDIR:-/tmp}/SquamiferFeed.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
NAME="Squamifer-Update-$VERSION.zip"
ditto --norsrc --noextattr -c -k --keepParent "$APP" "$WORK/$NAME"
cp "$ROOT_DIR/docs/release-notes-$VERSION.html" "$WORK/${NAME%.zip}.html"
"$SPARKLE/bin/generate_appcast" --account fr.squamifer.Update --maximum-deltas 0 --embed-release-notes \
  --download-url-prefix "https://github.com/Squamifer/SquamiferUpdate/releases/download/v$VERSION/" \
  --full-release-notes-url "https://github.com/Squamifer/SquamiferUpdate/releases/tag/v$VERSION" \
  --link 'https://squamifer.fr' "$WORK"
"$SPARKLE/bin/sign_update" --account fr.squamifer.Update --verify "$WORK/appcast.xml"
SIGNATURE="$(python3 - "$WORK/appcast.xml" "$VERSION" "$NAME" <<'PY'
import sys, xml.etree.ElementTree as ET
root = ET.parse(sys.argv[1]).getroot()
items = root.findall('./channel/item')
assert len(items) == 1
item = items[0]; enclosure = item.find('enclosure')
ns = '{http://www.andymatuschak.org/xml-namespaces/sparkle}'
assert item.findtext(ns+'shortVersionString') == sys.argv[2]
assert enclosure.get('url') == f'https://github.com/Squamifer/SquamiferUpdate/releases/download/v{sys.argv[2]}/{sys.argv[3]}'
print(enclosure.get(ns+'edSignature'))
PY
)"
"$SPARKLE/bin/sign_update" --account fr.squamifer.Update --verify "$WORK/$NAME" "$SIGNATURE"
[[ ! -e "$OUTPUT/$NAME" && ! -e "$OUTPUT/appcast.xml" ]] || { echo 'Refusing to overwrite signed artifacts' >&2; exit 1; }
cp -X "$WORK/$NAME" "$WORK/appcast.xml" "$OUTPUT/"
echo "Signed update archive and feed: $OUTPUT"
