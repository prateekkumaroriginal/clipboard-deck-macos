#!/bin/bash

set -euo pipefail

project_dir="$(cd "$(dirname "$0")/.." && pwd)"
app_dir="$project_dir/dist/ClipboardDeck.app"
contents_dir="$app_dir/Contents"
macos_dir="$contents_dir/MacOS"

cd "$project_dir"
swift build -c release

mkdir -p "$macos_dir"
cp ".build/release/ClipboardDeck" "$macos_dir/ClipboardDeck"
cp "Resources/Info.plist" "$contents_dir/Info.plist"
chmod 755 "$macos_dir/ClipboardDeck"

identity="${CODE_SIGN_IDENTITY:--}"
if [ "$identity" = "-" ]; then
  # Ad-hoc signatures are identified by their code hash, which changes on
  # every build, so macOS would forget the Accessibility permission after
  # each rebuild. Identify the app by its bundle ID instead.
  bundle_id="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' Resources/Info.plist)"
  codesign --force --deep --sign - \
    --requirements "=designated => identifier \"$bundle_id\"" "$app_dir"
else
  codesign --force --deep --sign "$identity" "$app_dir"
fi
echo "Built $app_dir"
