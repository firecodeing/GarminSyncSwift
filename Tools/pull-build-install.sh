#!/bin/bash
# Pull the latest commits, regenerate the Xcode project with `make`, build a
# Release archive of the GarminSyncIos scheme, and install it on a connected
# iPhone or iPad.
#
# Usage:
#   Tools/pull-build-install.sh                Interactive device picker
#   Tools/pull-build-install.sh --device NAME  Install on NAME (UDID, serial
#                                              number, or device name) this
#                                              run only
#   Tools/pull-build-install.sh --default NAME Remember NAME as the default
#                                              device and use it from now on
#   Tools/pull-build-install.sh --pick         Force the interactive picker,
#                                              even when a default is saved
#
# Without flags, a saved default device is used; the interactive picker appears
# when no default has been saved yet.
#
# The default device is stored in:
#   ${XDG_CONFIG_HOME:-$HOME/.config}/garmin-sync/default-device
#
# Requirements:
#   - signing.env filled in with your DEVELOPMENT_TEAM (copy
#     signing.env.example); `make` renders it into App/signing.yml
#   - Xcode command line tools, xcodegen, and jq (jq is only needed for the
#     interactive picker)
#   - the device connected, unlocked, and trusted with this Mac
#
# This is a user-run tool, so it calls xcodebuild/devicectl directly; the
# repository's Xcode MCP rule applies to agent-driven builds, not this script.

set -euo pipefail

SCHEME="GarminSyncIos"
PROJECT="App/GarminSyncIos.xcodeproj"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/garmin-sync"
DEFAULT_DEVICE_FILE="$CONFIG_DIR/default-device"

usage() {
  awk 'NR == 1 { next } /^#/ { sub(/^# ?/, ""); print; next } { exit }' "${BASH_SOURCE[0]}"
}

DEVICE=""
SET_DEFAULT=""
PICK=0
while [ $# -gt 0 ]; do
  case "$1" in
    --device)
      DEVICE="${2:?--device requires a value}"
      shift 2
      ;;
    --default)
      SET_DEFAULT="${2:?--default requires a value}"
      shift 2
      ;;
    --pick)
      PICK=1
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [ -n "$DEVICE" ] && [ -n "$SET_DEFAULT" ]; then
  echo "error: --device and --default are mutually exclusive" >&2
  exit 2
fi
if [ "$PICK" -eq 1 ] && { [ -n "$DEVICE" ] || [ -n "$SET_DEFAULT" ]; }; then
  echo "error: --pick cannot be combined with --device or --default" >&2
  exit 2
fi

# Resolve the install target before the expensive build so a missing or
# unknown device fails fast.
if [ -n "$SET_DEFAULT" ]; then
  mkdir -p "$CONFIG_DIR"
  printf '%s\n' "$SET_DEFAULT" >"$DEFAULT_DEVICE_FILE"
  DEVICE="$SET_DEFAULT"
  echo "==> Default device saved: $DEVICE"
elif [ -z "$DEVICE" ] && [ "$PICK" -eq 0 ] && [ -f "$DEFAULT_DEVICE_FILE" ]; then
  DEVICE="$(cat "$DEFAULT_DEVICE_FILE")"
  echo "==> Using default device: $DEVICE (use --pick to choose interactively)"
fi

pick_device() {
  if ! command -v jq >/dev/null 2>&1; then
    echo "error: jq is required for the interactive device picker" >&2
    exit 1
  fi
  local listing
  listing="$(xcrun devicectl list devices --json-output - 2>/dev/null | jq -r '
    .result.devices[]
    | select(.properties.hardware.fidelity == "physical"
             and .properties.hardware.osPlatform == "iOS"
             and .properties.connection.state == "connected")
    | [.identifier, .properties.hardware.marketingName] | @tsv')"
  if [ -z "$listing" ]; then
    echo "error: no connected physical iOS devices found." >&2
    echo "Connect and unlock your iPhone, trust this Mac, and rerun." >&2
    exit 1
  fi

  local identifiers=() names=() id name i
  while IFS=$'\t' read -r id name; do
    identifiers+=("$id")
    names+=("$name")
  done <<<"$listing"

  echo "Connected iOS devices:"
  for i in "${!identifiers[@]}"; do
    echo "  $((i + 1))) ${names[$i]} (${identifiers[$i]})"
  done

  local choice=""
  while [ -z "$choice" ]; do
    printf "Select device [1]: "
    read -r choice || exit 1
    choice="${choice:-1}"
    if ! [[ "$choice" =~ ^[0-9]+$ ]] || [ "$choice" -lt 1 ] || [ "$choice" -gt "${#identifiers[@]}" ]; then
      echo "Please enter a number between 1 and ${#identifiers[@]}." >&2
      choice=""
    fi
  done
  DEVICE="${identifiers[$((choice - 1))]}"
  echo "==> Install target: ${names[$((choice - 1))]} ($DEVICE)"
}

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$REPO_ROOT"

for tool in git make xcodebuild xcrun; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "error: required tool not found: $tool" >&2
    exit 1
  fi
done

if [ ! -f signing.env ]; then
  echo "warning: signing.env not found; device builds need DEVELOPMENT_TEAM set" >&2
  echo "         (copy signing.env.example to signing.env and fill it in)" >&2
fi

echo "==> Pulling latest commits"
git pull --ff-only

echo "==> Running make (mocks, signing settings, Xcode project regeneration)"
make

if [ ! -d "$PROJECT" ]; then
  echo "error: $PROJECT missing after make; is xcodegen installed?" >&2
  exit 1
fi

if [ -n "$DEVICE" ]; then
  if ! xcrun devicectl list devices --search "$DEVICE" --hide-headers --columns Identifier 2>/dev/null | grep -q .; then
    echo "error: no device matching '$DEVICE'" >&2
    echo "List the devices with: xcrun devicectl list devices" >&2
    exit 1
  fi
else
  pick_device
fi

BUILD_DIR="$REPO_ROOT/DerivedData/pull-build-install"
ARCHIVE_PATH="$BUILD_DIR/GarminSyncIos.xcarchive"
APP_PATH="$ARCHIVE_PATH/Products/Applications/$SCHEME.app"

echo "==> Building $SCHEME (Release) archive"
xcodebuild archive \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -derivedDataPath "$BUILD_DIR/DerivedData" \
  -archivePath "$ARCHIVE_PATH"

if [ ! -d "$APP_PATH" ]; then
  echo "error: expected app bundle not found at $APP_PATH" >&2
  exit 1
fi

echo "==> Installing on device: $DEVICE"
xcrun devicectl device install app --device "$DEVICE" "$APP_PATH"
echo "==> Done"
