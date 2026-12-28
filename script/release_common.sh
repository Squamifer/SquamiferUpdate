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
  if [[ "$mode" == local || "$mode" == unsigned ]]; then args+=(--timestamp=none); else args+=(--timestamp); fi
  # Sign the pinned Sparkle framework inside out and preserve its downloader sandbox entitlements.
  codesign "${args[@]}" "$framework/Versions/B/XPCServices/Installer.xpc"
  codesign "${args[@]}" --preserve-metadata=entitlements "$framework/Versions/B/XPCServices/Downloader.xpc"
  codesign "${args[@]}" "$framework/Versions/B/Autoupdate"
  codesign "${args[@]}" "$framework/Versions/B/Updater.app"
  codesign "${args[@]}" "$framework"
  if [[ "$mode" == unsigned ]]; then
    # No authenticated team exists in this mode. Omit the inactive privileged service entirely.
    rm -f "$app/Contents/Library/HelperTools/SquamiferUpdateUpdateInstaller" "$app/Contents/Library/LaunchDaemons/fr.squamifer.Update.UpdateInstaller.plist"
    # macOS starts such a copy for an App Intent, then refuses its connection: Shortcuts and Spotlight would wait in vain.
    rm -rf "$app/Contents/Resources/Metadata.appintents"
  else
    codesign "${args[@]}" --identifier fr.squamifer.Update.UpdateInstaller "$app/Contents/Library/HelperTools/SquamiferUpdateUpdateInstaller"
  fi
  local app_entitlements="$ROOT_DIR/SquamiferUpdate/Resources/SquamiferUpdate.entitlements"
  if [[ "$mode" == unsigned ]]; then app_entitlements="$ROOT_DIR/config/UnsignedRelease.entitlements"; fi
  codesign "${args[@]}" --entitlements "$app_entitlements" "$app"
  codesign --verify --deep --strict --verbose=2 "$app"
}
make_dmg() (
  local payload="$1" output="$2" mode="$3" label="$4"
  [[ ! -e "$output" ]] || die "Refusing to overwrite $output"
  local python="${SQUAMIFER_RELEASE_PYTHON:-$ROOT_DIR/.local/dmg-tools/bin/python}"
  [[ -x "$python" ]] || die 'Create .local/dmg-tools with Python 3.10+ and install script/requirements-release.txt first.'
  "$python" -c 'import ds_store, mac_alias'
  local temporary mounted version
  temporary="$(mktemp -d "${TMPDIR:-/tmp}/SquamiferDMG.XXXXXX")"
  mounted="$temporary/mount"
  dmg_build_temp="$temporary"
  dmg_build_mountpoint="$mounted"
  cleanup_dmg() {
    if mount | /usr/bin/grep -Fq " on $dmg_build_mountpoint ("; then diskutil eject "$dmg_build_mountpoint" >/dev/null || return 1; fi
    rm -rf "$dmg_build_temp"
  }
  trap cleanup_dmg EXIT
  version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$payload/Squamifer Update.app/Contents/Info.plist")"
  xcrun swift "$ROOT_DIR/script/generate_dmg_artwork.swift" "$temporary/artwork" "$version"
  mkdir -p "$payload/.background" "$mounted"
  tiffutil -cathidpicheck "$temporary/artwork/background.png" "$temporary/artwork/background@2x.png" -out "$payload/.background/background.tiff"
  diskutil image create from --format UDSB --volumeName "$label" "$payload" "$temporary/installer.sparsebundle"
  diskutil image attach --nobrowse --mountPoint "$mounted" "$temporary/installer.sparsebundle" >/dev/null
  "$python" "$ROOT_DIR/script/dmg_layout.py" "$mounted"
  if [[ -f "$mounted/Squamifer Update.app/Contents/Resources/App.icns" ]]; then
    cp -X "$mounted/Squamifer Update.app/Contents/Resources/App.icns" "$mounted/.VolumeIcon.icns"
    xcrun SetFile -a C "$mounted"
  fi
  diskutil eject "$mounted" >/dev/null
  diskutil image create from --format UDZO "$temporary/installer.sparsebundle" "$output"
  if [[ "$mode" == local || "$mode" == unsigned ]]; then
    codesign --force --sign "$SIGNING_HASH" --timestamp=none "$output"
  else
    codesign --force --sign "$SIGNING_HASH" --timestamp "$output"
  fi
  codesign --verify --strict "$output"
  hdiutil verify "$output"
)
