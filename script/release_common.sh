#!/bin/bash
# Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
# Sourced by release scripts. Never obtains credentials or enables provisioning.
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
die() { echo "$*" >&2; exit 1; }
select_identity() {
  local kind="$1" line name
  line="$(security find-identity -v -p codesigning | awk -v kind="$kind" -v hash="${SQUAMIFER_SIGNING_IDENTITY:-}" 'index($0,kind ":") && (hash == "" || $2 == hash) {print; exit}')"
  [[ -n "$line" ]] || die "No local $kind identity. No credentials or remote provisioning were requested."
  SIGNING_HASH="$(echo "$line" | awk '{print $2}')"
  name="$(echo "$line" | sed -E 's/^[^"]*"([^"]*)".*/\1/')"
  SIGNING_TEAM="$(security find-certificate -c "$name" -p | openssl x509 -noout -subject -nameopt sep_multiline | awk -F= '/^[[:space:]]*OU=/{gsub(/[[:space:]]/,"",$2); print $2; exit}')"
  [[ "$SIGNING_HASH" =~ ^[A-Fa-f0-9]{40}$ && "$SIGNING_TEAM" =~ ^[A-Z0-9]{10}$ ]] || die 'Invalid signing identity/team.'
}
sign_app() {
  local app="$1" mode="$2" framework="$1/Contents/Frameworks/Sparkle.framework"
  local args=(--force --sign "$SIGNING_HASH" --options runtime)
  if [[ "$mode" == local ]]; then args+=(--timestamp=none); else args+=(--timestamp); fi
  # Sparkle 2.9.6 prebuilt nested code must be signed inside out. Preserve its sandbox entitlements.
  codesign "${args[@]}" "$framework/Versions/B/XPCServices/Installer.xpc"
  codesign "${args[@]}" --preserve-metadata=entitlements "$framework/Versions/B/XPCServices/Downloader.xpc"
  codesign "${args[@]}" "$framework/Versions/B/Autoupdate"
  codesign "${args[@]}" "$framework/Versions/B/Updater.app"
  codesign "${args[@]}" "$framework"
  codesign "${args[@]}" --identifier fr.squamifer.Update.UpdateInstaller "$app/Contents/Library/HelperTools/SquamiferUpdateUpdateInstaller"
  codesign "${args[@]}" --entitlements "$ROOT_DIR/SquamiferUpdate/Resources/SquamiferUpdate.entitlements" "$app"
  codesign --verify --deep --strict --verbose=2 "$app"
}
make_dmg() {
  local payload="$1" output="$2" mode="$3" label="$4"
  [[ ! -e "$output" ]] || die "Refusing to overwrite $output"
  hdiutil create -fs HFS+ -format UDZO -volname "$label" -srcfolder "$payload" "$output"
  if [[ "$mode" == local ]]; then
    codesign --force --sign "$SIGNING_HASH" --timestamp=none "$output"
  else
    codesign --force --sign "$SIGNING_HASH" --timestamp "$output"
  fi
  codesign --verify --strict "$output"
  hdiutil verify "$output"
}
