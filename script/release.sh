#!/bin/bash
# Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
set -euo pipefail
source "$(dirname "$0")/release_common.sh"
cd "$ROOT_DIR"
MODE="${1:---check}"
case "$MODE" in
  --check)
    xcodebuild -version
    security find-identity -v -p codesigning
    echo 'Local mode requires Apple Development. Distribution mode requires Developer ID Application.'
    echo 'Release builds use the signed Squamifer GitHub feed. Notarization requires Developer ID.'
    exit 0;;
  --local) MODE=local; select_identity 'Apple Development'; LABEL=Development;;
  --distribution) MODE=distribution; select_identity 'Developer ID Application'; LABEL=Unnotarized;;
  --unsigned) MODE=unsigned; SIGNING_HASH=-; SIGNING_TEAM=; LABEL=Unnotarized;;
  *) die "Usage: $0 [--check | --local VERSION BUILD | --unsigned VERSION BUILD | --distribution VERSION BUILD]";;
esac
VERSION="${2:-}"; BUILD="${3:-}"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && "$BUILD" =~ ^[1-9][0-9]*$ ]] || die 'Supply a numeric version (e.g. 0.1.0) and positive integer build.'
[[ -z "$(git status --porcelain)" ]] || die 'Commit reviewed source changes first; the packaged source must match the build.'
COMMIT="$(git rev-parse HEAD)"
CACHE_ROOT="${SQUAMIFER_RELEASE_WORK_ROOT:-$HOME/Library/Caches/fr.squamifer.Update}"
mkdir -p "$CACHE_ROOT" "$ROOT_DIR/dist" "$ROOT_DIR/.build/logs"
WORK="$(mktemp -d "$CACHE_ROOT/Release.XXXXXX")"
STAMP="$(date +%Y%m%d-%H%M%S)-${WORK##*.}"
OUTPUT="$ROOT_DIR/dist/$VERSION-$BUILD-$LABEL-$STAMP"
mkdir -p "$OUTPUT"
ARCHIVE="$WORK/Squamifer Update.xcarchive"
DATA_DIR="${SQUAMIFER_RELEASE_DERIVED_DATA:-$CACHE_ROOT/ReleaseDerivedData}"
LOG="$ROOT_DIR/.build/logs/release-$STAMP.log"
SIGNING_OPTIONS=("CODE_SIGN_IDENTITY=$SIGNING_HASH" "DEVELOPMENT_TEAM=$SIGNING_TEAM" CODE_SIGN_STYLE=Manual)
if [[ "$MODE" == unsigned ]]; then SIGNING_OPTIONS+=(CODE_SIGNING_ALLOWED=NO); fi
if ! xcodebuild -project SquamiferUpdate.xcodeproj -scheme 'Squamifer Update' -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath "$DATA_DIR" -archivePath "$ARCHIVE" \
  ARCHS=arm64 ONLY_ACTIVE_ARCH=NO ENABLE_DEBUG_DYLIB=NO CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
  "MARKETING_VERSION=$VERSION" "CURRENT_PROJECT_VERSION=$BUILD" \
  "${SIGNING_OPTIONS[@]}" \
  -onlyUsePackageVersionsFromResolvedFile archive >"$LOG" 2>&1; then
  tail -70 "$LOG" >&2; die "Archive failed. Full log: $LOG"
fi
APP="$ARCHIVE/Products/Applications/Squamifer Update.app"
python3 - "$APP" "$COMMIT" "$VERSION" "$BUILD" "$MODE" <<'PY'
import json, pathlib, subprocess, sys
app, commit, version, build, mode = sys.argv[1:]
manifest = dict(commit=commit, configuration='Release', version=version, build=build,
                signing={'local': 'development-local', 'unsigned': 'ad-hoc-unnotarized'}.get(mode, 'developer-id'),
                xcode=subprocess.check_output(['xcodebuild', '-version'], text=True).strip(),
                selfUpdateEnabled=True)
(pathlib.Path(app) / 'Contents/Resources/ReleaseManifest.json').write_text(json.dumps(manifest, indent=2) + '\n')
PY
sign_app "$APP" "$MODE"
python3 "$ROOT_DIR/script/validate_release.py" "$APP" --mode "$MODE" > "$OUTPUT/archive-validation.json"
PAYLOAD="$WORK/Payload"
mkdir -p "$PAYLOAD/Documentation/Source"
ditto --norsrc --noextattr "$APP" "$PAYLOAD/Squamifer Update.app"
ln -s /Applications "$PAYLOAD/Applications"
cp -X LICENSE.md docs/LEGAL.md licenses/Sparkle-LICENSE "$PAYLOAD/Documentation/"
cp -X docs/INSTALLATION.txt "$PAYLOAD/Documentation/Installation.txt"
git archive --format=zip --prefix=SquamiferUpdate/ --output="$PAYLOAD/Documentation/Source/SquamiferUpdate-$COMMIT.zip" "$COMMIT"
SPARKLE_CHECKOUT="$DATA_DIR/SourcePackages/checkouts/Sparkle"
SPARKLE_REVISION="$(python3 -c 'import json; print(json.load(open("SquamiferUpdate.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"))["pins"][0]["state"]["revision"])')"
[[ "$(git -C "$SPARKLE_CHECKOUT" rev-parse HEAD)" == "$SPARKLE_REVISION" ]] || die 'Unexpected Sparkle source revision'
git -C "$SPARKLE_CHECKOUT" archive --format=zip --prefix=Sparkle/ --output="$PAYLOAD/Documentation/Source/Sparkle-$SPARKLE_REVISION.zip" "$SPARKLE_REVISION"
printf '%s\n' "Squamifer Update $VERSION ($BUILD) — $LABEL" "Source commit: $COMMIT" \
  'This package has not been notarized. Do not treat local validation as distribution approval.' \
  'GPL source, build scripts and third-party source/notices are included in Documentation/Source/.' > "$PAYLOAD/Documentation/Release.txt"
DMG="$OUTPUT/Squamifer-Update-$VERSION-$BUILD-$LABEL.dmg"
make_dmg "$PAYLOAD" "$DMG" "$MODE" "Squamifer Update"
python3 "$ROOT_DIR/script/validate_release.py" "$PAYLOAD/Squamifer Update.app" --mode "$MODE" --dmg "$DMG" > "$OUTPUT/validation.json"
(cd "$OUTPUT" && shasum -a 256 "${DMG##*/}") > "$OUTPUT/SHA256SUMS.txt"
python3 - "$OUTPUT" "$ARCHIVE" "$PAYLOAD" "$DMG" "$MODE" "$COMMIT" "$VERSION" "$BUILD" "$LOG" <<'PY'
import json, pathlib, sys
output, archive, payload, dmg, mode, commit, version, build, log = sys.argv[1:]
record = dict(archive=archive, payload=payload, dmg=dmg, mode=mode, commit=commit, version=version, build=build, log=log)
(pathlib.Path(output) / 'release.json').write_text(json.dumps(record, indent=2) + '\n')
PY
echo "Release archive: $ARCHIVE"
echo "Local artifacts and evidence: $OUTPUT"
echo "Signing mode: $MODE. No notarization submitted; no publication performed."
