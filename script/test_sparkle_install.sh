#!/bin/bash
# Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
# Runs the pinned Sparkle against throwaway, non-running bundles on localhost.
set -euo pipefail
umask 077
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DATA_DIR="${SQUAMIFER_DERIVED_DATA:-$HOME/Library/Caches/fr.squamifer.Update/DerivedData}"
SPARKLE="$DATA_DIR/SourcePackages/artifacts/sparkle/Sparkle"
FRAMEWORK="$SPARKLE/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework"
PROBE_DIRECTORY="${SQUAMIFER_PROBE_DIRECTORY:-$ROOT_DIR/.build}"
mkdir -p "$PROBE_DIRECTORY"
WORK="$(mktemp -d "$PROBE_DIRECTORY/SparkleProbe.XXXXXX")"
mkdir -p "$WORK/Feed" "$WORK/Recette été" "$WORK/Harness.app/Contents/MacOS" "$WORK/Harness.app/Contents/Frameworks"
SERVER_PID=
cleanup() {
  if [[ -n "$SERVER_PID" ]]; then kill "$SERVER_PID" 2>/dev/null || true; wait "$SERVER_PID" 2>/dev/null || true; fi
  rm -f "$WORK/key"
}
trap cleanup EXIT
printf 'install' > "$WORK/scenario"
python3 "$ROOT_DIR/script/fixtures/serve.py" "$WORK" >"$WORK/server.log" 2>&1 &
SERVER_PID=$!
for attempt in {1..40}; do [[ -f "$WORK/port" ]] && break; sleep 0.1; done
PORT="$(cat "$WORK/port")"
cat > "$WORK/keygen.swift" <<'SWIFT'
import Foundation
import CryptoKit
let key = Curve25519.Signing.PrivateKey()
try Data(key.rawRepresentation.base64EncodedString().utf8).write(to: URL(fileURLWithPath: CommandLine.arguments[1]), options: .atomic)
print(key.publicKey.rawRepresentation.base64EncodedString())
SWIFT
PUBLIC_KEY="$(xcrun swift "$WORK/keygen.swift" "$WORK/key")"
printf '#include <stdio.h>\nint main(void) { return 0; }\n' > "$WORK/fixture.c"
xcrun clang "$WORK/fixture.c" -o "$WORK/Fixture"
python3 - "$WORK" "$PORT" "$PUBLIC_KEY" <<'PY'
import pathlib, plistlib, shutil, sys
root, port, key = sys.argv[1:]; root = pathlib.Path(root)
for version, name in [('1', 'Original'), ('2', 'New')]:
    app = root / name / 'Fixture.app'; (app / 'Contents/MacOS').mkdir(parents=True)
    shutil.copy2(root / 'Fixture', app / 'Contents/MacOS/Fixture')
    info = dict(CFBundleIdentifier='fr.squamifer.SparkleFixture', CFBundleName='Fixture', CFBundleExecutable='Fixture', CFBundlePackageType='APPL', CFBundleShortVersionString=version+'.0', CFBundleVersion=version, LSMinimumSystemVersion='27.0', SUFeedURL=f'http://localhost:{port}/appcast.xml', SUPublicEDKey=key, SURequireSignedFeed=True, SUVerifyUpdateBeforeExtraction=True, SUSignedFeedFailureExpirationInterval=0, SUEnableAutomaticChecks=False, SUAutomaticallyUpdate=False, SUEnableInstallerLauncherService=True)
    (app / 'Contents/Info.plist').write_bytes(plistlib.dumps(info))
