#!/bin/bash
# Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"
MODE="${1:-run}"
case "$MODE" in run|--verify|--logs|--telemetry|--debug|--build|--test|--preview-ui|--preview-history) ;; *) echo "Usage: $0 [--verify|--logs|--telemetry|--debug|--build|--test|--preview-ui|--preview-history]" >&2; exit 2;; esac
APP_NAME="Squamifer Update"
DATA_DIR="${SQUAMIFER_DERIVED_DATA:-$HOME/Library/Caches/fr.squamifer.Update/DerivedData}"
APP_BUNDLE="$DATA_DIR/Build/Products/Debug/$APP_NAME.app"
mkdir -p .build/logs .local

# Query local certificates only. No provisioning, remote credentials, or guessed team.
IDENTITY_LINE="$(security find-identity -v -p codesigning | /usr/bin/awk '/Apple Development:/{print; exit}')"
SIGNING_ARGS=(CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= CODE_SIGN_STYLE=Manual)
if [[ -n "$IDENTITY_LINE" ]]; then
  IDENTITY_HASH="$(echo "$IDENTITY_LINE" | /usr/bin/awk '{print $2}')"
  IDENTITY_NAME="$(echo "$IDENTITY_LINE" | /usr/bin/sed -E 's/^[^"]*"([^"]*)".*/\1/')"
  SIGNING_TEAM="$(security find-certificate -c "$IDENTITY_NAME" -p | /usr/bin/openssl x509 -noout -subject -nameopt sep_multiline | /usr/bin/awk -F= '/^[[:space:]]*OU=/{gsub(/[[:space:]]/,"",$2); print $2; exit}')"
  if [[ "$SIGNING_TEAM" =~ ^[A-Z0-9]{10}$ ]]; then
    SIGNING_ARGS=("CODE_SIGN_IDENTITY=$IDENTITY_HASH" "DEVELOPMENT_TEAM=$SIGNING_TEAM" CODE_SIGN_STYLE=Manual)
  fi
fi
printf '%s\n' "// Generated from local keychain; not for distribution." "CODE_SIGN_IDENTITY = ${SIGNING_ARGS[0]#*=}" "DEVELOPMENT_TEAM = ${SIGNING_ARGS[1]#*=}" "CODE_SIGN_STYLE = Manual" > .local/Signing.xcconfig

# Only stop the fork. Never stop upstream Latest or any application being scanned.
if [[ "$MODE" != --build ]]; then /usr/bin/pkill -x "$APP_NAME" >/dev/null 2>&1 || true; fi
ACTION=build
EXTRA_ARGS=(-parallel-testing-enabled NO)
if [[ "$MODE" == --test ]]; then
  ACTION=test
  RESULT_BUNDLE="$ROOT_DIR/.build/Test-$(date +%Y%m%d-%H%M%S).xcresult"
  EXTRA_ARGS=(-resultBundlePath "$RESULT_BUNDLE" -parallel-testing-enabled NO)
fi
LOG_FILE="$ROOT_DIR/.build/logs/$ACTION-$(date +%Y%m%d-%H%M%S).log"
if ! xcodebuild -project SquamiferUpdate.xcodeproj -scheme "Squamifer Update" -configuration Debug \
    -destination "platform=macOS,arch=$(uname -m)" -derivedDataPath "$DATA_DIR" \
    "${SIGNING_ARGS[@]}" "${EXTRA_ARGS[@]}" "$ACTION" >"$LOG_FILE" 2>&1; then
  /usr/bin/grep -n -A4 -B2 -E "error:|failed|detritus" "$LOG_FILE" | tail -60 >&2 || tail -30 "$LOG_FILE" >&2
  echo "Full log: $LOG_FILE" >&2
  exit 1
fi
echo "Build succeeded. Log: $LOG_FILE"
if [[ "$MODE" == --test ]]; then
  SUMMARY_FILE="$RESULT_BUNDLE.summary.json"
  xcrun xcresulttool get test-results summary --path "$RESULT_BUNDLE" > "$SUMMARY_FILE"
  cat "$SUMMARY_FILE"
  python3 - "$SUMMARY_FILE" <<'PY'
import json, sys
summary = json.load(open(sys.argv[1]))
if summary.get('result') != 'Passed' or summary.get('totalTestCount', 0) <= 0 or summary.get('failedTests', 0) or summary.get('skippedTests', 0):
    raise SystemExit('Test validation requires a nonempty passing suite with no failures or skips.')
PY
  echo "Test result: $RESULT_BUNDLE"
  exit 0
fi
/usr/bin/codesign --verify --deep --strict "$APP_BUNDLE"
if [[ "$MODE" == --build ]]; then exit 0; fi
if [[ "$MODE" == --debug ]]; then exec xcrun lldb -- "$APP_BUNDLE/Contents/MacOS/$APP_NAME"; fi
if [[ "$MODE" == --preview-ui ]]; then
  /usr/bin/open -n "$APP_BUNDLE" --args --preview-update-interface
elif [[ "$MODE" == --preview-history ]]; then
  /usr/bin/open -n "$APP_BUNDLE" --args --preview-history-interface
else
  /usr/bin/open -n "$APP_BUNDLE"
fi
if [[ "$MODE" == --verify ]]; then
  sleep 3
  /usr/bin/pgrep -x "$APP_NAME"
  echo "Verified running: $APP_BUNDLE"
elif [[ "$MODE" == --logs ]]; then
  exec /usr/bin/log stream --info --style compact --predicate 'process == "Squamifer Update"'
elif [[ "$MODE" == --telemetry ]]; then
  exec /usr/bin/log stream --info --style compact --predicate 'subsystem == "fr.squamifer.Update"'
fi
