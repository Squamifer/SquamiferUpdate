#!/bin/bash
# Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
set -euo pipefail
PLIST="$TARGET_BUILD_DIR/$CONTENTS_FOLDER_PATH/Library/LaunchDaemons/fr.squamifer.Update.UpdateInstaller.plist"
if [[ -f "$PLIST" && "${DEVELOPMENT_TEAM:-}" =~ ^[A-Z0-9]{10}$ ]]; then
  /usr/libexec/PlistBuddy -c "Delete :SpawnConstraint:team-identifier" "$PLIST" 2>/dev/null || true
  /usr/libexec/PlistBuddy -c "Add :SpawnConstraint:team-identifier string $DEVELOPMENT_TEAM" "$PLIST"
fi
RESOURCES="$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH"
mkdir -p "$RESOURCES"
cp -X "$SRCROOT/LICENSE.md" "$RESOURCES/LICENSE.md"
cp -X "$SRCROOT/docs/LEGAL.md" "$RESOURCES/LEGAL.md"
cp -X "$SRCROOT/licenses/Sparkle-LICENSE" "$RESOURCES/Sparkle-LICENSE"