info = dict(CFBundleIdentifier='fr.squamifer.SparkleProbe', CFBundleName='Sparkle Probe', CFBundleExecutable='Probe', CFBundlePackageType='APPL', CFBundleVersion='1', NSAppTransportSecurity=dict(NSExceptionDomains={'localhost': dict(NSExceptionAllowsInsecureHTTPLoads=True)}))
(root / 'Harness.app/Contents/Info.plist').write_bytes(plistlib.dumps(info))
PY
ditto "$FRAMEWORK" "$WORK/Harness.app/Contents/Frameworks/Sparkle.framework"
xcrun swiftc "$ROOT_DIR/script/fixtures/SparkleInstallProbe.swift" -F "$WORK/Harness.app/Contents/Frameworks" -framework Sparkle -Xlinker -rpath -Xlinker @executable_path/../Frameworks -o "$WORK/Harness.app/Contents/MacOS/Probe"
# The framework is official prebuilt code. The disposable harness needs the same main-only ad hoc library exception as the public package.
codesign --force --sign - --options runtime --timestamp=none --entitlements "$ROOT_DIR/config/UnsignedRelease.entitlements" "$WORK/Harness.app"
for scenario in install tampered-feed tampered-archive interrupted cancel unicode-notes; do
  python3 - "$WORK" "$scenario" <<'PYFIXTURE'
import pathlib, plistlib, sys
root = pathlib.Path(sys.argv[1])
identifier = 'fr.squamifer.SparkleFixture.' + root.name.split('.')[-1] + '.' + sys.argv[2]
for directory in ['Original', 'New']:
    path = root / directory / 'Fixture.app/Contents/Info.plist'
    info = plistlib.loads(path.read_bytes()); info['CFBundleIdentifier'] = identifier
    path.write_bytes(plistlib.dumps(info))
PYFIXTURE
  codesign --force --sign - --options runtime --timestamp=none "$WORK/Original/Fixture.app"
  codesign --force --sign - --options runtime --timestamp=none "$WORK/New/Fixture.app"
  rm -rf "$WORK/Recette été/Fixture.app"
  ditto "$WORK/Original/Fixture.app" "$WORK/Recette été/Fixture.app"
  rm -f "$WORK/Feed/Fixture.zip" "$WORK/Feed/appcast.xml" "$WORK/Feed/Fixture.html"
  ditto -c -k --keepParent "$WORK/New/Fixture.app" "$WORK/Feed/Fixture.zip"
  if [[ "$scenario" == unicode-notes ]]; then
    printf '<p>Recette SU-121 — mise à jour</p>\n' > "$WORK/Feed/Fixture.html"
  fi
  "$SPARKLE/bin/generate_appcast" --ed-key-file "$WORK/key" --maximum-deltas 0 --embed-release-notes --download-url-prefix "http://localhost:$PORT/" "$WORK/Feed"
  if [[ "$scenario" == unicode-notes ]]; then
    # A signed feed with an indented notes link exercises Sparkle's URL parsing.
    python3 - "$WORK/Feed/appcast.xml" "$PORT" <<'PYNOTES'
import pathlib, sys
path = pathlib.Path(sys.argv[1])
feed = path.read_text()
assert feed.count('</item>') == 1
link = f'<sparkle:releaseNotesLink>\n    http://localhost:{sys.argv[2]}/Fixture.html\n</sparkle:releaseNotesLink>'
path.write_text(feed.replace('</item>', link + '\n</item>'))
PYNOTES
    "$SPARKLE/bin/sign_update" --ed-key-file "$WORK/key" "$WORK/Feed/appcast.xml"
  fi
  printf '%s' "$scenario" > "$WORK/scenario"
  if [[ "$scenario" == tampered-feed ]]; then /usr/bin/sed -i '' 's/<title>2.0<\//<title>9.0<\//' "$WORK/Feed/appcast.xml"; fi
  if [[ "$scenario" == tampered-archive ]]; then printf 'tampered' >> "$WORK/Feed/Fixture.zip"; fi
  SQUAMIFER_PROBE_ROOT="$WORK" SQUAMIFER_PROBE_SCENARIO="$scenario" "$WORK/Harness.app/Contents/MacOS/Probe" >"$WORK/$scenario.log" 2>&1 || { cat "$WORK/result-$scenario.json"; echo "Evidence: $WORK"; exit 1; }
  python3 - "$WORK/result-$scenario.json" <<'PYRESULT'
import json,sys
d=json.load(open(sys.argv[1])); print(json.dumps({k:d[k] for k in ["scenario","passed","installedBuild","stages"]}))
PYRESULT
done
echo "Isolated Sparkle evidence: $WORK"
