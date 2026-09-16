#!/bin/bash
# Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
# Explicit network operation. Run only after authorization to use the named keychain profile.
set -euo pipefail
source "$(dirname "$0")/release_common.sh"
[[ $# -eq 4 && "$1" == --submit && "$3" == --keychain-profile ]] || die "Usage: $0 --submit /absolute/path/release.json --keychain-profile PROFILE"
RECORD="$2"; PROFILE="$4"
[[ -n "$PROFILE" ]] || die 'A preconfigured keychain profile is required.'
select_identity 'Developer ID Application'
MODE="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["mode"])' "$RECORD")"
[[ "$MODE" == distribution ]] || die 'Only a Developer ID distribution artifact can be submitted.'
PAYLOAD="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["payload"])' "$RECORD")"
ORIGINAL_DMG="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["dmg"])' "$RECORD")"
APP="$PAYLOAD/Squamifer Update.app"
OUTPUT="$(dirname "$RECORD")/Notarized-$(date +%Y%m%d-%H%M%S)"
mkdir "$OUTPUT"
python3 "$ROOT_DIR/script/validate_release.py" "$APP" --mode distribution --dmg "$ORIGINAL_DMG" > "$OUTPUT/preflight.json"
ARTIFACT_TEAM="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["team"])' "$OUTPUT/preflight.json")"
[[ "$ARTIFACT_TEAM" == "$SIGNING_TEAM" ]] || die 'Selected Developer ID team differs from the artifact.'
submit() {
  local artifact="$1" result="$2"
  xcrun notarytool submit "$artifact" --keychain-profile "$PROFILE" --wait --timeout 30m --no-progress --output-format json > "$result"
  python3 - "$result" <<'PY'
import json, sys
result = json.load(open(sys.argv[1]))
if result.get('status') != 'Accepted':
    raise SystemExit('Notarization did not return Accepted. Inspect the retained submission result and Apple log.')
PY
}
# Work on a fresh payload; retain the original unnotarized build for reproducibility.
NEW_PAYLOAD="$(mktemp -d "$HOME/Library/Caches/fr.squamifer.Update/Notarized.XXXXXX")"
ditto --norsrc --noextattr "$PAYLOAD" "$NEW_PAYLOAD"
APP="$NEW_PAYLOAD/Squamifer Update.app"
ditto -c -k --keepParent --norsrc --noextattr "$APP" "$OUTPUT/Squamifer-Update.zip"
submit "$OUTPUT/Squamifer-Update.zip" "$OUTPUT/app-submission.json"
xcrun stapler staple "$APP"
xcrun stapler validate "$APP"
python3 "$ROOT_DIR/script/validate_release.py" "$APP" --mode notarized > "$OUTPUT/app-validation.json"
printf '%s\n' 'Squamifer Update — Developer ID / notarized' 'GPL source and third-party notices are included in Documentation/Source/.' > "$NEW_PAYLOAD/Documentation/Release.txt"
DMG="$OUTPUT/$(basename "${ORIGINAL_DMG%-Unnotarized.dmg}")-Notarized.dmg"
make_dmg "$NEW_PAYLOAD" "$DMG" distribution 'Squamifer Update'
submit "$DMG" "$OUTPUT/dmg-submission.json"
xcrun stapler staple "$DMG"
python3 "$ROOT_DIR/script/validate_release.py" "$APP" --mode notarized --dmg "$DMG" > "$OUTPUT/validation.json"
(cd "$OUTPUT" && shasum -a 256 "${DMG##*/}") > "$OUTPUT/SHA256SUMS.txt"
echo "Notarized artifact: $DMG. Nothing was published."
